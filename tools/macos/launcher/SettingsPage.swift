// WinMac by sahib453 and the WinMac contributors, https://github.com/sahib453/WinMac. GPL-3.0-or-later, credit required: see NOTICE.
import SwiftUI

struct SettingsPage: View {
    @ObservedObject var s: Session
    let open: (Page) -> Void
    /// The option whose explanation shows. The launcher keeps it while another page is open.
    @Binding var selection: String?
    var onReset: () -> Void = {}
    var sidebarToggle: AnyView = AnyView(EmptyView())
    @State private var tab = SettingsTab.picture
    @AppStorage("settingsInspector") private var inspector = true

    private var shown: [Option] {
        let active = Set(s.settings.active.map(\.id))
        return tab.options.filter { option in
            // Options of a lighting mode that is not chosen would only confuse; the others stay, dimmed.
            // The one that All switches opened is shown too, with what it needs.
            active.contains(option.id) || option.id == selection || !(compute + hybrid).contains { $0.id == option.id }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader("Settings", subtitle: Page.settings.subtitle) {
                sidebarToggle
                Button("Reset all", action: onReset)
                    .buttonStyle(HairlineButtonStyle())
                    .help("Put every launch option back to its default")
                Button { inspector.toggle() } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(IconToolbarButtonStyle(active: inspector))
                    .help(inspector ? "Hide the explanation" : "Show the explanation")
                    .accessibilityLabel("Explanation")
            }
            SidePanel(title: "Explanation", shown: $inspector, width: 300) { page } side: {
                Explanation(s: s, option: shown.first { $0.id == selection } ?? shown.first)
            }
        }
        .onAppear {
            if let selection, let holding = SettingsTab.holding(selection) { tab = holding }
            else { selection = shown.first?.id }
        }
        .onChange(of: tab) { if !shown.contains(where: { $0.id == selection }) { selection = shown.first?.id } }
    }

    private var page: some View {
        PageBody {
            F10Note(s: s, wins: s.f10Wins().filter { !ConfigMapping.personal.contains($0.id) })
            if tab == .picture { FramePath(settings: s.settings) }
            // In a narrow window the five tabs do not fit beside the explanation: a menu takes their place.
            ViewThatFits(in: .horizontal) {
                SpectralTabBar(items: SettingsTab.allCases.map { ($0, $0.rawValue) }, selection: $tab)
                Picker("Section", selection: $tab) {
                    ForEach(SettingsTab.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu).fixedSize()
            }
            VStack(spacing: 0) {
                ForEach(shown) { option in
                    if option.id != shown.first?.id { HairlineDivider(subtle: true).padding(.leading, 18) }
                    OptionRow(s: s, option: option, selected: selection == option.id) { selection = option.id; inspector = true }
                }
            }
            .card()
            .clipShape(RoundedRectangle(cornerRadius: 8))
            extras
        }
    }

    @ViewBuilder private var extras: some View {
        switch tab {
        case .picture:
            if s.settings.values["RAYS"] == "1", s.settings.ignoredOverrides.contains(where: { s.settings.extra[$0] != nil }) {
                note("Hardware rays leaves out some of your extra switches for tracing and replacement shaders.")
            }
        case .effects:
            note("Turning an effect off leaves it out of the shaders that make it. The next start prepares those few shaders again.")
        case .speed:
            Panel(spacing: 10) {
                Text("Prepare shaders now").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.bone)
                Text("The game makes most shaders while you play, which can stutter in new places. Preparing them first avoids that. All takes much longer than Recent, which covers what you met in earlier sessions. Your settings stay as they are.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                    .wraps()
                HStack(spacing: 10) {
                    Button("Prepare recent") { s.start(prepareRecent: true); if s.running { open(.log) } }
                        .buttonStyle(HairlineButtonStyle())
                    Button("Prepare all") { s.start(prewarmMode: "pipelines"); if s.running { open(.log) } }
                        .buttonStyle(HairlineButtonStyle())
                }
                .disabled(s.running || s.needsSetup || s.settings.exe.isEmpty)
                .padding(.top, 2)
            }
        case .game:
            Panel {
                Toggle(isOn: $s.settings.keepLog) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Keep a log of each session").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone)
                        Text("Saved in bench-logs in the WinMac folder. Turn it on to look into a crash.")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.ash)
                    }
                }.toggleStyle(.switch)
            }
        case .world: EmptyView()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12.5)).foregroundStyle(Palette.ash).wraps()
    }
}

