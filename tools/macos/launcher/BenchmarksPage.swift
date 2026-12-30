// WinMac by sahib453 and the WinMac contributors, https://github.com/sahib453/WinMac. GPL-3.0-or-later, credit required: see NOTICE.
import Charts
import SwiftUI

@MainActor
final class BenchmarkStoreModel: ObservableObject {
    @Published var scenes: [SceneInfo] = []
    @Published var runs: [BenchmarkRun] = []
    @Published var online = true
    @Published var loading = false
    @Published var busy: String?
    @Published var message: String?
    @Published var a: String?
    @Published var b: String?
    /// A key for tests with a server of one's own; players get the maintainer's.
    let client = SceneClient(signers: ProcessInfo.processInfo.environment["WINMAC_SCENE_SIGNERS"].map { URL(fileURLWithPath: $0) }
        ?? root.appendingPathComponent("tools/macos/launcher/release-signers.txt"))

    func load() async {
        reload()
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            scenes = try await client.list()
            online = true
        } catch { online = false }
    }

    func reload() {
        runs = BenchmarkStore.runs()
        let scored = runs.filter(\.result.scored)
        if !runs.contains(where: { $0.id == a }) { a = scored.first?.id }
        if !runs.contains(where: { $0.id == b }) || a == b {
            let first = scored.first { $0.id == a }
            b = scored.first { $0.id != a && $0.result.scene?.id == first?.result.scene?.id }?.id ?? scored.first { $0.id != a }?.id
        }
    }

    func fetch(_ scene: SceneInfo) async {
        busy = scene.id
        defer { busy = nil }
        do { _ = try await client.fetch(scene) } catch { message = error.localizedDescription }
    }

    func remove(_ run: BenchmarkRun) {
        do { try FileManager.default.trashItem(at: run.folder, resultingItemURL: nil) } catch { message = error.localizedDescription }
        reload()
    }
}

struct BenchmarksPage: View {
    @ObservedObject var s: Session
    let open: (Page) -> Void
    var sidebarToggle: AnyView = AnyView(EmptyView())
    @StateObject private var store = BenchmarkStoreModel()
    @State private var starting: SceneInfo?
    @State private var name = ""
    /// The run to share. The sheet is made from this value itself: shown by a separate flag, it was built before the
    /// value was there, and came up as an empty box that could not be closed.
    @State private var sharing: Shared?
    @AppStorage("benchmarkInspector") private var inspector = true

    private struct Shared: Identifiable {
        let config: SavedConfig
        let result: CommunityClient.Measured
        var id: UUID { config.id }
    }

    private func run(_ id: String?) -> BenchmarkRun? { store.runs.first { $0.id == id } }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader("Benchmarks") {
                sidebarToggle
                Button { Task { await store.load() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(IconToolbarButtonStyle())
                    .disabled(store.loading)
                    .help("Look for new scenes")
                    .accessibilityLabel("Look for new scenes")
                Button { inspector.toggle() } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(IconToolbarButtonStyle(active: inspector))
                    .help(inspector ? "Hide the comparison" : "Show the comparison")
                    .accessibilityLabel("Comparison")
            }
            SidePanel(title: "Comparison", shown: $inspector, width: 330) {
                GeometryReader { space in
                    page(wide: space.size.width > 620)
                }
            } side: { comparison }
        }
        .task { await store.load() }
        .onChange(of: s.benchmarking) {
            guard !s.benchmarking else { return }
            let before = Set(store.runs.map(\.id))
            store.reload()
            // The new run is A, and what was A before is what it is compared with.
            if let new = store.runs.first(where: { !before.contains($0.id) }) {
                if new.result.scored { store.b = store.a; store.a = new.id }
                else { store.message = "The run got no score: " + (new.result.reasons ?? ["it was stopped"]).joined(separator: ". ") }
            } else if !s.benchmarkStopped {
                // The runner says why in its last line, for example that the scene's signature is wrong.
                let why = s.output.split(whereSeparator: \.isNewline).last { !$0.hasPrefix("PHASE") && !$0.hasPrefix("PROGRESS") }
                store.message = "The benchmark did not run. " + (why.map(String.init) ?? "The log says more.")
            }
        }
        .alert("Play “\(starting?.name ?? "")”?", isPresented: Binding(get: { starting != nil }, set: { if !$0 { starting = nil } })) {
            TextField("Name of this run", text: $name)
            Button("Start") { if let scene = starting { start(scene) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The game starts with your settings, plays the scene by itself and closes. Allow about \(max(3, (starting?.seconds ?? 60) / 60 + 3)) minutes, and leave the keyboard and mouse alone. Your saves stay untouched.")
        }
        .sheet(item: $sharing) { shared in
            ShareConfigSheet(config: shared.config, client: CommunityClient(), measured: shared.result) { _, _ in
                store.message = "Shared with its result. You find it under Configs."
            }
        }
    }

    private func page(wide: Bool) -> some View {
        PageBody {
            if let message = store.message {
                VStack(spacing: 0) {
                    SpectralTopRule(state: .caution)
                    HStack {
                        Text(message).font(.system(size: 12.5)).foregroundStyle(Palette.bone).wraps()
                        Spacer()
                        Button("OK") { store.message = nil }.buttonStyle(HairlineButtonStyle())
                    }.padding(14)
                }
                .background(Palette.plateElevated, in: RoundedRectangle(cornerRadius: 8))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.ember.opacity(0.4), lineWidth: 1))
            }
            if s.benchmarking { running } else { scenes }
            results(wide: wide)
        }
    }

