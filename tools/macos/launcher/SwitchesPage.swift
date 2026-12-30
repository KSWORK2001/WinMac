// WinMac by sahib453 and the WinMac contributors, https://github.com/sahib453/WinMac. GPL-3.0-or-later, credit required: see NOTICE.
import SwiftUI

/// Every launch switch with its explanation, for testing and fine tuning. Each one is changed right in the list.
struct SwitchesPage: View {
    @ObservedObject var s: Session
    /// Opens Settings or Controls at an option that lives there.
    let show: (String) -> Void
    var onReset: () -> Void = {}
    var sidebarToggle: AnyView = AnyView(EmptyView())
    @State private var search = ""
    @State private var group = "All"
    @State private var onlyMine = false
    @State private var scripts = false
    @State private var selection: String?
    @AppStorage("switchInspector") private var inspector = true

    private static let managed = PadOptions.keys.union(allOptions.map(\.id))
    /// Set from the game's path and the runtime choice, never by hand.
    private static let automatic: Set<String> = ["WINMAC_GAME_DIR", "WINMAC_TITLE_PROFILE", "WINMAC_GPU", "WINMAC_GAME_EXE"]

    private func isSet(_ key: String) -> Bool { s.settings.chosen(key) != nil }

    private var list: [SwitchInfo] {
        var all = Catalogue.app.switches.filter { !Self.automatic.contains($0.key) }
        // Switches the player added by name, which the catalogue does not know.
        for key in s.settings.extra.keys where Catalogue.app[key] == nil { all.append(Self.unknown(key)) }
        return all.filter {
            (scripts || $0.status != .internal || isSet($0.key)) && (group == "All" || $0.group == group)
                && (!onlyMine || isSet($0.key)) && (search.isEmpty || $0.matches(search))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func unknown(_ key: String) -> SwitchInfo {
        SwitchInfo(key: key, name: key, summary: "You added this switch by name. WinMac has no description of it.", group: "Setup",
                   values: "any value", default: "unset", status: .experiment)
    }

    /// The switch in the panel. It stays while its value changes, also when the change takes it out of the list.
    private func chosen(_ items: [SwitchInfo]) -> SwitchInfo? {
        guard let selection else { return items.first }
        return Catalogue.app[selection] ?? Self.unknown(selection)
    }

    /// After another search or filter the panel follows the list.
    private func follow() {
        let items = list
        if !items.contains(where: { $0.key == selection }) { selection = items.first?.key }
    }

    var body: some View {
        let items = list
        VStack(spacing: 0) {
            PageHeader("All switches", subtitle: Page.switches.subtitle) {
                sidebarToggle
                DarkSearchField(prompt: "Name, or what it does", text: $search)
                Button("Reset all", action: onReset)
                    .buttonStyle(HairlineButtonStyle())
                    .help("Put every launch option back to its default")
                Button { inspector.toggle() } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(IconToolbarButtonStyle(active: inspector))
                    .help(inspector ? "Hide the explanation" : "Show the explanation")
                    .accessibilityLabel("Explanation")
            }
            SidePanel(title: "Explanation", shown: $inspector) { page(items) } side: { detail(chosen(items)) }
        }
        .onAppear(perform: follow)
        .onChange(of: search) { follow() }
        .onChange(of: group) { follow() }
        .onChange(of: onlyMine) { follow() }
        .onChange(of: scripts) { follow() }
    }

    private func page(_ items: [SwitchInfo]) -> some View {
        let f10 = Dictionary(uniqueKeysWithValues: s.f10Wins().map { ($0.id, $0) })
        let custom = search.trimmingCharacters(in: .whitespaces).uppercased()
        let addable = Settings.validCustomKey(custom) && Catalogue.app[custom] == nil && s.settings.extra[custom] == nil
            && !Settings.optionKeys.contains(custom)
        // Beside an open explanation a small window leaves no room for the extra columns.
        return GeometryReader { space in
            let wide = space.size.width > 640
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Picker("Group", selection: $group) {
                        Text("All groups").tag("All")
                        Divider()
                        ForEach(Catalogue.groups, id: \.self) { Text($0).tag($0) }
                    }.fixedSize()
                    if wide {
                        filters
                    } else {
                        Menu("Show") { filters }.fixedSize()
                    }
                    Spacer()
                    Text(items.count == 1 ? "1 switch" : "\(items.count) switches")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .monospacedDigit()
                        .fixedSize()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Palette.void)
                HairlineDivider()

                if items.isEmpty && !addable {
                    VStack(spacing: 10) {
                        Image(systemName: "switch.2")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(Palette.muted)
                        Text(onlyMine && search.isEmpty ? "Nothing changed yet" : "No switch found")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.bone)
                        Text(onlyMine && search.isEmpty ? "Every switch is at its default." : "Try another word, or type a full WINMAC_ name to add a switch of your own.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Palette.ash)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.void)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if addable {
                                HStack {
                                    Text("Add custom switch \(custom)")
                                        .font(.system(size: 13, design: .monospaced))
                                        .foregroundStyle(Palette.sodium)
                                    Spacer()
                                    Button("Add \(custom)") {
                                        s.settings.extra[custom] = ""
                                        selection = custom
                                        group = "All"
                                        search = ""
                                    }.buttonStyle(HairlineButtonStyle(emphasized: true))
                                }
                                .padding(.horizontal, 24)
                                .padding(.vertical, 12)
                                HairlineDivider()
                            }
                            ForEach(items) { info in
                                SwitchRow(
                                    s: s,
                                    info: info,
                                    f10: f10[info.key],
                                    wide: wide,
                                    selected: selection == info.key
                                ) {
                                    selection = info.key
                                }
                                HairlineDivider(subtle: true).padding(.leading, 24)
                            }
                        }
                        .padding(.bottom, 20)
                    }
                    .background(Palette.void)
                }
            }
        }
    }

    @ViewBuilder private var filters: some View {
        Toggle("Only what I changed", isOn: $onlyMine)
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ash)
            .fixedSize()
        Toggle("Script names too", isOn: $scripts)
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ash)
            .fixedSize()
            .help("Paths and names that the launch scripts set by themselves")
    }

    private func detail(_ info: SwitchInfo?) -> some View {
        ScrollView {
            if let info {
                VStack(alignment: .leading, spacing: 14) {
                    Text(info.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.bone)
                        .textSelection(.enabled)
                    Text(info.summary)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.bone.opacity(0.9))
                        .lineSpacing(3)
                        .wraps()
                    if let win = s.f10Wins().first(where: { $0.id == info.key }) {
                        Text("You chose \(win.chosen) in the game with F10. It is used instead of \(win.asked).")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Palette.ember)
                            .wraps()
                        Button("Clear the F10 choice") { s.clearF10([win]) }
                            .buttonStyle(HairlineButtonStyle())
                            .disabled(s.running)
                    }
                    if Self.managed.contains(info.key) {
                        if let reason = s.settings.inactiveReason(info.key), !PadOptions.keys.contains(info.key) {
                            Text(reason).font(.system(size: 12.5)).foregroundStyle(Palette.ember).wraps()
                        }
                        Button("Open in " + (SettingsTab.holding(info.key) == nil ? "Controls" : "Settings")) { show(info.key) }
                            .buttonStyle(HairlineButtonStyle(emphasized: true))
                    } else {
                        // A field of its own for each switch: a shared one would carry typed text over to the next.
                        VStack(alignment: .leading, spacing: 8) { value(info) }.id(info.key)
                    }
                    HairlineDivider()
                    if info.choices == nil { Fact("Values", info.values) }
                    SwitchFacts(info: info)
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func value(_ info: SwitchInfo) -> some View {
        let key = info.key
        if let decider = s.settings.decider(key) {
            Text("\(decider.name) decides this one, so a value set here is left out.")
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.ember)
                .wraps()
            HStack(spacing: 8) {
                Button("Open \(decider.name)") { show(decider.id) }.buttonStyle(HairlineButtonStyle())
                if s.settings.extra[key] != nil {
                    Button("Remove my value") { s.settings.extra[key] = nil }.buttonStyle(HairlineButtonStyle())
                }
            }
        } else {
            if let reason = s.settings.blocked(info.key) {
                Text(reason).font(.system(size: 12.5)).foregroundStyle(Palette.ember).wraps()
            }
            // One of the launcher's own options has a menu for every value it may have, a typed colour aside.
            if Settings.optionKeys.contains(info.key) {
                SwitchControl(s: s, info: info)
            } else {
                own(info)
            }
        }
    }

    private func own(_ info: SwitchInfo) -> some View {
        let key = info.key
        return VStack(alignment: .leading, spacing: 8) {
            Toggle("Use my own value", isOn: Binding(
                get: { s.settings.extra[key] != nil }, set: { s.settings.extra[key] = $0 ? s.settings.extra[key] ?? "" : nil }))
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.bone)
            if let current = s.settings.extra[key] {
                // A field that is just going away may still send its text: that must not bring the value back.
                TextField("Value", text: Binding(
                    get: { s.settings.extra[key] ?? "" }, set: { if s.settings.extra[key] != nil { s.settings.extra[key] = $0 } }))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Value of \(info.name)")
                if current.isEmpty {
                    Text("An empty value is sent as it is. Some switches use that to turn something off.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.ash)
                        .wraps()
                }
            }
        }
    }
}

