// WinMac by sahib453 and the WinMac contributors, https://github.com/sahib453/WinMac. GPL-3.0-or-later, credit required: see NOTICE.
import AppKit
import SwiftUI

// MARK: - Spectral Darkroom Palette

enum Palette {
    /// Deep pitch-black window canvas.
    static let void = Color(red: 0.020, green: 0.020, blue: 0.027)
    /// Resting dark obsidian plate surface.
    static let plate = Color(red: 0.039, green: 0.039, blue: 0.051)
    /// Elevated / selected / hovered plate surface.
    static let plateElevated = Color(red: 0.067, green: 0.067, blue: 0.084)
    /// Recessed well for logs, schematics, and monospaced commands.
    static let well = Color(red: 0.012, green: 0.012, blue: 0.018)
    /// Right-hand inspector column surface.
    static let inspector = Color(red: 0.029, green: 0.029, blue: 0.039)
    /// 50% translucent deep-obsidian tint layered over native behind-window vibrancy.
    static let sidebarTint = Color(red: 0.008, green: 0.008, blue: 0.012).opacity(0.50)

    /// Warm bone-tinted hairline borders and dividers.
    static let hairline = Color(red: 0.925, green: 0.918, blue: 0.894).opacity(0.085)
    static let hairlineStrong = Color(red: 0.925, green: 0.918, blue: 0.894).opacity(0.16)
    static let hairlineSubtle = Color(red: 0.925, green: 0.918, blue: 0.894).opacity(0.045)

    /// Typography inks (WCAG AA/AAA on obsidian ground and 50% smoked sidebar).
    static let bone = Color(red: 0.933, green: 0.925, blue: 0.902)
    static let ash = Color(red: 0.678, green: 0.667, blue: 0.631)
    static let muted = Color(red: 0.573, green: 0.561, blue: 0.529)

    /// Inverted primary button surface.
    static let ivory = Color(red: 0.953, green: 0.945, blue: 0.922)

    /// Calibrated spectral emission hairlines (wavelength-inspired state signals).
    /// 589 nm Sodium — active selection, boosted feature, primary highlight.
    static let sodium = Color(red: 0.949, green: 0.788, blue: 0.298)
    /// 546 nm Cyan-Teal — ready, verified, measured, healthy status.
    static let teal = Color(red: 0.302, green: 0.816, blue: 0.722)
    /// 615 nm Ember — warning, F10 override, missing prerequisite, experiment.
    static let ember = Color(red: 0.910, green: 0.455, blue: 0.310)
    /// 436 nm Indigo — secondary telemetry series & user-owned badge.
    static let indigo = Color(red: 0.494, green: 0.545, blue: 0.918)
    /// 405 nm Violet — subtle continuum line.
    static let violet = Color(red: 0.576, green: 0.443, blue: 0.859)
}

// Legacy symbol aliases kept compatible across launcher views.
let mint = Palette.teal
let onMint = Palette.void
let warning = Palette.ember
let ink = Palette.void
let slate = Palette.plate

// MARK: - Window Chrome & 50% Translucent Sidebar Vibrancy

struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { configure(nsView.window) }
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
    }
}

struct TranslucentSidebarBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .underWindowBackground
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .underWindowBackground
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.appearance = NSAppearance(named: .darkAqua)
    }
}

// MARK: - Spectral Line Indicators

/// Calibrated emission tick: solid, doubled sodium, or dashed optional.
enum SpectralState {
    case live      // doubled sodium hairline
    case ready     // solid teal hairline
    case caution   // solid ember hairline
    case inactive  // dashed ash hairline
}

struct SpectralTopRule: View {
    let state: SpectralState
    var body: some View {
        Group {
            switch state {
            case .live:
                VStack(spacing: 1.5) {
                    Rectangle().fill(Palette.sodium).frame(height: 1.5)
                    Rectangle().fill(Palette.sodium.opacity(0.45)).frame(height: 1)
                }
            case .ready:
                Rectangle().fill(Palette.teal).frame(height: 1.5)
            case .caution:
                Rectangle().fill(Palette.ember).frame(height: 1.5)
            case .inactive:
                GeometryReader { geo in
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 0.75))
                        p.addLine(to: CGPoint(x: geo.size.width, y: 0.75))
                    }
                    .stroke(Palette.muted.opacity(0.65), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                .frame(height: 1.5)
            }
        }
        .frame(height: 4, alignment: .top)
    }
}