    // MARK: Scenes

    private var ready: Bool { !s.running && !s.needsSetup && !s.settings.exe.isEmpty }

    @ViewBuilder private var scenes: some View {
        Text("The same drive every time, so you see what a setting really costs. Runs use a private copy of your saves.")
            .font(.system(size: 13))
            .foregroundStyle(Palette.ash)
            .wraps()
        if s.needsSetup || s.settings.exe.isEmpty {
            HStack(spacing: 12) {
                SpectralDash(state: .caution)
                Text(s.needsSetup ? "Finish the setup first." : "Choose your game first.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ember)
                Button("Open Setup") { open(.setup) }.buttonStyle(HairlineButtonStyle())
            }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .top)], spacing: 12) {
            ForEach(store.scenes) { scene in
                let here = store.client.has(scene)
                VStack(spacing: 0) {
                    if here {
                        SpectralTopRule(state: .ready)
                    } else {
                        Color.clear.frame(height: 4)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(scene.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.bone)
                            Spacer()
                            if here { Tag("Ready", color: Palette.teal) }
                        }
                        if let detail = scene.detail, !detail.isEmpty {
                            Text(detail).font(.system(size: 12.5)).foregroundStyle(Palette.bone.opacity(0.88)).wraps()
                        }
                        Text(scene.facts).font(.system(size: 12)).foregroundStyle(Palette.ash).wraps()
                        Spacer(minLength: 6)
                        if store.busy == scene.id {
                            ProgressView().controlSize(.small)
                        } else if here {
                            Button("Run with my settings…") { name = suggestion; starting = scene }
                                .buttonStyle(Primary())
                                .disabled(!ready)
                        } else {
                            Button("Get this scene") { Task { await store.fetch(scene) } }
                                .buttonStyle(HairlineButtonStyle())
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: 154, alignment: .topLeading)
                }
                .background(Palette.plate, in: RoundedRectangle(cornerRadius: 8))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.hairline, lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(store.scenes.isEmpty ? (store.loading ? "Looking for scenes…" : store.online ? "No scenes yet" : "The server does not answer") : "More scenes")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ash)
                Text("New scenes come from the WinMac server without an update of the app. A scene is a route, a time and the weather. It never holds game files.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.muted)
                    .wraps()
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 154, alignment: .topLeading)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.hairlineStrong, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }
    }

    /// What the run is about, from the goal or the title of the settings.
    private var suggestion: String { Goal.current(s.settings)?.name ?? ConfigTitle.of(ConfigMapping.switches(from: s.settings)) }

    private func start(_ scene: SceneInfo) {
        do { s.startBenchmark(scene: try store.client.ready(scene), name: name.isEmpty ? suggestion : name) }
        catch { store.message = error.localizedDescription }
    }

    private var running: some View {
        let progress = BenchmarkProgress(output: s.output)
        return VStack(spacing: 0) {
            SpectralTopRule(state: .live)
            VStack(alignment: .leading, spacing: 12) {
                Text("The benchmark is running").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.bone)
                Text(progress.text + ".").font(.system(size: 13)).foregroundStyle(Palette.ash).wraps()
                if let fraction = progress.fraction {
                    ProgressView(value: fraction).tint(Palette.sodium)
                } else {
                    ProgressView().progressViewStyle(.linear).tint(Palette.sodium)
                }
                HStack(spacing: 10) {
                    Button("Stop") { s.stopBenchmark() }.buttonStyle(HairlineButtonStyle())
                    Button("View the log") { open(.log) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Palette.sodium)
                }
            }.padding(18)
        }
        .background(Palette.plate, in: RoundedRectangle(cornerRadius: 8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.sodium.opacity(0.4), lineWidth: 1))
    }

    // MARK: Results

    @ViewBuilder private func results(wide: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Heading("Results")
            Spacer()
            if !store.runs.isEmpty {
                Text("Choose A and B to compare two runs")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
        }
        if store.runs.isEmpty {
            Text("No runs yet. Your results stay on this Mac until you share one.")
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.ash)
        } else {
            VStack(spacing: 0) {
                ForEach(store.runs.prefix(40)) { run in
                    if run.id != store.runs.first?.id { HairlineDivider(subtle: true).padding(.leading, 16) }
                    row(run, wide: wide)
                }
            }.card().clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func row(_ run: BenchmarkRun, wide: Bool) -> some View {
        let r = run.result
        let isA = store.a == run.id
        let isB = store.b == run.id
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name ?? "Run").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone).lineLimit(1)
                Text([r.scene?.name ?? r.scene?.id, r.date?.formatted(.dateTime.day().month(.abbreviated).hour().minute())].compactMap { $0 }.joined(separator: ", "))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if r.scored {
                number(r.fps, "fps", bold: true)
                if wide {
                    number(r.windows?.fps_min, "slowest 5 s")
                    number(r.windows?.gpu_ms_mean, "GPU ms")
                }
                HStack(spacing: 4) {
                    abButton("A", active: isA, color: Palette.sodium) {
                        if store.b == run.id { store.b = store.a }
                        store.a = run.id
                    }
                    abButton("B", active: isB, color: Palette.teal) {
                        if store.a == run.id { store.a = store.b }
                        store.b = run.id
                    }
                }
                .accessibilityLabel("Compare \(r.name ?? "run") as A or B")
            } else {
                Tag("No score", color: Palette.ember).help((r.reasons ?? []).joined(separator: "\n"))
            }
            Menu {
                Button("Use its settings") { use(run) }.disabled(s.running || r.switches == nil)
                Button("Share it with its result…") { share(run) }.disabled(!r.scored || r.switches == nil || r.scene?.version == nil)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([run.folder]) }
                Divider()
                Button("Move to the Trash", role: .destructive) { store.remove(run) }
            } label: {
                Image(systemName: "ellipsis.circle").foregroundStyle(Palette.ash)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("More for \(r.name ?? "this run")")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(isA || isB ? Palette.plateElevated.opacity(0.6) : .clear)
    }

    private func abButton(_ letter: String, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(letter)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(active ? Palette.void : Palette.ash)
                .frame(width: 26, height: 22)
                .background(active ? color : Palette.well, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(active ? color : Palette.hairline, lineWidth: 1))
        }.buttonStyle(.plain)
    }

    private func number(_ value: Double?, _ label: String, bold: Bool = false) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value.map { String(format: "%.1f", $0) } ?? "–")
                .font(.system(size: 13, weight: bold ? .semibold : .regular))
                .foregroundStyle(bold ? Palette.bone : Palette.ash)
                .monospacedDigit()
            Text(label).font(.system(size: 11)).foregroundStyle(Palette.muted)
        }.frame(width: 72, alignment: .trailing).accessibilityElement(children: .combine)
    }

    private func use(_ run: BenchmarkRun) {
        guard let switches = run.result.switches else { return }
        SavedConfigs().add(SavedConfig(name: "Before \(run.result.name ?? "a benchmark")", from: s.settings, backup: true))
        s.settings = ConfigMapping.apply(switches, to: s.settings)
        store.message = "You now play with the settings of “\(run.result.name ?? "this run")”. Your earlier ones are in Configs → My configs."
    }

    private func share(_ run: BenchmarkRun) {
        let r = run.result
        guard let switches = r.switches, let fps = r.fps, let scene = r.scene, let version = scene.version else { return }
        sharing = Shared(config: SavedConfig(name: r.name ?? "", switches: switches),
                   result: .init(scene: scene.id, sceneVersion: version, fps: fps, low: r.windows?.fps_min, p99: r.windows?.p99_ms_median,
                         gpuMs: r.windows?.gpu_ms_mean, hitches: r.windows?.hitches, seconds: r.duration_s ?? scene.seconds))
    }

    // MARK: Comparison

    private static let colors: KeyValuePairs<String, Color> = ["A": Palette.sodium, "B": Palette.teal]

    @ViewBuilder private var comparison: some View {
        ScrollView {
            if let a = run(store.a), let b = run(store.b) {
                let verdict = Comparison(a: a, b: b)
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verdict.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.bone)
                        Text(verdict.detail).font(.system(size: 12.5)).foregroundStyle(Palette.ash).wraps()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Rectangle().fill(Palette.sodium).frame(width: 10, height: 2)
                            Text("A: “\(a.result.name ?? "run")”").font(.system(size: 12)).foregroundStyle(Palette.bone)
                        }
                        HStack(spacing: 6) {
                            Rectangle().fill(Palette.teal).frame(width: 10, height: 2)
                            Text("B: “\(b.result.name ?? "run")”").font(.system(size: 12)).foregroundStyle(Palette.bone)
                        }
                    }
                    BenchmarkChart(a: a, b: b, colors: Self.colors)
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                        GridRow {
                            Text("")
                            Text("A").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(Palette.sodium)
                            Text("B").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(Palette.teal)
                        }
                        figures("Frames per second", a.result.fps, b.result.fps, "%.1f")
                        figures("Slowest 5 seconds", a.result.windows?.fps_min, b.result.windows?.fps_min, "%.1f")
                        figures("Slowest 1% of frames", a.result.windows?.p99_ms_median, b.result.windows?.p99_ms_median, "%.0f ms")
                        figures("GPU time", a.result.windows?.gpu_ms_mean, b.result.windows?.gpu_ms_mean, "%.1f ms")
                        figures("Hitches", a.result.windows?.hitches.map(Double.init), b.result.windows?.hitches.map(Double.init), "%.0f")
                    }.font(.system(size: 12))
                    HairlineDivider()
                    differences(a, b)
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Run a scene twice, once with a setting changed, and the two results are compared here.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                    .wraps()
                    .padding(18)
            }
        }
    }

    private func figures(_ name: String, _ a: Double?, _ b: Double?, _ format: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(Palette.ash)
            Text(a.map { String(format: format, $0) } ?? "–").monospacedDigit().foregroundStyle(Palette.bone)
            Text(b.map { String(format: format, $0) } ?? "–").monospacedDigit().foregroundStyle(Palette.bone)
        }
    }

    @ViewBuilder private func differences(_ a: BenchmarkRun, _ b: BenchmarkRun) -> some View {
        if let one = a.result.switches, let two = b.result.switches {
            let list = ConfigFacts.changes(applying: one, to: ConfigMapping.apply(two, to: Settings()), in: .app)
            Text(list.isEmpty ? "Both used the same settings" : "What A changed")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.bone)
            ForEach(list) { change in
                VStack(alignment: .leading, spacing: 2) {
                    Text(change.name).foregroundStyle(Palette.muted)
                    Text("\(change.to), instead of \(change.from)").foregroundStyle(Palette.bone)
                }.font(.system(size: 12)).help(change.id)
            }
            let menu = a.result.menuDifferences(from: b.result)
            if !menu.isEmpty {
                Text("In the F10 menu, A had").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.bone)
                ForEach(menu, id: \.self) { Text($0).font(.system(size: 12)).foregroundStyle(Palette.ash).wraps() }
            }
            if a.result.app_version != b.result.app_version {
                Text("The runs are of different WinMac versions: \(a.result.app_version ?? "unknown") and \(b.result.app_version ?? "unknown").")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ember)
                    .wraps()
            }
        } else {
            Text("An older result does not hold its settings.").font(.system(size: 12)).foregroundStyle(Palette.muted)
        }
    }
}

