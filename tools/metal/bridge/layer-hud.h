// The Metal layer on a window (make_layer), the FPS overlay's numbers (fill_fps_hud) and the present pipelines
// (make_present_pipeline), moved out of tools/macos/metal-bridge.sh to keep that file under the repository's
// 512 KiB limit.
// Included once, at the same place, inside the bridge source.

#include <notify.h>
#import <CoreText/CoreText.h>

// `WINMAC_METAL_QUIT_KEY=1` makes Command-Q end the game at once (`_exit`; the launcher's wrappers see the process end
// and tidy up), where Wine's own Quit asks the title, which may not answer. Unsaved progress is lost, as with a force
// quit. Main thread only.
static void install_quit_key_main(void)
{
    static int installed;
    if (installed) return;
    installed = 1;
    const char *quit = getenv("WINMAC_METAL_QUIT_KEY");
    if (!quit || strcmp(quit, "1") != 0) return;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
        if ((mods & NSEventModifierFlagCommand) && !(mods & (NSEventModifierFlagControl | NSEventModifierFlagOption))
            && [event.charactersIgnoringModifiers caseInsensitiveCompare:@"q"] == NSOrderedSame) {
            fprintf(stderr, "winmac_metal: Command-Q: the game ends now\n");
            fflush(stderr);
            _exit(0);
        }
        return event;
    }];
}

// 2: a Metal layer on window `hwnd`'s client area, through winemac.
struct layer_args { u64 hwnd, ok, width, height; char err[128]; };
static NTSTATUS make_layer(void *p)
{
    struct layer_args *a = p;
    @autoreleasepool {
        if (!device) {
            SAY(a->err, "no device yet");
            return 0;
        }
        if (!macdrv) macdrv = dlsym(RTLD_DEFAULT, "macdrv_functions");
        if (!macdrv) {
            SAY(a->err, "winemac's macdrv_functions not found");
            return 0;
        }
        if (!layer) {
            void *data = macdrv->get_win_data((void *)a->hwnd);
            if (!data) {
                SAY(a->err, "no winemac data for the window");
                return 0;
            }
            void *view = *(void **)((char *)data + 24);
            metal_view = view ? macdrv->view_create_metal_view(view, (__bridge void *)device) : NULL;
            layer = metal_view ? (__bridge CAMetalLayer *)macdrv->view_get_metal_layer(metal_view) : nil;
            macdrv->release_win_data(data);
            if (!layer) {
                SAY(a->err, view ? "no Metal layer on the window's view" : "the window has no view yet");
                return 0;
            }
            // `WINMAC_HDR`: asked here, as hdr_headroom goes to the main thread itself.
            int hdr = hdr_on();
#if WINMAC_HAVE_MFX_FG
            // HDR turned on in the settings menu, not by the launcher: the HUD is kept out of generated frames all the same.
            if (hdr && !getenv("WINMAC_METALFX_FG_SCENE")) fg_scene_enabled = fg_project_enabled;
#endif
            macdrv->on_main_thread(^{
                layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
                // The title writes sRGB-encoded colour. A layer with no colour space (the default, and Wine's
                // view sets none) is not colour matched, so a wide-gamut (Display P3) screen shows it
                // over-saturated. `WINMAC_METAL_COLORSPACE=0` leaves the layer unmatched, as before.
                const char *cs = getenv("WINMAC_METAL_COLORSPACE");
                if (!(cs && strcmp(cs, "0") == 0)) {
                    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
                    layer.colorspace = srgb;
                    CGColorSpaceRelease(srgb);
                }
                // HDR10 output (hdr.h) replaces both: BGR10A2, BT.2020 PQ, EDR.
                if (hdr) hdr_tag_layer(layer);
                // `WINMAC_METAL_DISPLAY_SYNC=0` presents without waiting for the display's refresh,
                // lifting the cap at the display rate (tearing possible). Default: on, as before.
                const char *ds = getenv("WINMAC_METAL_DISPLAY_SYNC");
                if (ds && strcmp(ds, "0") == 0) layer.displaySyncEnabled = NO;
                NSView *metal = (__bridge NSView *)metal_view;
                if ([metal isKindOfClass:[NSView class]]) install_left_title(metal.window);
#if defined(__aarch64__)
                sync_arm64_metal_view(metal_view);
#endif
                install_quit_key_main();
                install_mouse_monitor_main();
            });
        }
        CGSize size = fit_layer();
        a->width = size.width;
        a->height = size.height;
        a->ok = 1;
    }
    return 0;
}

