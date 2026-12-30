// WinMac by sahib453 and the WinMac contributors, https://github.com/sahib453/WinMac. GPL-3.0-or-later, credit required: see NOTICE.
import GameController
import SwiftUI

struct PlayPage: View {
    @ObservedObject var s: Session
    let open: (Page) -> Void
    @AppStorage("shaderAdviceSeen") private var adviceSeen = false
    @AppStorage("hdrAdviceSeen") private var hdrSeen = false
    @State private var hdrAdvice = false
    @State private var hdrScreen = false
    @State private var advice = false
    @State private var kept: String?
    @State private var apps: [OpenApp] = []
    @State private var showApps = false
    @State private var controllers = 0

    private let ram = MacHardware.ramGB
    private var recommended: (goal: Goal, why: String) {
        Goal.recommended(chips: Catalogue.app.chips, family: MacHardware.familyNumber, ram: ram, fanless: MacHardware.fanless)
    }

    var body: some View {
        PageBody {
            stage
                .alert(HDRAdvice.title, isPresented: $hdrAdvice) {
                    Button("Turn on HDR") { answerHDR(true, thenPlay: true) }
                    Button("Play without HDR") { answerHDR(false, thenPlay: true) }
                    Button("Cancel", role: .cancel) {}
                } message: { Text(HDRAdvice.text + "\n\n" + HDRAdvice.later) }
            if wantsHDR { hdrCard }
            goals
            HStack(alignment: .top, spacing: 14) {
                checks
                tips
            }
        }
        .task { await look() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await look() } }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in count() }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in count() }
        .alert("Before the first start", isPresented: $advice) {
            Button("Cancel", role: .cancel) {}
            Button("Start game") { adviceSeen = true; s.start() }
        } message: { Text(shaderAdvice) }
        .sheet(isPresented: $showApps) { OpenAppsSheet(apps: apps) { Task { await look() } } }
    }

    private func count() { controllers = GCController.controllers().count }

    private func look() async {
        count()
        hdrScreen = NSScreen.screens.contains { $0.maximumPotentialExtendedDynamicRangeColorComponentValue > 1 }
        let list = OpenApps.running()
        apps = await Task.detached { OpenApps.large(list) }.value
    }

    private var game: String {
        s.settings.exe.isEmpty ? "Choose your game"
            : URL(fileURLWithPath: s.settings.exe).deletingPathExtension().lastPathComponent
    }

    private func play() {
        if s.running { open(.log) }
        else if s.needsSetup { open(.setup) }
        else if s.settings.exe.isEmpty { s.choose("exe") }
        else if let issue = s.settings.problem(root: root) { s.error = issue }
        else if wantsHDR { hdrAdvice = true }
        else if adviceSeen { s.start() }
        else { advice = true }
    }

    /// HDR is offered until the player has answered, or has chosen about HDR in Settings or in the game.
    private var wantsHDR: Bool {
        !hdrSeen && !s.running && !s.needsSetup && !s.settings.exe.isEmpty
            && HDRAdvice.wanted(s.settings, f10: s.f10, chips: Catalogue.app.chips, family: MacHardware.familyNumber, screen: hdrScreen)
    }

    private func answerHDR(_ on: Bool, thenPlay: Bool = false) {
        hdrSeen = true
        if on { s.settings.choose("WINMAC_HDR", "1") }
        // The next question can only show once this one has closed.
        if thenPlay { DispatchQueue.main.async { play() } }
    }

    // MARK: - Live Pipeline Telemetry Readouts

    private var engineLabel: (value: String, state: SpectralState) {
        if s.needsSetup { return ("Setup needed", .caution) }
        let runtime = s.settings.wineArm64 ? "Native ARM64" : "Rosetta 2"
        return ("Ready · \(runtime)", .ready)
    }

    private var upscalerLabel: (value: String, state: SpectralState) {
        let raw = s.settings.values[upscaler.id]
        if let raw {
            let text = upscaler.choices.first { $0.0 == raw }?.1 ?? raw
            let boosted = raw.hasPrefix("fsr4-") || raw == "temporal"
            return (text, boosted ? .live : .ready)
        }
        return (s.fsrInstalled ? "FSR 4 Lite" : "MetalFX Temporal", .live)
    }

    private var renderOutputLabel: String {
        let drawn = FrameMath.drawn(s.settings)
        let out = FrameMath.output(s.settings)
        return "\(FrameMath.shortSize(drawn)) → \(FrameMath.shortSize(out))"
    }

    private var frameGenLabel: (value: String, state: SpectralState) {
        guard Settings.frameGeneration else { return ("Needs macOS 26", .inactive) }
        let isOff = s.settings.values["WINMAC_METALFX_FG"] == "0"
            || !s.settings.active.contains { $0.id == "WINMAC_METALFX_FG" }
        if isOff { return ("Off", .inactive) }
        let clean = s.settings.values["WINMAC_METALFX_FG_CLEAN"] != "0"
        return (clean ? "On · Clean-up" : "On", .live)
    }

    private var lightingLabel: (value: String, state: SpectralState) {
        switch s.settings.values["RAYS"] {
        case "1": return ("Hardware rays", .live)
        case "compute": return ("Compute rays", .live)
        case "hybrid": return ("Hybrid rays", .caution)
        default: return ("Stand-in fill", .inactive)
        }
    }

    // MARK: - Spectral Stage & Pipeline Rail

    private var stage: some View {
        let fg = frameGenLabel
        let rays = lightingLabel
        let eng = engineLabel
        let up = upscalerLabel

        return VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(game)
                        .font(.system(size: 36, weight: .semibold))
                        .fontWidth(.condensed)
                        .tracking(-0.3)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(Palette.bone)
                    Text(s.running ? s.status : s.needsSetup ? "Finish the setup first. It is a one-time job."
                         : s.settings.exe.isEmpty ? "WinMac plays a copy of the game that you own."
                         : "Ready to play with \(Goal.current(s.settings).map { "the goal “\($0.name)”" } ?? "your own settings").")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Palette.ash)
                }
                Spacer(minLength: 12)
                HStack(alignment: .center, spacing: 10) {
                    if !s.settings.exe.isEmpty && !s.running {
                        Button("Change game…") { s.choose("exe") }
                            .buttonStyle(HairlineButtonStyle(height: 36))
                    }
                    Button(action: play) {
                        Label(s.running ? "View log" : s.needsSetup ? "Set up WinMac" : s.settings.exe.isEmpty ? "Choose .exe" : "Play",
                              systemImage: s.running ? "text.alignleft" : s.needsSetup ? "arrow.down.circle" : s.settings.exe.isEmpty ? "folder.fill" : "play.fill")
                    }
                    .buttonStyle(Primary())
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, minHeight: 146, alignment: .bottomLeading)
            .background(
                SpectralContinuumBackdrop(
                    engineReady: !s.needsSetup,
                    frameGenOn: fg.state == .live,
                    raysOn: rays.state == .live || rays.state == .caution
                )
            )

            HairlineDivider()

            // Live 5-cell calibrated Spectral Pipeline Rail.
            HStack(spacing: 0) {
                pipelineCell("Engine", eng.value, state: eng.state)
                VerticalHairline()
                pipelineCell("Upscaler", up.value, state: up.state)
                VerticalHairline()
                pipelineCell("Render → Output", renderOutputLabel, state: .ready)
                VerticalHairline()
                pipelineCell("Frame Gen", fg.value, state: fg.state)
                VerticalHairline()
                pipelineCell("Lighting", rays.value, state: rays.state)
            }
            .background(Palette.well)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.hairline, lineWidth: 1))
    }

    private func pipelineCell(_ label: String, _ value: String, state: SpectralState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SpectralTopRule(state: state)
            VStack(alignment: .leading, spacing: 4) {
                Text(label.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(state == .caution ? Palette.ember : Palette.bone)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var hdrCard: some View {
        VStack(spacing: 0) {
            SpectralTopRule(state: .live)
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.sodium)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(HDRAdvice.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.bone)
                    Text(HDRAdvice.text).font(.system(size: 12.5)).foregroundStyle(Palette.bone.opacity(0.9)).wraps()
                    Text(HDRAdvice.later).font(.system(size: 12)).foregroundStyle(Palette.ash).wraps()
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 8) {
                    Button("Turn on HDR") { answerHDR(true) }.buttonStyle(Primary())
                    Button("No, thanks") { answerHDR(false) }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Palette.ash)
                }.fixedSize()
            }
            .padding(16)
        }
        .background(Palette.plateElevated, in: RoundedRectangle(cornerRadius: 8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.sodium.opacity(0.4), lineWidth: 1))
    }

    // MARK: - Goals

    private var goals: some View {
        let current = Goal.current(s.settings)
        let pick = recommended
        let own = ConfigFacts.own(s.settings, in: .app)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Heading("How should it run?")
                Spacer()
                Button("Change single settings →") { open(.settings) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Palette.sodium)
            }
            if current == nil { ownCard(own) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 4), spacing: 12) {
                ForEach(Goal.all) { goal in
                    let on = goal == current
                    let small = ram < goal.minGB
                    GoalCard(
                        goal: goal,
                        selected: on,
                        recommended: goal == pick.goal,
                        needsRAM: small ? goal.minGB : nil,
                        disabled: s.running || small
                    ) {
                        choose(goal, current: current)
                    }
                }
            }
            // A goal decides nine settings. What the player changed besides them stays, and is said here.
            if let current, !own.others.isEmpty {
                HStack(spacing: 8) {
                    Tag(own.others.count == 1 ? "1 setting of your own" : "\(own.others.count) settings of your own", color: Palette.sodium)
                    Text("on top of \(current.name): \(Self.names(own.others))")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.ash)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }.help(own.others.map(\.name).joined(separator: ", "))
            }
            F10Note(s: s, wins: s.f10Wins().filter { !ConfigMapping.personal.contains($0.id) })
            Text(kept ?? pick.why)
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.ash)
                .wraps()
        }
    }

    private static func names(_ list: [SettingChange]) -> String {
        list.prefix(3).map(\.name).joined(separator: ", ") + (list.count > 3 ? " and \(list.count - 3) more" : "")
    }

    /// Shown, as chosen, while the settings are none of the goals: else nothing here would say what the game runs with.
    private func ownCard(_ own: (goal: [SettingChange], others: [SettingChange])) -> some View {
        let all = own.goal + own.others
        return Button { open(.settings) } label: {
            VStack(spacing: 0) {
                SpectralTopRule(state: .live)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("Your own settings").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.bone)
                            Tag("In use", color: Palette.sodium)
                        }
                        Text(ConfigTitle.of(ConfigMapping.switches(from: s.settings)))
                            .font(.system(size: 12.5))
                            .foregroundStyle(Palette.bone.opacity(0.9))
                        if !all.isEmpty {
                            Text((all.count == 1 ? "1 setting is" : "\(all.count) settings are") + " not at the default: " + Self.names(all))
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.ash)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Text("Change")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Palette.sodium)
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(Palette.plateElevated, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.sodium.opacity(0.65), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(all.map { "\($0.name): \($0.to)" }.joined(separator: "\n"))
        .accessibilityAddTraits(.isSelected)
    }

    /// Choosing a goal replaces nine settings. A mix of the player's own is kept under Configs first.
    private func choose(_ goal: Goal, current: Goal?) {
        guard goal != current else { return }
        let own = current == nil && Goal.managed.contains { s.settings.values[$0] != nil }
        if own { SavedConfigs().add(SavedConfig(name: "Before \(goal.name)", from: s.settings, backup: true)) }
        s.settings = goal.apply(to: s.settings, ram: ram)
        kept = own ? "Your own settings are kept in Configs → My configs as “Before \(goal.name)”." : nil
    }

    // MARK: - Checks & Tips Plates

    private func check(_ text: String, state: SpectralState) -> some View {
        HStack(alignment: .center, spacing: 11) {
            SpectralDash(state: state)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(state == .caution ? Palette.ember : Palette.bone.opacity(0.92))
                .wraps()
        }
        .padding(.vertical, 5)
    }

    private var checks: some View {
        Panel(spacing: 4) {
            Text("BEFORE YOU PLAY")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(Palette.ash)
                .padding(.bottom, 8)
            if s.needsSetup {
                check("The engine is not installed yet", state: .caution)
            } else {
                check("The engine is ready", state: .ready)
                HairlineDivider(subtle: true)
                check(s.fsrInstalled ? "FSR 4 upscaler is installed" : "MetalFX upscales. FSR 4 is an optional part",
                      state: s.fsrInstalled ? .live : .inactive)
            }
            HairlineDivider(subtle: true)
            check(controllers == 0 ? "No controller connected. Keyboard and mouse work"
                  : controllers == 1 ? "Controller connected" : "\(controllers) controllers connected",
                  state: controllers == 0 ? .inactive : .ready)
            // While the game runs it is itself the largest of them.
            if !s.running, let largest = apps.first {
                HairlineDivider(subtle: true)
                check(apps.count == 1 ? "\(largest.name) uses \(largest.size) of memory"
                      : "\(apps.count) open apps use \(OpenApp(id: 0, name: "", bytes: apps.map(\.bytes).reduce(0, +)).size) of memory",
                      state: .caution)
                Button("Review open apps…") { showApps = true }
                    .buttonStyle(HairlineButtonStyle())
                    .padding(.top, 6)
            }
        }
    }

    private var tips: some View {
        Panel(spacing: 4) {
            Text("IN THE GAME")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(Palette.ash)
                .padding(.bottom, 8)
            if s.settings.values["WINMAC_SETTINGS_MENU"] != "0" {
                tip("F10", "Quick settings. On a MacBook, fn + F10")
                HairlineDivider(subtle: true)
            }
            tip("F6", "Frees the mouse. Click the window to catch it again")
            HairlineDivider(subtle: true)
            tip("View + Menu", "Quick settings on a controller")
            Text("Quit from the game’s own menu, or close its window.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .padding(.top, 8)
                .wraps()
        }
    }

    private func tip(_ key: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(key)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.sodium)
                .frame(width: 82, alignment: .leading)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.bone.opacity(0.9))
                .wraps()
        }
        .padding(.vertical, 5)
    }
}