/// The menu of a switch with fixed choices, the same in the list and in the panel.
private struct ChoicePicker: View {
    @ObservedObject var s: Session
    let info: SwitchInfo
    var changed: () -> Void = {}

    var body: some View {
        Picker(info.name, selection: Binding(
            get: { s.settings.extra[info.key] }, set: { s.settings.extra[info.key] = $0; changed() })) {
            Text(info.label(info.defaultValue(family: MacHardware.familyNumber)) + " (default)").tag(nil as String?)
            ForEach(info.choices ?? [], id: \.self) { Text(info.label($0)).tag(Optional($0)) }
            if let own = s.settings.extra[info.key], info.choices?.contains(own) != true { Text(info.label(own)).tag(Optional(own)) }
        }.labelsHidden()
    }
}

private struct SwitchRow: View {
    @ObservedObject var s: Session
    let info: SwitchInfo
    let f10: F10Win?
    let wide: Bool
    let selected: Bool
    let onSelect: () -> Void
    @State private var hovered = false

    private var modified: Bool { s.settings.chosen(info.key) != nil }

    var body: some View {
        HStack(spacing: 12) {
            EmissionRailTick(active: selected)
            Button(action: onSelect) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Text(info.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Palette.bone)
                            if modified {
                                Circle().fill(Palette.sodium).frame(width: 5, height: 5)
                            }
                        }
                        Text(info.key)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let reason = s.settings.blocked(info.key) {
                            Text(reason).font(.system(size: 11.5)).foregroundStyle(Palette.ember).wraps()
                        }
                        if let f10 {
                            Text("F10 in the game says \(f10.chosen), and that is used")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Palette.ember)
                                .wraps()
                        }
                    }
                    Spacer(minLength: 8)
                    if wide {
                        if info.status == .experiment { Tag("Experiment", color: Palette.ember) }
                        Text(chips)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.ash)
                            .frame(width: 128, alignment: .leading)
                            .help("The chips it was tested on")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SwitchControl(s: s, info: info).frame(width: 176, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(selected ? Palette.plateElevated : (hovered ? Palette.plate : .clear))
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
    }

    private var chips: String {
        let tested = Catalogue.app.chips.families.filter { info.tested?[String($0.family)] != nil }
            .map { $0.label.replacingOccurrences(of: " and later", with: "") }
        return tested.isEmpty ? "No result" : tested.joined(separator: ", ")
    }
}