// The present pass: a full-screen triangle that samples the plane at the
// nearest texel centre for each drawable pixel (composite.rs's rule), plus
// an optional live FPS HUD pill (disable with WINMAC_METAL_FPS_OVERLAY=0).
static id<MTLRenderPipelineState> present_pipeline, present_linear_pipeline, overlay_pipeline, fps_hud_pipeline, panel_pipeline;
// Drawn linear: when asked for (`filter` 1), or when MetalFX (2) made no `scaled` picture (it cannot shrink) and the
// sizes differ. The frame generation guards read linear then too (`filter != 0`), so real and made frames match.
static BOOL present_linear(int filter, id<MTLTexture> plane, id<MTLTexture> scaled, MTLViewport viewport)
{
    if (!present_linear_pipeline || scaled) return NO;
    return filter == 1 || (filter == 2 && (viewport.width != plane.width || viewport.height != plane.height));
}
// The live FPS HUD overlay: rendered into a compact Retina BGRA8 texture via CoreGraphics + CoreText whenever its
// numbers change (~2-5 Hz), then composited as one alpha-blended quad in the present pass (SDR and HDR10 PQ).
struct fps_hud_uniform {
    float rect[4];
    float inv_target[4];
};
static id<MTLRenderPipelineState> fg_guard_pipeline, fg_edge_pipeline, fg_guard_split_pipeline, fg_edge_split_pipeline, fg_moved_pipeline, fg_moved_split_pipeline;
// `out_colour()`: what an SDR colour is on the layer; the colour itself unless hdr.h's OUT_COLOUR_SOURCE comes
// first (`WINMAC_HDR`), so SDR output compiles to the same shaders as before.
static NSString *const PRESENT_SOURCE = @
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    "#ifndef WINMAC_OUT_COLOUR\n"
    "#define out_colour(c) (c)\n"
    "#endif\n"
    "#ifndef MADE\n" // the made picture at a pixel; the edge filter's own scaling with present-edge.h's EDGE_GUARDS
    "#define MADE(t, uv) (linear ? t.sample(bilinear, uv).rgb : t.sample(point, uv).rgb)\n"
    "#endif\n"
    "struct V { float4 position [[position]]; float2 uv; };\n"
    "vertex V present_vertex(uint id [[vertex_id]]) {\n"
    "    float2 uv = float2((id << 1) & 2, id & 2);\n"
    "    V v; v.position = float4(uv * float2(2, -2) + float2(-1, 1), 0, 1); v.uv = uv; return v;\n"
    "}\n"
    "fragment float4 present_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    uint2 size = uint2(plane.get_width(), plane.get_height());\n"
    "    uint2 at = min(uint2(v.uv * float2(size)), size - 1);\n"
    "    return float4(out_colour(plane.read(at).rgb), 1);\n"
    "}\n"
    "fragment float4 present_linear_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
    "    return float4(out_colour(plane.sample(s, v.uv).rgb), 1);\n"
    "}\n"
    "inline float3 guard_color(float3 m, float3 a, float3 b) {\n"
    "    float3 center = (a + b) * 0.5f;\n"
    "    float3 luma = float3(0.2126f, 0.7152f, 0.0722f);\n"
    "    float change = dot(abs(a - b), luma);\n"
    "    float error = dot(m - center, luma);\n"
    "    float agree = 1.0f - smoothstep(0.065f, 0.21f, change);\n"
    "    float reject = smoothstep(0.008f, 0.038f, abs(error) - 0.6f * change);\n"
    "    // A bright marking can cross this pixel entirely between real frames.\n"
    "    float highlight = smoothstep(0.81f, 0.94f, dot(m, luma)) * smoothstep(0.02f, 0.08f, error);\n"
    "    return mix(m, center, agree * reject * (1.0f - highlight));\n"
    "}\n"
    "inline bool is_ui_pixel(texture2d<float> ui, texture2d<float> curr, float2 uv, bool expand) {\n"
    "    int2 sz = int2(curr.get_width(), curr.get_height());\n"
    "    int2 p = clamp(int2(uv * float2(sz)), int2(0), sz - 1);\n"
    "    float3 d0 = abs(ui.read(uint2(p)).rgb - curr.read(uint2(p)).rgb);\n"
    "    if (max(max(d0.r, d0.g), d0.b) > 0.002f) return true;\n"
    "    if (!expand) return false;\n"
    "    for (int dy = -1; dy <= 1; ++dy) {\n"
    "        for (int dx = -1; dx <= 1; ++dx) {\n"
    "            if (dx == 0 && dy == 0) continue;\n"
    "            uint2 q = uint2(clamp(p + int2(dx, dy), int2(0), sz - 1));\n"
    "            float3 dn = abs(ui.read(q).rgb - curr.read(q).rgb);\n"
    "            if (max(max(dn.r, dn.g), dn.b) > 0.002f) return true;\n"
    "        }\n"
    "    }\n"
    "    return false;\n"
    "}\n"
    "inline float3 edge_guard_color(float3 guarded, float3 b, float2 uv, texture2d<float> prev,\n"
    "    texture2d<float> curr, texture2d<float, access::read> motion,\n"
    "    texture2d<float, access::read> depth, float4 params) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    // A slow foreground silhouette can pick up road pixels even when\n"
    "    // the two rendered colours disagree because the camera is bobbing.\n"
    "    float3 difference = abs(guarded - b);\n"
    "    if (max(max(difference.r, difference.g), difference.b) < 0.025f) return guarded;\n"
    "    int2 size = int2(motion.get_width(), motion.get_height());\n"
    "    int2 p = clamp(int2(uv * float2(size)), int2(0), size - 1);\n"
    "    float2 velocity = motion.read(uint2(p)).xy * params.xy;\n"
    "    float speed = length(velocity);\n"
    "    float z = depth.read(uint2(p)).r;\n"
    "    float nearZ = params.z > 0 ? z : 1.0f - z;\n"
    "    if (!isfinite(speed) || speed >= 8.0f || nearZ <= 0.0f) return guarded;\n"
    "    // Require a depth step and a large velocity jump at the same edge.\n"
    "    // This also works on side views, with either depth convention.\n"
    "    constexpr int2 taps[] = { int2(0,3), int2(0,-3), int2(3,0), int2(-3,0),\n"
    "                              int2(0,8), int2(0,-8), int2(8,0), int2(-8,0) };\n"
    "    float edge = 0;\n"
    "    for (uint i = 0; i < 8; ++i) {\n"
    "        uint2 q = uint2(clamp(p + taps[i], int2(0), size - 1));\n"
    "        float other = depth.read(q).r;\n"
    "        other = params.z > 0 ? other : 1.0f - other;\n"
    "        float2 mv = motion.read(q).xy * params.xy;\n"
    "        float jump = length(mv - velocity);\n"
    "        if (other < nearZ * 0.93f && length(mv) > speed + 6.0f)\n"
    "            edge = max(edge, smoothstep(6.0f, 14.0f, jump));\n"
    "    }\n"
    "    if (edge <= 0) return guarded;\n"
    "    // Reconstruct the foreground halfway along its own motion. Refuse\n"
    "    // the correction where the two reprojected samples do not agree.\n"
    "    float2 delta = velocity * 0.5f / float2(size);\n"
    "    float3 now = curr.sample(bilinear, uv - delta).rgb;\n"
    "    float3 old = prev.sample(bilinear, uv + delta).rgb;\n"
    "    float confidence = 1.0f - smoothstep(0.06f, 0.18f, length(now - old));\n"
    "    float weight = edge * confidence * (1.0f - smoothstep(4.0f, 8.0f, speed));\n"
    "    return mix(guarded, (now + old) * 0.5f, weight);\n"
    "}\n"
    "fragment float4 fg_guard_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    constant uint &linear [[buffer(0)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(guard_color(m, a, b), 1);\n"
    "}\n"
    "fragment float4 fg_guard_split_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float> ui [[texture(3)]], constant uint &linear [[buffer(0)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    bool expand = linear != 0 || mid.get_width() != curr.get_width() || mid.get_height() != curr.get_height();\n"
    "    if (is_ui_pixel(ui, curr, v.uv, expand)) return float4(m, 1);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(guard_color(m, a, b), 1);\n"
    "}\n"
    "fragment float4 fg_edge_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(edge_guard_color(guard_color(m, a, b), b, v.uv, prev, curr, motion, depth, params), 1);\n"
    "}\n"
    "fragment float4 fg_edge_split_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    texture2d<float> ui [[texture(5)]], constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    bool expand = linear != 0 || mid.get_width() != curr.get_width() || mid.get_height() != curr.get_height();\n"
    "    if (is_ui_pixel(ui, curr, v.uv, expand)) return float4(m, 1);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(edge_guard_color(guard_color(m, a, b), b, v.uv, prev, curr, motion, depth, params), 1);\n"
    "}\n"
    "// How well motion `v` (render pixels, from the current picture back to the one before) explains the made colour: both\n"
    "// ends show one colour, and the made pixel has it. Measured against `off`, what mending would change, so dim light counts.\n"
    "inline float moved_by(float3 m, float off, float2 v, float2 uv, float2 size, float2 out, texture2d<float> prev, texture2d<float> curr) {\n"
    "    if (!all(isfinite(v))) return 0;\n"
    "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
    "    float2 half_way = 0.5f * v / size;\n"
    "    float gone = smoothstep(1.0f, 3.0f, length(half_way * out));\n"
    "    if (gone <= 0) return 0;\n"
    "    float3 now = curr.sample(s, uv - half_way).rgb, old = prev.sample(s, uv + half_way).rgb;\n"
    "    float3 same = abs(now - old), a = abs(m - now), b = abs(m - old);\n"
    "    float differ = max(max(same.r, same.g), same.b), near = min(max(max(a.r, a.g), a.b), max(max(b.r, b.g), b.b));\n"
    "    return gone * (1.0f - smoothstep(0.35f, 0.8f, differ / off)) * (1.0f - smoothstep(0.35f, 0.8f, near / off));\n"
    "}\n"
    "inline float2 motion_at(texture2d<float, access::read> motion, float2 p, float2 size, float4 params) {\n"
    "    return motion.read(uint2(clamp(p * size, float2(0), size - 1.0f))).xy * params.xy;\n"
    "}\n"
    "// guard_color by the strongest channel, not by luma, where red counts a fifth: the light of a car's tail lamps on the\n"
    "// road moves with the car while its motion says road, so the made picture tears it. Where both rendered pictures agree\n"
    "// that colour is put back, unless something that moved explains the made one (a lamp or a window passing).\n"
    "inline float3 moved_guard_color(float3 m, float3 a, float3 b, float2 uv, texture2d<float> prev, texture2d<float> curr,\n"
    "    texture2d<float, access::read> motion, float4 params) {\n"
    "    float3 center = (a + b) * 0.5f, luma = float3(0.2126f, 0.7152f, 0.0722f);\n"
    "    float3 d = abs(a - b), e = abs(m - center);\n"
    "    float change = max(max(d.r, d.g), d.b), off = max(max(e.r, e.g), e.b);\n"
    "    float reject = max(smoothstep(0.008f, 0.038f, abs(dot(m - center, luma)) - 0.6f * dot(d, luma)),\n"
    "                       smoothstep(0.02f, 0.06f, off - 0.6f * change));\n"
    "    float weight = (1.0f - smoothstep(0.08f, 0.26f, change)) * reject;\n"
    "    if (weight <= 0.004f) return m;\n"
    "    off = max(off, 0.012f);\n"
    "    float2 size = float2(motion.get_width(), motion.get_height()), out = float2(curr.get_width(), curr.get_height());\n"
    "    float2 v = motion_at(motion, uv, size, params);\n"
    "    float trust = moved_by(m, off, v, uv, size, out, prev, curr);\n"
    "    if (trust < 0.99f && all(isfinite(v))) trust = max(trust, moved_by(m, off, motion_at(motion, uv - 0.5f * v / size, size, params), uv, size, out, prev, curr));\n"
    "    constexpr float2 taps[] = { float2(12, 0), float2(-12, 0), float2(0, 12), float2(0, -12),\n"
    "                                float2(32, 0), float2(-32, 0), float2(0, 32), float2(0, -32) };\n"
    "    for (uint i = 0; i < 8 && trust < 0.99f; ++i)\n"
    "        trust = max(trust, moved_by(m, off, motion_at(motion, uv + taps[i] / out, size, params), uv, size, out, prev, curr));\n"
    "    return mix(m, center, weight * (1.0f - trust));\n"
    "}\n"
    "fragment float4 fg_moved_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    float3 c = moved_guard_color(m, a, b, v.uv, prev, curr, motion, params);\n"
    "    return float4(params.w > 0 ? edge_guard_color(c, b, v.uv, prev, curr, motion, depth, params) : c, 1);\n"
    "}\n"
    "fragment float4 fg_moved_split_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    texture2d<float> ui [[texture(5)]], constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    bool expand = linear != 0 || mid.get_width() != curr.get_width() || mid.get_height() != curr.get_height();\n"
    "    if (is_ui_pixel(ui, curr, v.uv, expand)) return float4(m, 1);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    float3 c = moved_guard_color(m, a, b, v.uv, prev, curr, motion, params);\n"
    "    return float4(params.w > 0 ? edge_guard_color(c, b, v.uv, prev, curr, motion, depth, params) : c, 1);\n"
    "}\n"
    "fragment float4 overlay_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    uint2 size = uint2(plane.get_width(), plane.get_height());\n"
    "    uint2 at = min(uint2(v.uv * float2(size)), size - 1);\n"
    "    float4 c = plane.read(at);\n"
    "    if (c.a <= 0.0f) discard_fragment();\n"
    "    return float4(out_colour(c.rgb), c.a);\n"
    "}\n"
    "struct FpsHud {\n"
    "    float4 rect;\n"
    "    float4 inv_target;\n"
    "};\n"
    "vertex V fps_hud_vertex(uint id [[vertex_id]], constant FpsHud &h [[buffer(0)]]) {\n"
    "    const float2 c[6] = { float2(0,0), float2(1,0), float2(0,1), float2(1,0), float2(1,1), float2(0,1) };\n"
    "    float2 k = c[id];\n"
    "    float2 px = h.rect.xy + k * h.rect.zw;\n"
    "    float2 ndc = float2(px.x * h.inv_target.x * 2.0 - 1.0, 1.0 - px.y * h.inv_target.y * 2.0);\n"
    "    V o; o.position = float4(ndc, 0.0, 1.0); o.uv = k * h.rect.zw; return o;\n"
    "}\n"
    "fragment float4 fps_hud_fragment(V v [[stage_in]], constant FpsHud &h [[buffer(0)]],\n"
    "    texture2d<float> hud_tex [[texture(0)]]) {\n"
    "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
    "    float2 uv = v.uv / max(h.rect.zw, float2(1.0));\n"
    "    float4 c = hud_tex.sample(s, uv);\n"
    "    if (c.a <= 0.002f) discard_fragment();\n"
    "    float3 rgb = clamp(c.rgb / max(c.a, 0.002f), 0.0f, 1.0f);\n"
    "    return float4(out_colour(rgb), c.a);\n"
    "}\n"
    // A panel of the layer's own (entry 18): its texels as they are, one to a pixel of the drawable.
    "fragment float4 panel_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    uint2 size = uint2(plane.get_width(), plane.get_height());\n"
    "    uint2 at = min(uint2(v.uv), size - 1);\n"
    "    return float4(out_colour(plane.read(at).rgb), 1);\n"
    "}\n";

