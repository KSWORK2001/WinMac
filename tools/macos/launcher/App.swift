// WinMac by sahib453 and the WinMac contributors, https://github.com/sahib453/WinMac. GPL-3.0-or-later, credit required: see NOTICE.
import SwiftUI

@main
struct WinMacApp: App {
    @StateObject private var session = Session()
    @StateObject private var updater = Updater()
    @State private var sidebarVisible = true

    var body: some Scene {
        Window("WinMac", id: "main") {
            Launcher(s: session, updater: updater, sidebarVisible: $sidebarVisible)
                .onAppear { if !session.profile.isolated { updater.check() } }
                .frame(minWidth: 1000, minHeight: 640)
                .tint(Palette.sodium)
                .preferredColorScheme(.dark)
                .background(WindowChromeConfigurator())
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in session.readF10() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in session.cleanUp() }
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .sidebar) {
                Button(sidebarVisible ? "Hide Sidebar" : "Show Sidebar") {
                    withAnimation(.easeOut(duration: 0.18)) { sidebarVisible.toggle() }
                }
                .keyboardShortcut("s", modifiers: [.command, .control])
            }
            CommandGroup(after: .appInfo) {
                Button(updater.checking ? "Checking for Updates…" : "Check for Updates…") {
                    updater.check(manual: true)
                    NSApp.windows.first { $0.title == "WinMac" }?.makeKeyAndOrderFront(nil)
                }.disabled(updater.checking || updater.installing)
            }
        }
    }
}

enum Page: String, CaseIterable, Identifiable {
    case play = "Play", settings = "Settings", controls = "Controls", configs = "Configs", benchmarks = "Benchmarks"
    case setup = "Setup", switches = "All switches", log = "Log", help = "Help"
    var id: String { rawValue }
    static let main: [Page] = [.play, .settings, .controls, .configs, .benchmarks]
    static let tools: [Page] = [.setup, .switches, .log, .help]
    var icon: String {
        switch self {
        case .play: "play.fill"
        case .settings: "slider.horizontal.3"
        case .controls: "gamecontroller"
        case .configs: "square.grid.2x2"
        case .benchmarks: "gauge.with.dots.needle.50percent"
        case .setup: "arrow.down.circle"
        case .switches: "switch.2"
        case .log: "text.alignleft"
        case .help: "questionmark.circle"
        }
    }
    var subtitle: String {
        switch self {
        case .settings: "Saved as you change them. Used the next time you play."
        case .configs: "Settings that players share"
        case .switches: "For testing and fine tuning. Most players only need Settings."
        default: ""
        }
    }
}

struct Launcher: View {
    @ObservedObject var s: Session
    @ObservedObject var updater: Updater
    @Binding var sidebarVisible: Bool
    @State private var page: Page = .play
    @State private var option: String?
    @State private var reset = false
    @State private var copied = false
    @State private var firstVisit = true