/// One option: what it is, its menu, and a way back to its default.
struct OptionRow: View {
    @ObservedObject var s: Session
    let option: Option
    var selected = false
    var select: (() -> Void)?
    @State private var hovered = false

    private var hint: String {
        switch option.id {
        case "RAYS": s.settings.lightingHint
        case "WINMAC_CONSOLE": s.settings.consoleHint
        case upscaler.id: s.settings.upscalerHint(fsrInstalled: s.fsrInstalled)
        case wineRuntime.id: s.settings.runtimeHint(arm64Installed: s.arm64Installed, crossArch: s.arm64CrossArch, outdated: s.arm64Outdated)
        default: option.hint
        }
    }

    var body: some View {
        let reason = s.settings.inactiveReason(option.id)
        let modified = s.settings.values[option.id] != nil
        HStack(spacing: 12) {
            if select != nil {
                EmissionRailTick(active: selected)
            }
            // Only the words choose the row. A gesture around the menu and the button could take their clicks.
            if let select {
                Button(action: select) { words(reason, modified: modified).contentShape(Rectangle()) }.buttonStyle(.plain)
                    .accessibilityHint("Explains this option")
            } else { words(reason, modified: modified) }
            if modified {
                Button { set(nil) } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Palette.ash)
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .help("Back to the default")
                .accessibilityLabel("Set \(option.name) back to its default")
            }
            OptionPicker(s: s, option: option) { select?() }
                .frame(width: 230, alignment: .trailing)
                .disabled(reason != nil)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 54)
        .background(selected ? Palette.plateElevated : (hovered ? Palette.plateElevated.opacity(0.45) : .clear))
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
        .help(option.id)
    }

    private func words(_ reason: String?, modified: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Text(option.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(reason == nil ? Palette.bone : Palette.muted)
                if modified && reason == nil {
                    Circle().fill(Palette.sodium).frame(width: 5, height: 5)
                }
            }
            if let reason {
                Text(reason).font(.system(size: 12)).foregroundStyle(Palette.ember).wraps()
            } else if select == nil {
                // Controls has no explanation beside the list, so it shows the whole hint.
                let text = hint.isEmpty ? Catalogue.app[option.id]?.summary ?? "" : hint
                if !text.isEmpty { Text(text).font(.system(size: 12)).foregroundStyle(Palette.ash).wraps() }
            } else if let info = Catalogue.app[option.id] {
                Text(info.gist).font(.system(size: 12)).foregroundStyle(Palette.ash).lineLimit(3)
            }
        }.padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func set(_ value: String?) {
        s.settings.choose(option.id, value)
        select?()
    }
}

/// The menu of an option, the same in Settings, Controls and All switches.
struct OptionPicker: View {
    @ObservedObject var s: Session
    let option: Option
    var changed: () -> Void = {}

    var body: some View {
        let isUpscaler = option.id == upscaler.id
        let fsr = !isUpscaler || s.fsrInstalled
        let grid = !isUpscaler || s.fsrReducedGrid
        return Picker(option.name, selection: Binding(
            get: { s.settings.values[option.id] }, set: { s.settings.choose(option.id, $0); changed() })) {
            Text(isUpscaler ? s.settings.upscalerDefault(fsrInstalled: fsr)
                 : PadOptions.byKey[option.id] != nil ? s.settings.padDefault(option) : defaultLabel).tag(nil as String?)
            ForEach(isUpscaler ? s.settings.upscalerChoices : option.id == "WINMAC_CONSOLE" ? s.settings.consoleChoices : option.choices, id: \.0) { value, label in
                Text(option.id == wineRuntime.id
                     ? s.settings.runtimeLabel(value, label, arm64Installed: s.arm64Installed, crossArch: s.arm64CrossArch)
                     : s.settings.upscalerLabel(value, label, fsrInstalled: fsr, reducedGrid: grid))
                    .tag(Optional(value))
                    .disabled((option.id == "WINMAC_OUTPUT" && !s.settings.supportsOutput(value))
                              || (!fsr && value.hasPrefix("fsr4-"))
                              || (!grid && Settings.needsReducedGrid(value))
                              || (option.id == wineRuntime.id && (!s.arm64Installed || (value == "arm64-crossarch" && !s.arm64CrossArch))))
            }
        }.labelsHidden()
    }