// What the environment asks for; the settings menu changes `fps_overlay_on` while the title runs (entry 18).
static int fps_overlay_env(void)
{
    const char *e = getenv("WINMAC_METAL_FPS_OVERLAY");
    return (!e || strcmp(e, "0") != 0) ? 1 : 0;
}
static int fps_overlay_on = -1;
static int fps_overlay_enabled(void)
{
    if (fps_overlay_on < 0) fps_overlay_on = fps_overlay_env();
    return fps_overlay_on;
}

// When frame generation presented each of its last made frames, for the counter (to show the rate frame generation
// presents at beside the title's). Written and read on the presenting thread.
static u64 fg_shown_ts[64];
static unsigned fg_shown_head;
static void fg_note_shown(void)
{
    fg_shown_ts[fg_shown_head++ & 63] = now_ns();
}

// The pipeline queue as the PE side last told it (each present): pipelines queued and not made yet, and made so far.
static _Atomic u64 hud_pipes_left, hud_pipes_done;

// 3-slot resident texture ring for the Retina FPS HUD so updates never race with in-flight presents or FG frames.
enum { HUD_TEX_RING = 3 };
static os_unfair_lock fps_hud_tex_lock = OS_UNFAIR_LOCK_INIT;
static id<MTLTexture> fps_hud_ring[HUD_TEX_RING];
static id<MTLTexture> fps_hud_active_tex;
static unsigned fps_hud_ring_idx;
static float fps_hud_pt_w, fps_hud_pt_h, fps_hud_user_scale = 1.0f;

static id<MTLTexture> fps_hud_texture(void)
{
    os_unfair_lock_lock(&fps_hud_tex_lock);
    id<MTLTexture> t = fps_hud_active_tex;
    os_unfair_lock_unlock(&fps_hud_tex_lock);
    return t;
}