/// What changes a switch: its menu, or a field where the value is typed.
private struct SwitchControl: View {
    @ObservedObject var s: Session
    let info: SwitchInfo

    private var standard: String { info.label(info.defaultValue(family: MacHardware.familyNumber)) }
    private var mine: String? { s.settings.chosen(info.key) }
    private var option: Option? { PadOptions.byKey[info.key] ?? allOptions.first { $0.id == info.key } }

    var body: some View {
        control.labelsHidden()
            // A value that was set before can always be taken back.
            .disabled(s.settings.blocked(info.key) != nil && mine == nil)
    }

    @ViewBuilder private var control: some View {
        if let option {
            OptionPicker(s: s, option: option)
        } else if let choices = info.choices {
            Picker(info.name, selection: Binding(get: { mine }, set: { s.settings.choose(info.key, $0) })) {
                Text("\(standard) (default)").tag(nil as String?)
                ForEach(choices, id: \.self) { Text(info.label($0)).tag(Optional($0)) }
                if let mine, !choices.contains(mine) { Text(info.label(mine)).tag(Optional(mine)) }
            }
        } else {
            // Emptied, the field goes back to the default.
            TextField(info.name, text: Binding(get: { mine ?? "" }, set: { s.settings.choose(info.key, $0.isEmpty ? nil : $0) }),
                      prompt: Text(standard))
                .textFieldStyle(.roundedBorder)
                .help(info.values)
        }
    }
}