struct SpectralDash: View {
    let state: SpectralState
    var width: CGFloat = 14
    var body: some View {
        switch state {
        case .live:
            VStack(spacing: 1.5) {
                Rectangle().fill(Palette.sodium).frame(width: width, height: 1.5)
                Rectangle().fill(Palette.sodium.opacity(0.5)).frame(width: width, height: 1)
            }
        case .ready:
            Rectangle().fill(Palette.teal).frame(width: width, height: 2)
        case .caution:
            Rectangle().fill(Palette.ember).frame(width: width, height: 2)
        case .inactive:
            Path { p in
                p.move(to: CGPoint(x: 0, y: 1))
                p.addLine(to: CGPoint(x: width, y: 1))
            }
            .stroke(Palette.muted, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2.5]))
            .frame(width: width, height: 2)
        }
    }
}

/// Doubled sodium vertical tick for the calibrated sidebar rail.
struct EmissionRailTick: View {
    let active: Bool
    var color: Color = Palette.sodium
    var body: some View {
        HStack(spacing: 1.5) {
            Rectangle().fill(active ? color : .clear).frame(width: 1.5, height: 14)
            Rectangle().fill(active ? color.opacity(0.55) : .clear).frame(width: 1, height: 14)
        }
        .animation(.easeOut(duration: 0.16), value: active)
    }
}

// MARK: - Core Layout Containers

struct HairlineDivider: View {
    var subtle = false
    var body: some View {
        Rectangle()
            .fill(subtle ? Palette.hairlineSubtle : Palette.hairline)
            .frame(height: 1)
    }
}

struct VerticalHairline: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: 1)
    }
}

struct Panel<Content: View>: View {
    var spacing: CGFloat = 14
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: spacing, content: content)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
    }
}

extension View {
    func card(selected: Bool = false) -> some View {
        background(selected ? Palette.plateElevated : Palette.plate, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(selected ? Palette.sodium.opacity(0.75) : Palette.hairline, lineWidth: 1)
            )
    }

    func darkWell(cornerRadius: CGFloat = 6) -> some View {
        background(Palette.well, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Palette.hairline, lineWidth: 1))
    }

    /// Standard darkroom sheet framing so every modal matches the app's obsidian ground.
    func darkSheet() -> some View {
        background(Palette.void)
            .foregroundStyle(Palette.bone)
            .tint(Palette.sodium)
            .preferredColorScheme(.dark)
    }

    /// Text that may use as many lines as it needs.
    func wraps() -> some View { fixedSize(horizontal: false, vertical: true) }
}

// MARK: - Buttons & Controls

struct Primary: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(Palette.void)
            .padding(.horizontal, 20)
            .frame(height: 36)
            .background(
                Palette.ivory.opacity(!enabled ? 0.32 : configuration.isPressed ? 0.78 : hovered ? 0.92 : 1.0),
                in: RoundedRectangle(cornerRadius: 6)
            )
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.14), value: hovered)
    }
}

struct HairlineButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var emphasized = false
    var height: CGFloat = 30
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(emphasized ? Palette.sodium : Palette.bone.opacity(enabled ? 0.92 : 0.4))
            .padding(.horizontal, height >= 36 ? 14 : 12)
            .frame(height: height)
            .background(
                (configuration.isPressed ? Palette.plateElevated : hovered ? Palette.plateElevated : Palette.plate.opacity(0.94)),
                in: RoundedRectangle(cornerRadius: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(emphasized ? Palette.sodium.opacity(0.48) : (hovered ? Palette.hairlineStrong : Palette.hairline), lineWidth: 1)
            )
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.14), value: hovered)
    }
}