private struct GoalCard: View {
    let goal: Goal
    let selected: Bool
    let recommended: Bool
    let needsRAM: Int?
    let disabled: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                if selected {
                    SpectralTopRule(state: .live)
                } else {
                    Color.clear.frame(height: 4)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(goal.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.bone)
                    Text(goal.detail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.ash)
                        .lineSpacing(2)
                        .wraps()
                    Spacer(minLength: 8)
                    if recommended {
                        Tag("Recommended", color: selected ? Palette.sodium : Palette.teal)
                    } else if let needsRAM {
                        Tag("Needs \(needsRAM) GB", color: Palette.ember)
                    }
                }
                .padding(15)
                .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            }
            .contentShape(Rectangle())
            .background(
                selected ? Palette.plateElevated : (hovered && !disabled ? Palette.plateElevated.opacity(0.65) : Palette.plate),
                in: RoundedRectangle(cornerRadius: 8)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(selected ? Palette.sodium.opacity(0.75) : (hovered && !disabled ? Palette.hairlineStrong : Palette.hairline), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(needsRAM != nil ? 0.55 : 1)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct OpenAppsSheet: View {
    let apps: [OpenApp]
    let refresh: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Make room for the game").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.bone)
            Text(MacHardware.ramGB <= 16
                 ? "The game needs most of this Mac’s \(MacHardware.ramGB) GB. Quit what you do not need. Each app can still ask you to save."
                 : "These apps use more than 1 GB each. Quit what you do not need. Each app can still ask you to save.")
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.ash)
                .wraps()
            if apps.isEmpty {
                Text("No large apps are open now.").font(.system(size: 13)).foregroundStyle(Palette.ash)
            } else {
                Panel(spacing: 0) {
                    ForEach(apps) { app in
                        if app.id != apps.first?.id { HairlineDivider(subtle: true) }
                        HStack {
                            Text(app.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone)
                            Spacer()
                            Text(app.size).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Palette.ash)
                            Button("Quit") {
                                OpenApps.quit(app)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: refresh)
                            }
                            .buttonStyle(HairlineButtonStyle())
                            .accessibilityLabel("Quit \(app.name)")
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(Primary()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .darkSheet()
    }
}