/// The frame rate through the scene. The pointer shows both values of a moment.
/// Quarantined inside a recessed darkroom plate.
private struct BenchmarkChart: View {
    let a: BenchmarkRun
    let b: BenchmarkRun
    let colors: KeyValuePairs<String, Color>
    @State private var at: Double?

    private func near(_ run: BenchmarkRun, _ t: Double) -> Double? { run.points.min { abs($0.t - t) < abs($1.t - t) }?.fps }

    var body: some View {
        let all = (a.points + b.points).map(\.fps)
        if all.count > 2 {
            VStack(alignment: .leading, spacing: 8) {
                Text(at.map { t in String(format: "At %.0f s · A %.1f · B %.1f fps", t, near(a, t) ?? 0, near(b, t) ?? 0) } ?? "Frames per second through the scene")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.ash)
                    .monospacedDigit()
                Chart {
                    ForEach([("A", a), ("B", b)], id: \.0) { label, run in
                        ForEach(run.points, id: \.t) { point in
                            LineMark(x: .value("Seconds", point.t), y: .value("Frames per second", point.fps), series: .value("Run", label))
                                .foregroundStyle(by: .value("Run", label))
                                .lineStyle(StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                        }
                    }
                    if let at {
                        RuleMark(x: .value("Seconds", at))
                            .foregroundStyle(Palette.bone.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    }
                }
                .chartForegroundStyleScale(colors)
                .chartYScale(domain: ((all.min() ?? 0) - 1).rounded(.down)...((all.max() ?? 60) + 1).rounded(.up))
                .chartXSelection(value: $at)
                .chartXAxisLabel("Seconds")
                .frame(height: 168)
                .accessibilityLabel("Frame rate of runs A and B through the scene")
            }
            .padding(12)
            .darkWell()
        }
    }
}