    /// "Default" says nothing; the catalogue knows the value behind it.
    private var defaultLabel: String {
        guard option.defaultLabel == "Default", let info = Catalogue.app[option.id] else { return option.defaultLabel }
        let value = info.defaultValue(family: MacHardware.familyNumber)
        guard !["unset", "unknown"].contains(value) else { return "Default" }
        let label = option.choices.first { $0.0 == value || (Double($0.0) != nil && Double($0.0) == Double(value)) }?.1 ?? info.label(value)
        return "\(label) (default)"
    }
}

/// Says which choices saved in the game beat the settings of the app, and takes them back.
struct F10Note: View {
    @ObservedObject var s: Session
    let wins: [F10Win]

    var body: some View {
        if !wins.isEmpty {
            VStack(spacing: 0) {
                SpectralTopRule(state: .caution)
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Palette.ember)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(wins.count == 1 ? "1 choice you made in the game with F10 is used instead"
                             : "\(wins.count) choices you made in the game with F10 are used instead")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.bone)
                            .wraps()
                        ForEach(wins) { win in
                            Text("\(win.name): \(win.chosen), not \(win.asked)")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.ash)
                                .wraps()
                        }
                    }
                    Spacer(minLength: 8)
                    Button(wins.count == 1 ? "Clear it" : "Clear them") { s.clearF10(wins) }
                        .buttonStyle(HairlineButtonStyle())
                        .disabled(s.running)
                        .help(s.running ? "Quit the game first." : "The game then uses the settings of WinMac. Your other F10 choices stay.")
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.plateElevated, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.ember.opacity(0.42), lineWidth: 1))
        } else if !s.f10Cleared.isEmpty {
            VStack(spacing: 0) {
                SpectralTopRule(state: .ready)
                HStack(spacing: 10) {
                    Text("Cleared. The game uses the settings of WinMac from the next start.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.bone)
                        .wraps()
                    Spacer(minLength: 8)
                    Button("Undo") { s.undoF10() }.buttonStyle(HairlineButtonStyle()).disabled(s.running)
                    Button("OK") { s.forgetF10() }.buttonStyle(HairlineButtonStyle())
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.plateElevated, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.teal.opacity(0.4), lineWidth: 1))
        }
    }
}

/// What the selected option does, beside the list.
private struct Explanation: View {
    @ObservedObject var s: Session
    let option: Option?

    private var live: String? {
        switch option?.id {
        case "RAYS": s.settings.lightingHint
        case "WINMAC_CONSOLE": s.settings.consoleHint
        case upscaler.id: s.settings.upscalerHint(fsrInstalled: s.fsrInstalled)
        case wineRuntime.id: s.settings.runtimeHint(arm64Installed: s.arm64Installed, crossArch: s.arm64CrossArch, outdated: s.arm64Outdated)
        default: option.flatMap { $0.hint.isEmpty ? nil : $0.hint }
        }
    }