// Spectral Darkroom HUD helpers (thread-safe CoreGraphics + CoreText).
static CTFontRef hud_make_font(CGFloat size, CTFontUIFontType type, int bold, int tabular)
{
    CTFontRef base = CTFontCreateUIFontForLanguage(type, size, NULL);
    if (!base) base = CTFontCreateWithName(CFSTR(".AppleSystemUIFont"), size, NULL);
    if (bold) {
        CTFontRef b = CTFontCreateCopyWithSymbolicTraits(base, size, NULL, kCTFontTraitBold, kCTFontTraitBold);
        if (b) { CFRelease(base); base = b; }
    }
    if (tabular) {
        int spacing = kNumberSpacingType;
        int mono = kMonospacedNumbersSelector;
        CFNumberRef k = CFNumberCreate(NULL, kCFNumberIntType, &spacing);
        CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &mono);
        const void *fkeys[2] = { kCTFontFeatureTypeIdentifierKey, kCTFontFeatureSelectorIdentifierKey };
        const void *fvals[2] = { k, v };
        CFDictionaryRef feat = CFDictionaryCreate(NULL, fkeys, fvals, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFArrayRef feats = CFArrayCreate(NULL, (const void **)&feat, 1, &kCFTypeArrayCallBacks);
        const void *akeys[1] = { kCTFontFeatureSettingsAttribute };
        const void *avals[1] = { feats };
        CFDictionaryRef attrs = CFDictionaryCreate(NULL, akeys, avals, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CTFontDescriptorRef baseDesc = CTFontCopyFontDescriptor(base);
        CTFontDescriptorRef desc = CTFontDescriptorCreateCopyWithAttributes(baseDesc, attrs);
        CTFontRef tf = CTFontCreateWithFontDescriptor(desc, size, NULL);
        CFRelease(desc); CFRelease(baseDesc); CFRelease(attrs); CFRelease(feats); CFRelease(feat); CFRelease(v); CFRelease(k);
        if (tf) { CFRelease(base); base = tf; }
    }
    return base;
}

static CGColorRef hud_rgba(CGColorSpaceRef cs, CGFloat r, CGFloat g, CGFloat b, CGFloat a)
{
    CGFloat comps[4] = { r, g, b, a };
    return CGColorCreate(cs, comps);
}

static CTLineRef hud_make_line(const char *utf8, CTFontRef font, CGColorRef color, CGFloat kern)
{
    CFStringRef s = CFStringCreateWithCString(NULL, utf8, kCFStringEncodingUTF8);
    if (!s) return NULL;
    CFNumberRef knum = kern != 0.0 ? CFNumberCreate(NULL, kCFNumberCGFloatType, &kern) : NULL;
    const void *keys[3] = { kCTFontAttributeName, kCTForegroundColorAttributeName, kCTKernAttributeName };
    const void *vals[3] = { font, color, knum };
    CFIndex n = knum ? 3 : 2;
    CFDictionaryRef attrs = CFDictionaryCreate(NULL, keys, vals, n, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFAttributedStringRef as = CFAttributedStringCreate(NULL, s, attrs);
    CTLineRef line = CTLineCreateWithAttributedString(as);
    CFRelease(as); CFRelease(attrs);
    if (knum) CFRelease(knum);
    CFRelease(s);
    return line;
}

static CGFloat hud_line_width(CTLineRef line)
{
    return line ? (CGFloat)CTLineGetTypographicBounds(line, NULL, NULL, NULL) : 0.0;
}

static void hud_draw_line(CGContextRef ctx, CTLineRef line, CGFloat x, CGFloat y)
{
    if (!line) return;
    CGContextSetTextPosition(ctx, x, y);
    CTLineDraw(line, ctx);
}

static float hud_scale_factor(void)
{
    static float factor = -1.0f;
    if (factor < 0.0f) {
        const char *e = getenv("WINMAC_METAL_HUD_SCALE");
        int v = e ? atoi(e) : 0;
        switch (v) {
        case 1: factor = 0.82f; break;
        case 2: factor = 1.00f; break;
        case 3: factor = 1.20f; break;
        case 4: factor = 1.44f; break;
        case 5: factor = 1.70f; break;
        case 6: factor = 2.00f; break;
        default: factor = 1.00f; break;
        }
    }
    return factor;
}

static float hud_backing_scale(void)
{
    if (layer && layer.contentsScale >= 1.0) {
        float s = (float)layer.contentsScale;
        return s < 1.0f ? 1.0f : (s > 3.0f ? 3.0f : s);
    }
    return 2.0f;
}

struct hud_render_state {
    char fps_str[16];
    char ms_str[16];
    char cpu_str[12];
    char ram_str[12];
    char heat_str[12];
    char pipe_str[72];
    int fg_mode;        // 0 off, 1 idle, 2 active
    int fps_tier;       // 0 teal (>=28 or wait), 1 sodium (20-28), 2 ember (<20)
    int thermal;        // -1 unknown, 0 nominal, 1 moderate, 2+ heavy
    int compiling;
    int bar_bucket;     // 0..200 quantized progress for change detection
    float bar_frac;
    float scale;
    float backing;
};

static int hud_state_equal(const struct hud_render_state *a, const struct hud_render_state *b)
{
    return a->fg_mode == b->fg_mode && a->fps_tier == b->fps_tier && a->thermal == b->thermal
        && a->compiling == b->compiling && a->bar_bucket == b->bar_bucket
        && fabsf(a->scale - b->scale) < 0.001f && fabsf(a->backing - b->backing) < 0.01f
        && strcmp(a->fps_str, b->fps_str) == 0 && strcmp(a->ms_str, b->ms_str) == 0
        && strcmp(a->cpu_str, b->cpu_str) == 0 && strcmp(a->ram_str, b->ram_str) == 0
        && strcmp(a->heat_str, b->heat_str) == 0 && strcmp(a->pipe_str, b->pipe_str) == 0;
}

// Rasterizes the Spectral Darkroom micro-bar into an owned BGRA8 pixel buffer (caller frees).
static uint8_t *hud_rasterize(const struct hud_render_state *st, int *out_px_w, int *out_px_h, float *out_pt_w, float *out_pt_h)
{
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGFloat sc = (CGFloat)st->scale;
    CGFloat dpi = (CGFloat)st->backing;

    // Spectral Darkroom palette (matching WinMac.app DESIGN.md).
    CGColorRef c_bone   = hud_rgba(cs, 0.933, 0.925, 0.902, 0.98);
    CGColorRef c_ash    = hud_rgba(cs, 0.678, 0.667, 0.631, 0.95);
    CGColorRef c_muted  = hud_rgba(cs, 0.573, 0.561, 0.529, 0.95);
    CGColorRef c_sodium = hud_rgba(cs, 0.949, 0.788, 0.298, 1.00);
    CGColorRef c_teal   = hud_rgba(cs, 0.302, 0.816, 0.722, 1.00);
    CGColorRef c_ember  = hud_rgba(cs, 0.910, 0.455, 0.310, 1.00);
    CGColorRef c_fps    = st->fg_mode == 2 ? c_sodium : (st->fps_tier == 2 ? c_ember : st->fps_tier == 1 ? c_sodium : c_teal);
    CGColorRef c_heat   = st->thermal >= 2 ? c_ember : c_sodium;

    CTFontRef f_fps   = hud_make_font(11.5 * sc, kCTFontUIFontSystem, 1, 1);
    CTFontRef f_val   = hud_make_font(11.0 * sc, kCTFontUIFontSystem, 0, 1);
    CTFontRef f_unit  = hud_make_font(9.5 * sc,  kCTFontUIFontSystem, 0, 0);
    CTFontRef f_lbl   = hud_make_font(8.8 * sc,  kCTFontUIFontSystem, 1, 0);
    CTFontRef f_badge = hud_make_font(8.5 * sc,  kCTFontUIFontSystem, 1, 0);
    CTFontRef f_pipe  = hud_make_font(9.5 * sc,  kCTFontUIFontSystem, 0, 1);

    CTLineRef l_fps = hud_make_line(st->fps_str, f_fps, c_fps, 0.0);
    CTLineRef l_fps_u = st->fg_mode == 2 ? hud_make_line("FG", f_badge, c_sodium, 0.4 * sc)
                                         : hud_make_line("FPS", f_unit, c_ash, 0.2 * sc);
    CTLineRef l_fg_idle = st->fg_mode == 1 ? hud_make_line("FG", f_badge, c_muted, 0.3 * sc) : NULL;
    CTLineRef l_ms = hud_make_line(st->ms_str, f_val, c_bone, 0.0);
    CTLineRef l_ms_u = hud_make_line("ms", f_unit, c_ash, 0.0);
    CTLineRef l_cpu_k = hud_make_line("CPU", f_lbl, c_muted, 0.45 * sc);
    CTLineRef l_cpu_v = hud_make_line(st->cpu_str, f_val, c_bone, 0.0);
    CTLineRef l_ram_k = hud_make_line("RAM", f_lbl, c_muted, 0.45 * sc);
    CTLineRef l_ram_v = hud_make_line(st->ram_str, f_val, c_bone, 0.0);
    int show_heat = st->thermal >= 1 && st->heat_str[0] != 0;
    CTLineRef l_heat_k = show_heat ? hud_make_line("HEAT", f_lbl, c_heat, 0.45 * sc) : NULL;
    CTLineRef l_heat_v = show_heat ? hud_make_line(st->heat_str, f_val, c_heat, 0.0) : NULL;
    CTLineRef l_pipe = (st->compiling && st->pipe_str[0]) ? hud_make_line(st->pipe_str, f_pipe, c_sodium, 0.0) : NULL;

    // Measure compact single-line horizontal layout (points).
    CGFloat pad_x = 10.0 * sc;
    CGFloat gap_sm = 3.5 * sc;
    CGFloat div_gap = 8.0 * sc; // space on each side of a 1px vertical hairline
    CGFloat badge_px = 4.5 * sc;
    CGFloat badge_h = 13.0 * sc;

    CGFloat w_fps_u = hud_line_width(l_fps_u);
    CGFloat seg0 = hud_line_width(l_fps) + gap_sm + (st->fg_mode == 2 ? (w_fps_u + badge_px * 2.0) : w_fps_u);
    if (l_fg_idle) seg0 += 4.5 * sc + hud_line_width(l_fg_idle) + badge_px * 2.0;
    CGFloat seg1 = hud_line_width(l_ms) + 2.5 * sc + hud_line_width(l_ms_u);
    CGFloat seg2 = hud_line_width(l_cpu_k) + gap_sm + hud_line_width(l_cpu_v);
    CGFloat seg3 = hud_line_width(l_ram_k) + gap_sm + hud_line_width(l_ram_v);
    CGFloat row0_w = seg0 + seg1 + seg2 + seg3 + div_gap * 6.0 + 3.0;
    if (show_heat) row0_w += div_gap * 2.0 + 1.0 + hud_line_width(l_heat_k) + gap_sm + hud_line_width(l_heat_v);

    CGFloat row1_w = l_pipe ? hud_line_width(l_pipe) : 0.0;
    CGFloat pt_w = ceil(fmax(row0_w, row1_w) + pad_x * 2.0);
    CGFloat row0_h = 23.0 * sc;
    CGFloat row1_h = l_pipe ? 18.0 * sc : 0.0;
    CGFloat pt_h = ceil(row0_h + row1_h);

    int px_w = (int)ceil(pt_w * dpi);
    int px_h = (int)ceil(pt_h * dpi);
    if (px_w < 8) px_w = 8;
    if (px_h < 8) px_h = 8;

    uint8_t *buf = (uint8_t *)calloc((size_t)px_w * (size_t)px_h * 4u, 1);
    if (!buf) goto cleanup;

    CGContextRef ctx = CGBitmapContextCreate(buf, (size_t)px_w, (size_t)px_h, 8, (size_t)px_w * 4u, cs,
                                             kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    if (!ctx) { free(buf); buf = NULL; goto cleanup; }

    CGContextScaleCTM(ctx, dpi, dpi);
    CGContextSetAllowsAntialiasing(ctx, true);
    CGContextSetShouldAntialias(ctx, true);
    CGContextSetAllowsFontSmoothing(ctx, false);
    CGContextSetShouldSmoothFonts(ctx, false);

    CGFloat radius = 5.0 * sc;
    CGRect box = CGRectMake(0.5, 0.5, pt_w - 1.0, pt_h - 1.0);
    CGPathRef pill = CGPathCreateWithRoundedRect(box, radius, radius, NULL);

    // Smoked pitch-black translucent obsidian glass fill.
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, pill);
    CGContextClip(ctx);
    CGContextSetRGBFillColor(ctx, 0.020, 0.020, 0.029, 0.74);
    CGContextFillRect(ctx, CGRectMake(0, 0, pt_w, pt_h));

    // Top calibrated spectral hairline (CG origin is bottom-left, so top is pt_h).
    CGFloat top_y = pt_h;
    if (st->fg_mode == 2) {
        // Doubled 589 nm sodium hairline when Frame Generation is actively doubling frames.
        CGContextSetRGBFillColor(ctx, 0.949, 0.788, 0.298, 0.95);
        CGContextFillRect(ctx, CGRectMake(0, top_y - 1.5 * sc, pt_w, 1.5 * sc));
        CGContextSetRGBFillColor(ctx, 0.949, 0.788, 0.298, 0.42);
        CGContextFillRect(ctx, CGRectMake(0, top_y - 3.5 * sc, pt_w, 0.85 * sc));
    } else if (st->fps_tier == 2 || st->thermal >= 2) {
        CGContextSetRGBFillColor(ctx, 0.910, 0.455, 0.310, 0.92);
        CGContextFillRect(ctx, CGRectMake(0, top_y - 1.5 * sc, pt_w, 1.5 * sc));
    } else if (st->fps_tier == 1 || st->thermal == 1) {
        CGContextSetRGBFillColor(ctx, 0.949, 0.788, 0.298, 0.92);
        CGContextFillRect(ctx, CGRectMake(0, top_y - 1.5 * sc, pt_w, 1.5 * sc));
    } else {
        CGContextSetRGBFillColor(ctx, 0.302, 0.816, 0.722, 0.88);
        CGContextFillRect(ctx, CGRectMake(0, top_y - 1.5 * sc, pt_w, 1.5 * sc));
    }

    // Optional compiling second-row hairline divider + bottom sodium progress bar.
    if (l_pipe) {
        CGContextSetRGBFillColor(ctx, 0.933, 0.925, 0.902, 0.09);
        CGContextFillRect(ctx, CGRectMake(pad_x, row1_h, pt_w - pad_x * 2.0, 0.75));
        CGFloat frac = st->bar_frac < 0.0f ? 0.0f : (st->bar_frac > 1.0f ? 1.0f : st->bar_frac);
        CGContextSetRGBFillColor(ctx, 0.933, 0.925, 0.902, 0.08);
        CGContextFillRect(ctx, CGRectMake(0, 0, pt_w, 2.0 * sc));
        CGContextSetRGBFillColor(ctx, 0.949, 0.788, 0.298, 0.92);
        CGContextFillRect(ctx, CGRectMake(0, 0, pt_w * frac, 2.0 * sc));
    }
    CGContextRestoreGState(ctx);

    // Crisp 1px bone hairline outer border.
    CGContextAddPath(ctx, pill);
    CGContextSetRGBStrokeColor(ctx, 0.933, 0.925, 0.902, 0.14);
    CGContextSetLineWidth(ctx, 1.0 / dpi > 0.5 ? 1.0 / dpi : 0.75);
    CGContextStrokePath(ctx);
    CGPathRelease(pill);

    // Draw row 0 text & quiet 1px vertical hairlines (baseline centered inside row0_h).
    CGFloat row0_bottom = row1_h;
    CGFloat base_y = row0_bottom + (row0_h - 10.0 * sc) * 0.5 + 1.0 * sc;
    CGFloat div_h = 10.0 * sc;
    CGFloat div_y = row0_bottom + (row0_h - div_h) * 0.5;
    CGFloat x = pad_x;

    // Segment 0: FPS / FG
    hud_draw_line(ctx, l_fps, x, base_y);
    x += hud_line_width(l_fps) + gap_sm;
    if (st->fg_mode == 2) {
        CGFloat bw = w_fps_u + badge_px * 2.0;
        CGRect br = CGRectMake(x, row0_bottom + (row0_h - badge_h) * 0.5, bw, badge_h);
        CGPathRef bp = CGPathCreateWithRoundedRect(br, 3.0 * sc, 3.0 * sc, NULL);
        CGContextAddPath(ctx, bp);
        CGContextSetRGBFillColor(ctx, 0.949, 0.788, 0.298, 0.14);
        CGContextFillPath(ctx);
        CGContextAddPath(ctx, bp);
        CGContextSetRGBStrokeColor(ctx, 0.949, 0.788, 0.298, 0.48);
        CGContextSetLineWidth(ctx, 0.8);
        CGContextStrokePath(ctx);
        CGPathRelease(bp);
        hud_draw_line(ctx, l_fps_u, x + badge_px, base_y + 0.6 * sc);
        x += bw;
    } else {
        hud_draw_line(ctx, l_fps_u, x, base_y + 0.2 * sc);
        x += w_fps_u;
        if (l_fg_idle) {
            x += 4.5 * sc;
            CGFloat bw = hud_line_width(l_fg_idle) + badge_px * 2.0;
            CGRect br = CGRectMake(x, row0_bottom + (row0_h - badge_h) * 0.5, bw, badge_h);
            CGPathRef bp = CGPathCreateWithRoundedRect(br, 3.0 * sc, 3.0 * sc, NULL);
            CGContextAddPath(ctx, bp);
            CGContextSetRGBStrokeColor(ctx, 0.678, 0.667, 0.631, 0.30);
            CGContextSetLineWidth(ctx, 0.75);
            CGContextStrokePath(ctx);
            CGPathRelease(bp);
            hud_draw_line(ctx, l_fg_idle, x + badge_px, base_y + 0.6 * sc);
            x += bw;
        }
    }

    // Divider 1
    x += div_gap;
    CGContextSetRGBFillColor(ctx, 0.933, 0.925, 0.902, 0.13);
    CGContextFillRect(ctx, CGRectMake(x, div_y, 0.75, div_h));
    x += 1.0 + div_gap;

    // Segment 1: frame time ms
    hud_draw_line(ctx, l_ms, x, base_y);
    x += hud_line_width(l_ms) + 2.5 * sc;
    hud_draw_line(ctx, l_ms_u, x, base_y + 0.2 * sc);
    x += hud_line_width(l_ms_u);

    // Divider 2
    x += div_gap;
    CGContextSetRGBFillColor(ctx, 0.933, 0.925, 0.902, 0.13);
    CGContextFillRect(ctx, CGRectMake(x, div_y, 0.75, div_h));
    x += 1.0 + div_gap;

    // Segment 2: CPU
    hud_draw_line(ctx, l_cpu_k, x, base_y + 0.4 * sc);
    x += hud_line_width(l_cpu_k) + gap_sm;
    hud_draw_line(ctx, l_cpu_v, x, base_y);
    x += hud_line_width(l_cpu_v);

    // Divider 3
    x += div_gap;
    CGContextSetRGBFillColor(ctx, 0.933, 0.925, 0.902, 0.13);
    CGContextFillRect(ctx, CGRectMake(x, div_y, 0.75, div_h));
    x += 1.0 + div_gap;

    // Segment 3: RAM
    hud_draw_line(ctx, l_ram_k, x, base_y + 0.4 * sc);
    x += hud_line_width(l_ram_k) + gap_sm;
    hud_draw_line(ctx, l_ram_v, x, base_y);
    x += hud_line_width(l_ram_v);

    // Segment 4: Thermal pressure (only shown when macOS reports >= moderate heat)
    if (show_heat) {
        x += div_gap;
        CGContextSetRGBFillColor(ctx, 0.933, 0.925, 0.902, 0.13);
        CGContextFillRect(ctx, CGRectMake(x, div_y, 0.75, div_h));
        x += 1.0 + div_gap;
        hud_draw_line(ctx, l_heat_k, x, base_y + 0.4 * sc);
        x += hud_line_width(l_heat_k) + gap_sm;
        hud_draw_line(ctx, l_heat_v, x, base_y);
    }

    // Optional row 1: Pipeline compilation progress
    if (l_pipe) {
        CGFloat p_y = 2.0 * sc + (row1_h - 2.0 * sc - 9.0 * sc) * 0.5 + 1.0 * sc;
        hud_draw_line(ctx, l_pipe, pad_x, p_y);
    }

    CGContextRelease(ctx);
    *out_px_w = px_w;
    *out_px_h = px_h;
    *out_pt_w = (float)pt_w;
    *out_pt_h = (float)pt_h;

cleanup:
    if (l_pipe) CFRelease(l_pipe);
    if (l_heat_v) CFRelease(l_heat_v);
    if (l_heat_k) CFRelease(l_heat_k);
    if (l_ram_v) CFRelease(l_ram_v);
    if (l_ram_k) CFRelease(l_ram_k);
    if (l_cpu_v) CFRelease(l_cpu_v);
    if (l_cpu_k) CFRelease(l_cpu_k);
    if (l_ms_u) CFRelease(l_ms_u);
    if (l_ms) CFRelease(l_ms);
    if (l_fg_idle) CFRelease(l_fg_idle);
    if (l_fps_u) CFRelease(l_fps_u);
    if (l_fps) CFRelease(l_fps);
    CFRelease(f_pipe); CFRelease(f_badge); CFRelease(f_lbl); CFRelease(f_unit); CFRelease(f_val); CFRelease(f_fps);
    CFRelease(c_ember); CFRelease(c_teal); CFRelease(c_sodium); CFRelease(c_muted); CFRelease(c_ash); CFRelease(c_bone);
    CGColorSpaceRelease(cs);
    return buf;
}

// HUD coordinates are in points; convert cleanly to physical drawable pixels while placing inside the picture viewport.
static void fit_fps_hud(struct fps_hud_uniform *hud, float width, float height, float view_w, float view_h)
{
    float sx = hud_window_points.width > 0 ? width / hud_window_points.width : hud_backing_scale();
    float sy = hud_window_points.height > 0 ? height / hud_window_points.height : hud_backing_scale();
    float margin = 10.0f * fps_hud_user_scale;
    hud->rect[0] = floorf(margin * sx);
    hud->rect[1] = floorf(margin * sy);
    hud->rect[2] = ceilf(fps_hud_pt_w * sx);
    hud->rect[3] = ceilf(fps_hud_pt_h * sy);
    hud->inv_target[0] = view_w > 0.0f ? 1.0f / view_w : 0.0f;
    hud->inv_target[1] = view_h > 0.0f ? 1.0f / view_h : 0.0f;
    hud->inv_target[2] = sx;
    hud->inv_target[3] = sy;
}

// macOS thermal pressure level (0 nominal, 1 moderate, 2 heavy, 3 trapping, 4 sleeping;
// from heavy on macOS lowers GPU clocks). Adapted from earlier GPL-3.0-or-later projects (see NOTICE).
static const char *hud_thermal_name(int level)
{
    switch (level) {
    case 0: return "nominal";
    case 1: return "moderate";
    case 2: return "heavy";
    case 3: return "trapping";
    case 4: return "sleeping";
    default: return "unknown";
    }
}

static int hud_read_thermal_level(void)
{
    static int thermal_token = -1;
    if (thermal_token == -1) {
        if (notify_register_check("com.apple.system.thermalpressurelevel", &thermal_token) != NOTIFY_STATUS_OK)
            thermal_token = -2;
    }
    uint64_t level = 0;
    if (thermal_token >= 0 && notify_get_state(thermal_token, &level) == NOTIFY_STATUS_OK)
        return (int)level;
    return (int)[NSProcessInfo processInfo].thermalState;
}

// The counter of a real frame. `fg_armed`: frame generation is on and this Mac has it (whether or not it made frames).
static void fill_fps_hud(struct fps_hud_uniform *hud, int fg_armed)
{
    static u64 ts[64];
    static int head = 0, count = 0;
    static double disp_fps = -1.0, disp_ms = -1.0, disp_shown = -1.0;
    static u64 last_update = 0;
    static double disp_cpu = -1.0, disp_ram_gb = -1.0;
    static int disp_thermal = -1;
    static u64 last_sys_update = 0;
    static int have_cpu = 0;
    static u64 prev_active = 0, prev_total = 0;

    u64 now = now_ns();
    ts[head] = now;
    head = (head + 1) & 63;
    if (count < 64) count++;

    if (count >= 2 && (last_update == 0 || now - last_update >= 200000000ull)) {
        // Walk back up to ~500 ms (at least 2 samples) for a smooth live reading.
        int n = 1;
        u64 oldest = now;
        for (int i = 1; i < count; i++) {
            u64 t = ts[(head - 1 - i) & 63];
            if (now - t > 500000000ull && n >= 2) break;
            oldest = t;
            n++;
        }
        if (n >= 2 && now > oldest) {
            double dt = (double)(now - oldest) * 1e-9;
            disp_fps = (double)(n - 1) / dt;
            disp_ms = (disp_fps > 0.01) ? (1000.0 / disp_fps) : 999.9;
            // The pictures shown in the same stretch: the title's and the ones frame generation made between them.
            int made = 0;
            for (int i = 0; i < 64; i++) if (fg_shown_ts[i] > oldest && fg_shown_ts[i] <= now) made++;
            disp_shown = made ? (double)(n - 1 + made) / dt : -1.0;
            last_update = now;
        }
    }

    // The Mac's CPU (all cores, from the host's tick counts) and the program's memory (its physical footprint, the
    // figure Activity Monitor shows, Metal's buffers and textures in it), twice a second: two kernel calls.
    if (last_sys_update == 0 || now - last_sys_update >= 500000000ull) {
        last_sys_update = now;
        host_cpu_load_info_data_t cpu;
        mach_msg_type_number_t ccnt = HOST_CPU_LOAD_INFO_COUNT;
        if (host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, (host_info_t)&cpu, &ccnt) == KERN_SUCCESS) {
            u64 active = (u64)cpu.cpu_ticks[CPU_STATE_USER]
                       + (u64)cpu.cpu_ticks[CPU_STATE_SYSTEM]
                       + (u64)cpu.cpu_ticks[CPU_STATE_NICE];
            u64 total = active + (u64)cpu.cpu_ticks[CPU_STATE_IDLE];
            if (have_cpu && total > prev_total) {
                double pct = 100.0 * (double)(active - prev_active) / (double)(total - prev_total);
                if (pct < 0.0) pct = 0.0;
                if (pct > 100.0) pct = 100.0;
                disp_cpu = pct;
            }
            prev_active = active;
            prev_total = total;
            have_cpu = 1;
        }
        task_vm_info_data_t vm;
        mach_msg_type_number_t vcnt = TASK_VM_INFO_COUNT;
        if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &vcnt) == KERN_SUCCESS) {
            u64 bytes = vm.phys_footprint ? (u64)vm.phys_footprint : (u64)vm.resident_size;
            disp_ram_gb = (double)bytes / 1073741824.0;
        }
        int thermal = hud_read_thermal_level();
        if (thermal >= 0 && thermal != disp_thermal) {
            fprintf(stderr, "winmac_metal: thermal pressure level %d (%s)\n", thermal, hud_thermal_name(thermal));
        }
        disp_thermal = thermal;
    }

    // The pipeline queue: a session runs from the first queued pipeline until the queue has been empty for 3 s.
    static u64 sess_start = 0, sess_done0 = 0, empty_since = 0, last_busy = 0;
    static u64 rate_t[48], rate_d[48];
    static int rate_head = 0, rate_n = 0;
    static u64 rate_last = 0;
    u64 pipes_left = atomic_load_explicit(&hud_pipes_left, memory_order_relaxed);
    u64 pipes_done = atomic_load_explicit(&hud_pipes_done, memory_order_relaxed);
    if (pipes_left > 0) last_busy = now;
    int compiling = pipes_left > 0 || (last_busy > 0 && now - last_busy < 750000000ull);
    if (compiling) {
        empty_since = 0;
        if (sess_start == 0) { sess_start = now; sess_done0 = pipes_done; rate_n = 0; }
    } else if (sess_start != 0) {
        if (empty_since == 0) empty_since = now;
        else if (now - empty_since > 3000000000ull) sess_start = 0;
    }
    if (sess_start != 0 && (rate_last == 0 || now - rate_last >= 500000000ull)) {
        rate_last = now;
        rate_t[rate_head] = now; rate_d[rate_head] = pipes_done;
        rate_head = (rate_head + 1) % 48;
        if (rate_n < 48) rate_n++;
    }

    struct hud_render_state st;
    memset(&st, 0, sizeof(st));
    st.scale = hud_scale_factor();
    st.backing = hud_backing_scale();
    st.thermal = disp_thermal;

    if (disp_fps >= 0.0) {
        double f = disp_fps > 999.9 ? 999.9 : disp_fps;
        double m = disp_ms > 999.9 ? 999.9 : disp_ms;
        if (disp_shown >= 0.0) {
            double g = disp_shown > 999.9 ? 999.9 : disp_shown;
            snprintf(st.fps_str, sizeof(st.fps_str), "%.1f", g);
            st.fg_mode = 2;
        } else {
            snprintf(st.fps_str, sizeof(st.fps_str), "%.1f", f);
            st.fg_mode = fg_armed ? 1 : 0;
        }
        snprintf(st.ms_str, sizeof(st.ms_str), "%.1f", m);
    } else {
        snprintf(st.fps_str, sizeof(st.fps_str), "--.-");
        snprintf(st.ms_str, sizeof(st.ms_str), "--.-");
        st.fg_mode = fg_armed ? 1 : 0;
    }

    if (disp_cpu >= 0.0) snprintf(st.cpu_str, sizeof(st.cpu_str), "%.0f%%", disp_cpu);
    else snprintf(st.cpu_str, sizeof(st.cpu_str), "--%%");
    if (disp_ram_gb >= 0.0) snprintf(st.ram_str, sizeof(st.ram_str), "%.1fG", disp_ram_gb > 99.9 ? 99.9 : disp_ram_gb);
    else snprintf(st.ram_str, sizeof(st.ram_str), "--.-G");
    if (disp_thermal >= 1) {
        int t = disp_thermal > 9 ? 9 : disp_thermal;
        snprintf(st.heat_str, sizeof(st.heat_str), "%d", t);
    }

    st.fps_tier = (disp_fps < 0.0 || disp_fps >= 28.0) ? 0 : (disp_fps >= 20.0 ? 1 : 2);

    if (compiling && sess_start != 0) {
        u64 done_s = pipes_done > sess_done0 ? pipes_done - sess_done0 : 0;
        u64 spent = (now - sess_start) / 1000000000ull;
        double rate = 0.0;
        if (rate_n >= 4) {
            int newest = (rate_head + 47) % 48, oldest = (rate_head + 48 - rate_n) % 48;
            double dt = (double)(rate_t[newest] - rate_t[oldest]) * 1e-9;
            if (dt > 0.5 && rate_d[newest] >= rate_d[oldest]) rate = (double)(rate_d[newest] - rate_d[oldest]) / dt;
        }
        char eta[16];
        if (pipes_left == 0) snprintf(eta, sizeof(eta), "0:00");
        else if (rate > 0.01) {
            u64 s = (u64)((double)pipes_left / rate);
            if (s >= 6000) snprintf(eta, sizeof(eta), "%llu:%02llu:%02llu", s / 3600, s / 60 % 60, s % 60);
            else snprintf(eta, sizeof(eta), "%llu:%02llu", s / 60, s % 60);
        } else snprintf(eta, sizeof(eta), "--:--");
        u64 all = done_s + pipes_left;
        st.compiling = 1;
        st.bar_frac = all ? (float)((double)done_s / (double)all) : 1.0f;
        st.bar_bucket = (int)(st.bar_frac * 200.0f + 0.5f);
        snprintf(st.pipe_str, sizeof(st.pipe_str), "Pipelines %llu left · %llu done · %llu:%02llu · ETA %s",
                 (unsigned long long)pipes_left, (unsigned long long)done_s,
                 (unsigned long long)(spent / 60), (unsigned long long)(spent % 60), eta);
    }

    static struct hud_render_state prev_st;
    static int have_prev = 0;
    if (device && (!have_prev || !hud_state_equal(&prev_st, &st) || !fps_hud_texture())) {
        int px_w = 0, px_h = 0;
        float pt_w = 0.0f, pt_h = 0.0f;
        uint8_t *pixels = hud_rasterize(&st, &px_w, &px_h, &pt_w, &pt_h);
        if (pixels) {
            unsigned slot = fps_hud_ring_idx++ % HUD_TEX_RING;
            id<MTLTexture> tex = fps_hud_ring[slot];
            if (!tex || (int)tex.width != px_w || (int)tex.height != px_h) {
                id<MTLTexture> old = tex;
                MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                              width:(NSUInteger)px_w height:(NSUInteger)px_h mipmapped:NO];
                td.usage = MTLTextureUsageShaderRead;
                td.storageMode = MTLStorageModeShared;
                tex = [device newTextureWithDescriptor:td];
                if (tex) {
                    make_resident(tex);
                    fps_hud_ring[slot] = tex;
                    if (old) defer_unresident(old);
                }
            }
            if (tex) {
                [tex replaceRegion:MTLRegionMake2D(0, 0, (NSUInteger)px_w, (NSUInteger)px_h)
                       mipmapLevel:0 withBytes:pixels bytesPerRow:(NSUInteger)px_w * 4u];
                os_unfair_lock_lock(&fps_hud_tex_lock);
                fps_hud_active_tex = tex;
                os_unfair_lock_unlock(&fps_hud_tex_lock);
                fps_hud_pt_w = pt_w;
                fps_hud_pt_h = pt_h;
                fps_hud_user_scale = st.scale;
                prev_st = st;
                have_prev = 1;
            }
            free(pixels);
        }
    }

    memset(hud, 0, sizeof(*hud));
}