struct IconToolbarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var active = false
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(active ? Palette.sodium : Palette.ash.opacity(enabled ? (hovered ? 1 : 0.85) : 0.35))
            .frame(width: 30, height: 28)
            .background(
                (active ? Palette.sodium.opacity(0.10) : hovered ? Palette.plateElevated : .clear),
                in: RoundedRectangle(cornerRadius: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(active ? Palette.sodium.opacity(0.35) : (hovered ? Palette.hairline : .clear), lineWidth: 1)
            )
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.14), value: hovered)
    }
}

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragNSView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}

private struct SidebarVisibleKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var sidebarVisible: Bool {
        get { self[SidebarVisibleKey.self] }
        set { self[SidebarVisibleKey.self] = newValue }
    }
}

/// Top 52pt calibrated page header shared across all 9 pages.
struct PageHeader<Trailing: View>: View {
    @Environment(\.sidebarVisible) private var sidebarVisible
    let title: String
    var subtitle: String = ""
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, subtitle: String = "", @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                WindowDragArea()
                HStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.bone)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    Spacer(minLength: 12)
                    HStack(spacing: 8, content: trailing)
                }
                .padding(.leading, sidebarVisible ? 26 : 86)
                .padding(.trailing, 26)
            }
            .frame(height: 52)
            .background(Palette.void)
            HairlineDivider()
        }
    }
}

/// Compact darkroom search field for Configs and All switches headers.
struct DarkSearchField: View {
    let prompt: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(focused ? Palette.sodium : Palette.muted)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.bone)
                .focused($focused)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .frame(width: 220, height: 28)
        .background(Palette.well, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(focused ? Palette.sodium.opacity(0.6) : Palette.hairline, lineWidth: 1)
        )
    }
}

/// Horizontal hairline tab strip replacing stock grey segmented controls.
struct SpectralTabBar<Value: Hashable>: View {
    let items: [(Value, String)]
    @Binding var selection: Value
    var expand = true

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.0) { value, label in
                let active = selection == value
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { selection = value }
                } label: {
                    VStack(spacing: 0) {
                        Text(label)
                            .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? Palette.bone : Palette.ash)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        Rectangle()
                            .fill(active ? Palette.sodium : .clear)
                            .frame(height: 2)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if expand { Spacer(minLength: 0) }
        }
        .overlay(alignment: .bottom) { HairlineDivider() }
    }
}

/// The scrolling body every page shares.
struct PageBody<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18, content: content)
                .frame(maxWidth: 1120, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.void)
    }
}

/// A page with a column beside it that explains or edits what is selected.
///
/// This is not SwiftUI's own `inspector`. In an app built with the macOS 15 SDK, as the releases are, macOS 27 draws a
/// ScrollView inside an inspector a toolbar's height below the place where it takes clicks, so its buttons and fields
/// seem dead. A plain column has no such offset.
struct SidePanel<Main: View, Side: View>: View {
    let title: String
    @Binding var shown: Bool
    var width: CGFloat = 300
    @ViewBuilder var main: () -> Main
    @ViewBuilder var side: () -> Side
    var body: some View {
        HStack(spacing: 0) {
            main()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.void)
            if shown {
                VerticalHairline()
                VStack(spacing: 0) {
                    HStack {
                        Text(title.uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(Palette.ash)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { shown = false } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        }
                        .buttonStyle(.plain)
                        .frame(width: 22, height: 22)
                        .help("Hide")
                        .accessibilityLabel("Hide \(title)")
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    HairlineDivider()
                    side().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: width)
                .background(Palette.inspector)
            }
        }
    }
}

struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Palette.bone)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Tag: View {
    let text: String
    var color: Color = Palette.ash
    init(_ text: String, color: Color = Palette.ash) { self.text = text; self.color = color }
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.3)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.34), lineWidth: 1))
    }
}

/// One line of an explanation: what it is, and its value.
struct Fact: View {
    let name: String
    let value: String
    init(_ name: String, _ value: String) { self.name = name; self.value = value }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name)
                .foregroundStyle(Palette.muted)
                .frame(width: 82, alignment: .leading)
            Text(value)
                .foregroundStyle(Palette.bone)
                .textSelection(.enabled)
                .wraps()
        }
        .font(.system(size: 12.5))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Live Frame Scaling Math (Shared by Play Pipeline Rail & Settings FramePath)