    var body: some View {
        ScrollView {
            if let option {
                VStack(alignment: .leading, spacing: 14) {
                    Text(option.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.bone)
                    if let info = Catalogue.app[option.id] {
                        // The option's own text says more about its choices, and changes with the state of this Mac.
                        Text(live ?? info.summary)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Palette.bone.opacity(0.9))
                            .lineSpacing(3)
                            .wraps()
                        HairlineDivider()
                        SwitchFacts(info: info)
                    } else if let live {
                        Text(live).font(.system(size: 12.5)).foregroundStyle(Palette.ash).lineSpacing(3).wraps()
                    }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// The facts about a switch, the same in Settings and All switches.
struct SwitchFacts: View {
    let info: SwitchInfo
    /// The last list of shared configs this Mac loaded. Read once: the page is about explaining, not about news.
    private static let shared = ConfigCache.load()

    private var others: String? {
        let top = ConfigFacts.popular(info.key, in: Self.shared, catalogue: .app).prefix(3)
        guard let first = top.first, top.count > 1 || first.value != ConfigFacts.standard else { return nil }
        return top.map { "\($0.value): \($0.count)" }.joined(separator: ", ") + " of \(Self.shared.count) configs"
    }

    var body: some View {
        let mine = MacHardware.familyNumber
        VStack(alignment: .leading, spacing: 8) {
            Fact("Default", info.label(info.defaultValue(family: mine)))
            if let needs = info.needs { Fact("Needs", needs) }
            Fact("Status", info.status.label)
            if let others { Fact("Others use", others) }
        }
        // On a line of its own: a name broken with a hyphen could be copied wrongly.
        Text(info.key)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(Palette.sodium)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .textSelection(.enabled)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .darkWell()

        Text("TESTED ON")
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Palette.muted)
            .padding(.top, 4)

        VStack(alignment: .leading, spacing: 6) {
            ForEach(Catalogue.app.chips.families) { family in
                let result = info.tested?[String(family.family)]
                HStack(spacing: 10) {
                    SpectralDash(state: result == "measured" ? .live : result == "played" ? .ready : .inactive, width: 10)
                    Text(family.label + (family.family == mine ? " (this Mac)" : ""))
                        .foregroundStyle(family.family == mine ? Palette.bone : Palette.ash)
                    Spacer()
                    Text(result == "measured" ? "Measured" : result == "played" ? "Played" : "No result")
                        .foregroundStyle(result == nil ? Palette.muted : Palette.bone.opacity(0.85))
                }
                .font(.system(size: 12))
                .accessibilityElement(children: .combine)
            }
        }
        if let effect = info.effect {
            Text("RESULT")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Palette.muted)
                .padding(.top, 4)
            Text(effect)
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.bone.opacity(0.9))
                .lineSpacing(3)
                .textSelection(.enabled)
                .wraps()
        }
    }
}

/// How large the game draws, and how large the picture becomes, to scale.
/// Framed as a quarantined technical plate in the Spectral Darkroom system.
private struct FramePath: View {
    let settings: Settings

    var body: some View {
        let size = FrameMath.output(settings)
        let drawn = FrameMath.drawn(settings)
        let screen = FrameMath.screen
        let fit = min(196 / screen.width, 118 / screen.height)
        HStack(spacing: 24) {
            ZStack(alignment: .bottomLeading) {
                frame(screen, fit, Palette.muted, fill: 0, dashed: true)
                frame(CGSize(width: min(size.width, screen.width), height: min(size.height, screen.height)), fit, Palette.teal, fill: 0.08)
                frame(drawn, fit, Palette.sodium, fill: 0.22)
            }
            .padding(14)
            .darkWell()
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                let facts: [(String, String, Color)] = [
                    ("The game draws", "About " + FrameMath.spacedSize(drawn), Palette.sodium),
                    ("Upscaled to", FrameMath.spacedSize(size), Palette.teal),
                    ("Your display", FrameMath.spacedSize(screen), Palette.muted)
                ]
                // Side by side where they fit, else below each other.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 28) { ForEach(facts, id: \.0) { fact($0.0, $0.1, color: $0.2).fixedSize() } }
                    VStack(alignment: .leading, spacing: 8) { ForEach(facts, id: \.0) { fact($0.0, $0.1, color: $0.2).fixedSize() } }
                }
                Text(String(format: "%.1f million pixels are drawn for each frame. Fewer pixels means more frames per second.",
                            drawn.width * drawn.height / 1_000_000))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                    .wraps()
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func fact(_ name: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Rectangle().fill(color).frame(width: 8, height: 2)
                Text(name.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Palette.muted)
            }
            Text(value)
                .font(.system(size: 18, weight: .semibold))
                .fontWidth(.condensed)
                .monospacedDigit()
                .foregroundStyle(Palette.bone)
        }.accessibilityElement(children: .combine)
    }

    private func frame(_ size: CGSize, _ fit: CGFloat, _ color: Color, fill: Double, dashed: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(color.opacity(fill))
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(color.opacity(dashed ? 0.65 : 0.9),
                                  style: dashed ? StrokeStyle(lineWidth: 1, dash: [4, 3]) : StrokeStyle(lineWidth: 1.2))
            )
            .frame(width: max(8, size.width * fit), height: max(8, size.height * fit))
    }
}