// `WINMAC_HDR` (hdr.h): with HDR10 output the present pipelines are BGR10A2, and present_fragment and
// present_linear_fragment come twice: converting an SDR picture to PQ, or showing the title's HDR10 plane as it is.
// hdr_pick_present puts the pair for this present's picture in present_pipeline and present_linear_pipeline.
static id<MTLRenderPipelineState> hdr_present_sdr[2], hdr_present_pq[2];
static id<MTLRenderPipelineState> hdr_pick_present(int pq)
{
    if (hdr_present_pq[0]) {
        present_pipeline = pq ? hdr_present_pq[0] : hdr_present_sdr[0];
        present_linear_pipeline = pq ? hdr_present_pq[1] : hdr_present_sdr[1];
    }
    return present_pipeline;
}

// `pq`: the picture is the title's HDR10 plane (present_args.pq); nothing changes for SDR output.
static id<MTLRenderPipelineState> make_present_pipeline(int pq)
{
    if (present_pipeline) return hdr_pick_present(pq);
    NSError *e = nil;
    int hdr = hdr_on();
    id<MTLLibrary> library = hdr ? hdr_library(PRESENT_SOURCE, 1, &e)
                                 : [device newLibraryWithSource:PRESENT_SOURCE options:nil error:&e];
    if (!library) {
        fprintf(stderr, "winmac_metal: present shader failed: %s\n", e.localizedDescription.UTF8String ?: "?");
        return nil;
    }
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [library newFunctionWithName:@"present_vertex"];
    d.fragmentFunction = [library newFunctionWithName:@"present_fragment"];
    d.colorAttachments[0].pixelFormat = hdr_present_format();
    present_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    d.fragmentFunction = [library newFunctionWithName:@"present_linear_fragment"];
    present_linear_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    if (hdr) {
        // The same two compiled without the conversion, for the HDR10 plane; the vertex program is the same.
        hdr_present_sdr[0] = present_pipeline;
        hdr_present_sdr[1] = present_linear_pipeline;
        id<MTLLibrary> as_is = hdr_library(PRESENT_SOURCE, 0, &e);
        d.fragmentFunction = [as_is newFunctionWithName:@"present_fragment"];
        hdr_present_pq[0] = d.fragmentFunction ? [device newRenderPipelineStateWithDescriptor:d error:&e] : nil;
        d.fragmentFunction = [as_is newFunctionWithName:@"present_linear_fragment"];
        hdr_present_pq[1] = d.fragmentFunction ? [device newRenderPipelineStateWithDescriptor:d error:&e] : nil;
        if (!present_pipeline || !present_linear_pipeline || !hdr_present_pq[0] || !hdr_present_pq[1]) {
            fprintf(stderr, "winmac_metal: WINMAC_HDR: HDR10 present pipelines failed: %s\n", e.localizedDescription.UTF8String ?: "?");
            hdr_present_pq[0] = nil;
        }
    }
    // Reject inconsistent intermediate colors in the existing presentation
    // pass, before drawing the HUD. Only the guard reads both rendered frames.
    const char *guard = getenv("WINMAC_METALFX_FG_GUARD");
    // Their thresholds are for SDR colours; frames made by interpolation are shown unguarded with HDR10 output.
    BOOL old_guard = guard && !strcmp(guard, "old"); // the guard before 22 Dec 2026: by luma, whatever moved
    if (guard && (!strcmp(guard, "1") || old_guard) && hdr)
        fprintf(stderr, "winmac_metal: WINMAC_HDR: FG colour and motion edge guards are off with HDR10 output\n");
    else if (guard && (!strcmp(guard, "1") || old_guard)) {
        d.fragmentFunction = [library newFunctionWithName:@"fg_guard_fragment"];
        fg_guard_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
        d.fragmentFunction = [library newFunctionWithName:@"fg_guard_split_fragment"];
        fg_guard_split_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
        const char *edge = getenv("WINMAC_METALFX_FG_EDGE");
        if (edge && !strcmp(edge, "1")) {
            d.fragmentFunction = [library newFunctionWithName:@"fg_edge_fragment"];
            fg_edge_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            d.fragmentFunction = [library newFunctionWithName:@"fg_edge_split_fragment"];
            fg_edge_split_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            fprintf(stderr, "winmac_metal: FG motion edge guard %s\n",
                    fg_edge_pipeline ? "enabled" : (e.localizedDescription.UTF8String ?: "unavailable"));
        }
        if (!old_guard) {
            d.fragmentFunction = [library newFunctionWithName:@"fg_moved_fragment"];
            fg_moved_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            d.fragmentFunction = [library newFunctionWithName:@"fg_moved_split_fragment"];
            fg_moved_split_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            if (!fg_moved_pipeline || !fg_moved_split_pipeline) fprintf(stderr, "winmac_metal: FG motion-aware guard: %s\n", e.localizedDescription.UTF8String ?: "unavailable");
        }
        fprintf(stderr, "winmac_metal: FG color guard %s\n",
                fg_guard_pipeline ? "enabled" : (e.localizedDescription.UTF8String ?: "unavailable"));
    }
    // The overlay plane over it: lerp by the overlay's alpha (composite.rs).
    d.fragmentFunction = [library newFunctionWithName:@"overlay_fragment"];
    d.colorAttachments[0].blendingEnabled = YES;
    d.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
    d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    d.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorZero;
    d.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOne;
    overlay_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    // Live FPS HUD overlay (drawn on top of game & UI overlay).
    d.vertexFunction = [library newFunctionWithName:@"fps_hud_vertex"];
    d.fragmentFunction = [library newFunctionWithName:@"fps_hud_fragment"];
    fps_hud_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    // The layer's own panels (entry 18): the counter's rectangle, a texture's texels in it.
    d.fragmentFunction = [library newFunctionWithName:@"panel_fragment"];
    d.colorAttachments[0].blendingEnabled = NO;
    panel_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    return hdr_pick_present(pq);
}