enum FrameMath {
    static var screen: CGSize {
        guard let main = NSScreen.main else { return CGSize(width: 2560, height: 1600) }
        return CGSize(width: main.frame.width * main.backingScaleFactor, height: main.frame.height * main.backingScaleFactor)
    }

    static func output(_ settings: Settings) -> CGSize {
        let parts = (settings.values["WINMAC_OUTPUT"] ?? "1920x1080").split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : CGSize(width: 1920, height: 1080)
    }

    /// Near the engine's own size, which moves it to a 16-pixel grid and past a few sizes that draw wrongly.
    static func drawn(_ settings: Settings) -> CGSize {
        let mode = settings.values["WINMAC_UPSCALER_MODE"] ?? "balanced"
        let scale = mode == "quality" ? 2.0 / 3 : mode.hasSuffix("%") ? (Double(mode.dropLast()) ?? 58) / 100 : 0.58
        let full = output(settings)
        return CGSize(width: (full.width * scale / 16).rounded() * 16, height: (full.height * scale / 16).rounded() * 16)
    }

    static func shortSize(_ size: CGSize) -> String { "\(Int(size.width))×\(Int(size.height))" }
    static func spacedSize(_ size: CGSize) -> String { "\(Int(size.width)) × \(Int(size.height))" }
}

// MARK: - Spectral Continuum Backdrop (Replaces Mountain Skyline)

/// Procedurally banded pitch-black optical continuum crossed by quiet wavelength hairlines.
struct SpectralContinuumBackdrop: View {
    let engineReady: Bool
    let frameGenOn: Bool
    let raysOn: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.plate))

            // Subtle dark optical continuum banding in the right half, matching emission-hero.webp.
            let glowCenter = CGPoint(x: w * 0.72, y: h * 0.44)
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [
                        Color(red: 0.933, green: 0.925, blue: 0.902).opacity(0.11),
                        Color(red: 0.933, green: 0.925, blue: 0.902).opacity(0.03),
                        .clear
                    ]),
                    center: glowCenter,
                    startRadius: 10,
                    endRadius: w * 0.42
                )
            )

            // Calibrated vertical wavelength emission lines (405-656 nm) kept clear of the title block.
            let lines: [(Double, Color, Double, Bool)] = [
                (0.46, Palette.violet, 0.44, false),
                (0.51, Palette.indigo, 0.50, false),
                (0.57, Palette.teal, engineReady ? 0.78 : 0.34, false),
                (0.63, Palette.teal, engineReady ? 0.56 : 0.26, false),
                (0.71, Palette.sodium, frameGenOn ? 0.92 : 0.48, true),
                (0.82, Palette.ember, raysOn ? 0.74 : 0.36, false),
                (0.91, Palette.ember, raysOn ? 0.54 : 0.26, false)
            ]

            for (pos, color, opacity, doubled) in lines {
                let x = (w * pos).rounded() + 0.5
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: h))
                ctx.stroke(line, with: .color(color.opacity(opacity)), lineWidth: doubled ? 1.5 : 1)

                if doubled {
                    var second = Path()
                    second.move(to: CGPoint(x: x + 4, y: 0))
                    second.addLine(to: CGPoint(x: x + 4, y: h))
                    ctx.stroke(second, with: .color(color.opacity(opacity * 0.62)), lineWidth: 1)
                }
            }

            // Bottom calibration tick scale on the right optical field.
            let tickCount = 28
            for i in 0...tickCount {
                let x = w * 0.44 + (w * 0.53) * Double(i) / Double(tickCount)
                let tall = i % 4 == 0
                var tick = Path()
                tick.move(to: CGPoint(x: x, y: h))
                tick.addLine(to: CGPoint(x: x, y: h - (tall ? 8 : 4)))
                ctx.stroke(tick, with: .color(Palette.bone.opacity(tall ? 0.22 : 0.09)), lineWidth: 1)
            }
        }
        .overlay(
            LinearGradient(
                stops: [
                    .init(color: Palette.plate, location: 0.0),
                    .init(color: Palette.plate.opacity(0.92), location: 0.34),
                    .init(color: Palette.plate.opacity(0.05), location: 0.52),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .accessibilityHidden(true)
    }
}