    var body: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                sidebar
                    .frame(width: 228)
                    .transition(.move(edge: .leading))
                VerticalHairline()
            }
            VStack(spacing: 0) {
                update
                detail
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.void)
        }
        .ignoresSafeArea(.container, edges: .top)
        .environment(\.sidebarVisible, sidebarVisible)
        .onAppear {
            if firstVisit && s.needsSetup { page = .setup }
            firstVisit = false
        }
        .disabled(updater.installing)
        .alert("WinMac Updates", isPresented: Binding(get: { updater.notice != nil }, set: { if !$0 { updater.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(updater.notice ?? "") }
        .alert("WinMac", isPresented: Binding(get: { s.error != nil }, set: { if !$0 { s.error = nil } })) {
            Button("View log") { page = .log }
            Button("OK", role: .cancel) {}
        } message: { Text(s.error ?? "") }
        .alert("Reset all launch options?", isPresented: $reset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) { s.settings = s.profile.reset(s.settings) }
        } message: { Text("Settings, Controls and All switches go back to their defaults. Your game, its folder and your F10 choices stay.") }
    }

    // MARK: - 50% Translucent Obsidian Sidebar with Continuous Calibrated Rail

    private var sidebar: some View {
        ZStack(alignment: .leading) {
            TranslucentSidebarBackground()
            Palette.sidebarTint

            // Continuous off-centre calibrated vertical rail running from header to footer through RailNode ticks (x = 22pt).
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: 52)
                Rectangle()
                    .fill(Palette.bone.opacity(0.14))
                    .frame(width: 1)
                    .padding(.leading, 21.5)
                Color.clear.frame(height: 76)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                // 52pt header matching PageHeader baseline, with traffic-light clearance on left.
                ZStack {
                    WindowDragArea()
                    HStack(spacing: 6) {
                        Spacer()
                        Text("WINMAC")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 52)
                HairlineDivider()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Page.main) { navItem($0) }

                        sectionLabel("This Mac")
                            .padding(.top, 14)
                        ForEach(Page.tools) { navItem($0) }

                        sectionLabel("WinMac")
                            .padding(.top, 14)
                        externalLink("Community", "arrow.up.right", "https://fluxer.gg/z1ZmC3sG")
                    }
                    .padding(.top, 10)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 12)
                }

                Spacer(minLength: 0)
                HairlineDivider()
                macFooter
            }
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.0)
            .foregroundStyle(Palette.muted)
            .padding(.leading, 24)
            .padding(.trailing, 10)
            .padding(.vertical, 6)
    }

    private func navItem(_ target: Page) -> some View {
        SidebarRow(
            title: target.rawValue,
            icon: target.icon,
            active: page == target,
            badgeText: target == .setup && s.needsSetup ? "!" : (target == .log && s.running ? (s.settingUp ? "Setup" : s.benchmarking ? "Bench" : "Live") : nil),
            badgeColor: target == .setup ? Palette.ember : Palette.sodium
        ) {
            page = target
        }
    }

    private func externalLink(_ name: String, _ icon: String, _ address: String) -> some View {
        Link(destination: URL(string: address)!) {
            HStack(spacing: 10) {
                RailNode(active: false)
                Image(systemName: "person.2")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 16)
                Text(name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ash)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var macFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(MacHardware.chipName.isEmpty ? "This Mac" : MacHardware.chipName) · \(MacHardware.ramGB) GB")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.bone)
            Text(MacHardware.kind.isEmpty ? "macOS \(MacHardware.macOS)" : "\(MacHardware.kind) · macOS \(MacHardware.macOS)")
                .font(.system(size: 11))
                .foregroundStyle(Palette.ash)
            HStack(spacing: 6) {
                Circle()
                    .fill(s.running ? Palette.sodium : s.needsSetup ? Palette.ember : Palette.teal)
                    .frame(width: 5.5, height: 5.5)
                Text(s.status)
                    .foregroundStyle(s.running ? Palette.sodium : Palette.muted)
                Spacer()
                if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                    Text("v" + version)
                        .foregroundStyle(Palette.muted)
                        .monospacedDigit()
                }
            }
            .font(.system(size: 11))
            .padding(.top, 2)
        }
        .lineLimit(1)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Pages

    @ViewBuilder private var detail: some View {
        switch page {
        case .play:
            VStack(spacing: 0) {
                PageHeader("Play") {
                    sidebarToggleButton
                    Button("Reset all") { reset = true }
                        .buttonStyle(HairlineButtonStyle())
                        .help("Put every launch option back to its default")
                }
                PlayPage(s: s) { page = $0 }
            }
        case .settings:
            SettingsPage(s: s, open: { page = $0 }, selection: $option, onReset: { reset = true }, sidebarToggle: sidebarToggleButton)
        case .controls:
            VStack(spacing: 0) {
                PageHeader("Controls") {
                    sidebarToggleButton
                    Button("Reset all") { reset = true }
                        .buttonStyle(HairlineButtonStyle())
                        .help("Put every launch option back to its default")
                }
                PageBody {
                    if s.profile.isolated {
                        Label("Separate profile", systemImage: "person.crop.circle")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Palette.sodium)
                    }
                    F10Note(s: s, wins: s.f10Wins().filter { ConfigMapping.personal.contains($0.id) })
                    Controls(settings: s.settings)
                    VStack(spacing: 0) {
                        let shown = inputOptions.filter { opt in s.settings.active.contains { $0.id == opt.id } }
                        ForEach(shown) { opt in
                            if opt.id != shown.first?.id { HairlineDivider(subtle: true).padding(.leading, 18) }
                            OptionRow(s: s, option: opt)
                            if opt.id == "WINMAC_KEYMAP" {
                                HairlineDivider(subtle: true).padding(.leading, 18)
                                DualSenseControls(settings: $s.settings, seed: s.profile.seed)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                            }
                        }
                    }
                    .card()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        case .configs:
            ConfigsPage(s: s, sidebarToggle: sidebarToggleButton)
        case .benchmarks:
            BenchmarksPage(s: s, open: { page = $0 }, sidebarToggle: sidebarToggleButton)
        case .setup:
            VStack(spacing: 0) {
                PageHeader("Setup") { sidebarToggleButton }
                PageBody { system }
            }
        case .switches:
            SwitchesPage(s: s, show: { key in
                if SettingsTab.holding(key) != nil { option = key; page = .settings } else { page = .controls }
            }, onReset: { reset = true }, sidebarToggle: sidebarToggleButton)
        case .log:
            VStack(spacing: 0) {
                PageHeader("Log") {
                    sidebarToggleButton
                    if let log = s.log {
                        Button("Show log in Finder") { NSWorkspace.shared.activateFileViewerSelecting([log]) }
                            .buttonStyle(HairlineButtonStyle())
                    }
                }
                PageBody { session }
            }
        case .help:
            VStack(spacing: 0) {
                PageHeader("Help") { sidebarToggleButton }
                PageBody { help }
            }
        }
    }

    private var sidebarToggleButton: AnyView {
        AnyView(
            Group {
                if !sidebarVisible {
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) { sidebarVisible = true }
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .buttonStyle(IconToolbarButtonStyle())
                    .help("Show Sidebar")
                    .accessibilityLabel("Show Sidebar")
                }
            }
        )
    }

    @ViewBuilder private var update: some View {
        if let release = updater.available {
            VStack(spacing: 0) {
                SpectralTopRule(state: .live)
                HStack(spacing: 12) {
                    if updater.installing {
                        ProgressView().controlSize(.small)
                        Text(release.mirror == nil ? "Installing \(release.tag_name)… Keep WinMac open."
                             : "Building \(release.tag_name) from the mirror (a few minutes)… Keep WinMac open.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Palette.bone)
                        Spacer()
                    } else {
                        Text("WinMac \(release.tag_name) is available.")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.bone)
                        if release.mirror != nil {
                            Text("From the mirror, as GitHub didn’t answer.")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.ash)
                        }
                        Spacer()
                        if release.mirror == nil {
                            Link("Release notes", destination: URL(string: "https://github.com/sahib453/WinMac/releases/latest")!)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Palette.sodium)
                        }
                        Button("Later") { updater.available = nil }
                            .buttonStyle(HairlineButtonStyle())
                        Button("Update & Restart") { updater.install() }
                            .buttonStyle(Primary())
                            .disabled(s.profile.isolated || s.running || updater.checking)
                            .help("Finish setup or stop the game before updating.")
                    }
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 10)
                .background(Palette.plateElevated)
                HairlineDivider()
            }
        }
    }

    func path(_ label: String, _ value: String, _ kind: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.bone)
                Text(value.isEmpty ? "None selected" : value)
                    .font(.system(size: 12, design: value.isEmpty ? .default : .monospaced))
                    .foregroundStyle(value.isEmpty ? Palette.muted : Palette.ash)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(value)
            }
            Spacer()
            if kind == "toml" && !value.isEmpty {
                Button("Clear") { s.settings.profile = "" }
                    .buttonStyle(HairlineButtonStyle())
            }
            Button("Choose…") { s.choose(kind) }
                .buttonStyle(HairlineButtonStyle())
        }
    }

    var system: some View {
        Group {
            SetupSteps(s: s) { page = $0 }
            // First the one engine that every player needs.
            if !s.needsSetup || s.settings.wineArm64 {
                Heading("Optional parts")
                SetupGuide(s: s, part: .extras) { page = .log }
            }
            Heading("Files")
            Panel {
                path("Game executable", s.settings.exe, "exe")
                HairlineDivider(subtle: true)
                path("Game folder", s.settings.folder, "folder")
                HairlineDivider(subtle: true)
                path("Optional title profile", s.settings.profile, "toml")
                Text("Choosing an executable sets the game folder to its parent. For nested executables, choose the game’s root folder separately.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ash)
                    .wraps()
            }
            Heading("Saves")
            Panel {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Saves folder")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.bone)
                        Text(s.savesFolder.path)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Palette.ash)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(s.savesFolder.path)
                    }
                    Spacer()
                    Button("Show in Finder") {
                        try? fm.createDirectory(at: s.savesFolder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(s.savesFolder)
                    }.buttonStyle(HairlineButtonStyle())
                    if !s.savesDefault {
                        Button("Use default") { s.resetSavesFolder() }
                            .buttonStyle(HairlineButtonStyle())
                            .disabled(s.running)
                    }
                    Button("Change…") { s.chooseSavesFolder() }
                        .buttonStyle(HairlineButtonStyle())
                        .disabled(s.running)
                }
                Text(s.savesShared
                     ? "Saves, in-game settings and controls, shared by Rosetta 2 and Native ARM64 Wine. Changing the folder copies everything into the new one and leaves the old one as it is; when two copies differ, the newest saves are used and the other copy goes to Backups in the folder."
                     : "WINMAC_DATA_DIR, WINMAC_SAVES_FOLDER=0 or data_dir in winmac.toml keeps saves elsewhere, so this folder is not used.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ash)
                    .wraps()
            }
        }
    }

    var session: some View {
        Group {
            Panel(spacing: 12) {
                HStack(spacing: 10) {
                    SpectralDash(state: s.running ? .live : s.needsSetup ? .caution : .ready)
                    Text(s.status)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.bone)
                    Spacer()
                    if let log = s.log {
                        Button("Show log in Finder") { NSWorkspace.shared.activateFileViewerSelecting([log]) }
                            .buttonStyle(HairlineButtonStyle())
                    }
                }
                Text(s.settingUp ? "Keep WinMac open during setup. When setup completes, return to Play and choose your game."
                     : "Quit from the game menu or close its window. The latest output appears below.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                ScrollView {
                    Text(s.output.isEmpty ? "Waiting for output…" : String(s.output.suffix(1600)))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(s.output.isEmpty ? Palette.muted : Palette.bone)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                .frame(minHeight: 220, maxHeight: 380)
                .darkWell()
            }
            if s.profile.isolated {
                Panel {
                    Text("Separate launch profile. Use Play here to keep the wrapper’s Wine environment and permissions.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.ash)
                }
            } else {
                Heading("Next launch from the WinMac folder")
                Panel(spacing: 12) {
                    Text(s.settings.command)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.bone)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .darkWell()
                    Button(copied ? "Copied" : "Copy command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(s.settings.command, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                    }
                    .buttonStyle(HairlineButtonStyle(emphasized: copied))
                    .disabled(s.settings.exe.isEmpty)
                }
            }
        }
    }

    func openFile(_ name: String) {
        NSWorkspace.shared.open(root.appendingPathComponent(name))
    }

    var help: some View {
        Group {
            Heading("The first start")
            Panel {
                Text(shaderAdvice)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.bone)
                    .lineSpacing(4)
                    .wraps()
            }
            Heading("When something is wrong")
            Panel(spacing: 12) {
                helpEntry("The window stays black.", "Look at Setup for missing parts, then turn off Retina resolution under Settings → Picture.")
                HairlineDivider(subtle: true)
                helpEntry("The game stops.", "Turn on “Keep a log of each session” under Settings → Game, and play again. The log says more.")
                HairlineDivider(subtle: true)
                helpEntry("It runs slowly.", "Choose a calmer goal on Play, or lower Render quality under Settings → Picture.")
                HStack(spacing: 8) {
                    Button("Mac guide") { openFile("docs/macos.md") }.buttonStyle(HairlineButtonStyle())
                    Button("Tuning guide") { openFile("docs/tuning.md") }.buttonStyle(HairlineButtonStyle())
                    Button("Open the log") { page = .log }.buttonStyle(HairlineButtonStyle())
                }
                .padding(.top, 4)
            }
            Heading("Community")
            Panel(spacing: 10) {
                Text("Ask questions, share results and follow development with other players on the WinMac community server on Fluxer.")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ash)
                    .wraps()
                Link("Join the community on Fluxer ↗", destination: URL(string: "https://fluxer.gg/z1ZmC3sG")!)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.sodium)
            }
        }
    }

    private func helpEntry(_ lead: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(lead).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.bone)
            Text(detail).font(.system(size: 12.5)).foregroundStyle(Palette.ash).wraps()
        }
    }
}

private struct RailNode: View {
    let active: Bool
    var body: some View {
        ZStack {
            if active {
                // Doubled horizontal sodium registration tick crossing the calibrated vertical rail.
                VStack(spacing: 1.5) {
                    Rectangle().fill(Palette.sodium).frame(width: 11, height: 1.5)
                    Rectangle().fill(Palette.sodium.opacity(0.55)).frame(width: 11, height: 1)
                }
            } else {
                Rectangle().fill(Palette.bone.opacity(0.22)).frame(width: 6, height: 1)
            }
        }
        .frame(width: 12, height: 14)
        .animation(.easeOut(duration: 0.16), value: active)
    }
}

private struct SidebarRow: View {
    let title: String
    let icon: String
    let active: Bool
    let badgeText: String?
    let badgeColor: Color
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                RailNode(active: active)
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Palette.sodium : (hovered ? Palette.bone.opacity(0.9) : Palette.muted))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? Palette.bone : (hovered ? Palette.bone.opacity(0.92) : Palette.ash))
                Spacer(minLength: 4)
                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(badgeColor.opacity(0.35), lineWidth: 1))
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .background(
                active ? Palette.bone.opacity(0.06) : (hovered ? Palette.bone.opacity(0.03) : .clear),
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
    }
}
