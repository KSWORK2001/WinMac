import SwiftUI

// The Configs page: launch settings shared by the community, sorted for this Mac, and the player's own saved
// configs. The model and the server client are in CommunityModel.swift.

@MainActor
final class CommunityStore: ObservableObject {
    @Published var configs: [CommunityConfig] = []
    @Published var saved: [SavedConfig] = []
    @Published var loading = false
    @Published var online = true
    @Published var message: String?
    let client = CommunityClient()
    private let local = SavedConfigs()

    init() { saved = local.items }

    /// The whole list, sorted and filtered on this Mac. Without the server: the last list, else the built-in sets.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            configs = try await client.list()
            online = true
            ConfigCache.save(configs)
        } catch {
            if configs.isEmpty { configs = ConfigCache.load() }
            if configs.isEmpty { configs = builtinConfigs }
            online = false
        }
    }

    func prefer(_ config: CommunityConfig) async {
        guard let i = configs.firstIndex(where: { $0.id == config.id }) else { return }
        let on = !config.preferred
        configs[i].preferred = on
        configs[i].prefers += on ? 1 : -1
        do {
            let result = try await client.prefer(config.id, on)
            if let j = configs.firstIndex(where: { $0.id == config.id }) {
                configs[j].prefers = result.prefers
                configs[j].preferred = result.preferred
            }
        } catch {
            if let j = configs.firstIndex(where: { $0.id == config.id }) { configs[j] = config }
            message = error.localizedDescription
        }
    }

    func report(_ config: CommunityConfig, reason: String) async {
        do {
            try await client.report(config.id, reason: reason)
            message = "Thanks. “\(config.name)” was reported."
        } catch { message = error.localizedDescription }
    }

    func unshare(_ config: CommunityConfig) async {
        do {
            try await client.delete(config.id)
            configs.removeAll { $0.id == config.id }
            for var item in saved where item.sharedID == config.id {
                item.sharedID = nil
                update(item)
            }
        } catch { message = error.localizedDescription }
    }

    func save(_ config: SavedConfig) {
        local.add(config)
        saved = local.items
    }

    func update(_ config: SavedConfig) {
        local.update(config)
        saved = local.items
    }

    func remove(_ config: SavedConfig) {
        local.remove(config.id)
        saved = local.items
    }
}

struct ConfigsPage: View {
    @ObservedObject var s: Session
    var sidebarToggle: AnyView = AnyView(EmptyView())
    @StateObject private var store = CommunityStore()
    @AppStorage("communityTab") private var tab = "community"
    @AppStorage("communitySortOrder") private var sort = CommunitySort.match
    @AppStorage("configInspector") private var inspector = true
    @State private var filter = ConfigFilter()
    @State private var search = ""
    @State private var selection: String?
    @State private var mineSelection: UUID?
    @State private var sharing: SavedConfig?
    @State private var reporting: CommunityConfig?
    @State private var reportReason = ""
    @State private var renaming: SavedConfig?
    @State private var newName = ""
    @State private var saving = false
    @State private var importing = false
    @State private var importText = ""
    /// The settings from before the last config was used, for Undo.
    @State private var undo: (settings: Settings, name: String)?

    private var list: [CommunityConfig] {
        let shown = store.configs.filter { c in
            filter.holds(c) && (search.isEmpty || search.split(separator: " ").allSatisfy {
                "\(c.title) \(c.name) \(c.author) \(c.note) \(c.chipTag) \(c.ramTag) \(c.hardware.model ?? "")".localizedCaseInsensitiveContains($0)
            })
        }
        return sort.sorted(shown, chip: MacHardware.chipName, family: MacHardware.familyNumber, ram: MacHardware.ramGB)
    }

    var body: some View {
        let shown = list
        VStack(spacing: 0) {
            PageHeader("Configs", subtitle: Page.configs.subtitle) {
                sidebarToggle
                DarkSearchField(prompt: "Chip, setting or name", text: $search)
                Button("Share my settings…") { sharing = SavedConfig(name: "", from: s.settings) }
                    .buttonStyle(HairlineButtonStyle())
                    .disabled(!store.online || ConfigMapping.switches(from: s.settings).isEmpty)
                    .help("Share the settings you play with now")
                Button { Task { await store.load() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(IconToolbarButtonStyle())
                    .disabled(store.loading)
                    .help("Load again")
                    .accessibilityLabel("Load again")
                Button { inspector.toggle() } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(IconToolbarButtonStyle(active: inspector))
                    .help(inspector ? "Hide the details" : "Show the details")
                    .accessibilityLabel("Details")
            }
            SidePanel(title: "Details", shown: $inspector, width: 320) {
                GeometryReader { space in
                    VStack(spacing: 0) {
                        // The filters side by side need more room than the page has beside its details in a middling window.
                        bar(wide: space.size.width > 1020, count: shown.count)
                        HairlineDivider()
                        notices
                        if tab == "community" { community(shown, wide: space.size.width > 560) } else { mine }
                    }
                }
            } side: {
                if tab == "community" {
                    detail(shown.first { $0.id == selection } ?? shown.first)
                } else {
                    mineDetail(store.saved.first { $0.id == mineSelection } ?? store.saved.first)
                }
            }
        }
        .task { await store.load() }
        .alert("Report this config", isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } })) {
            TextField("What is wrong?", text: $reportReason)
            Button("Report", role: .destructive) {
                if let c = reporting { Task { await store.report(c, reason: reportReason) } }
                reportReason = ""
            }
            Button("Cancel", role: .cancel) { reportReason = "" }
        } message: {
            Text("For spam, broken settings, or something that should not be public. Configs reported by several players are hidden.")
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") {
                if var c = renaming, !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                    c.name = newName.trimmingCharacters(in: .whitespaces)
                    c.backup = false
                    store.update(c)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Save your settings", isPresented: $saving) {
            TextField("Name", text: $newName)
            Button("Save") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                store.save(SavedConfig(name: name.isEmpty ? ConfigTitle.of(ConfigMapping.switches(from: s.settings)) : name, from: s.settings))
                mineSelection = store.saved.first?.id
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The settings you play with now, under a name of yours.") }
        .sheet(isPresented: $importing) { importSheet }
        .sheet(item: $sharing) { config in
            ShareConfigSheet(config: config, client: store.client) { id, dropped in
                if store.saved.contains(where: { $0.id == config.id }) {
                    var c = config
                    c.sharedID = id
                    store.update(c)
                }
                store.message = "Shared. Thank you." + (dropped.isEmpty ? "" : " Left out: " + dropped.joined(separator: ", ") + ".")
                tab = "community"
                selection = id
                Task { await store.load() }
            }
        }
    }

    // MARK: Filters

    private func bar(wide: Bool, count: Int) -> some View {
        HStack(spacing: 12) {
            SpectralTabBar(items: [("community", "Community"), ("mine", "My configs")], selection: $tab, expand: false)
            if tab == "community" {
                if wide {
                    sortPicker.fixedSize()
                    filters
                } else {
                    sortPicker.labelsHidden().frame(maxWidth: 205)
                    Menu(filter == ConfigFilter() ? "Filter" : "Filter (on)") { filters }.fixedSize()
                }
                Spacer(minLength: 4)
                if store.loading { ProgressView().controlSize(.small) }
                Text(count == store.configs.count ? "\(count) configs" : "\(count) of \(store.configs.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .monospacedDigit()
                    .fixedSize()
            } else {
                Spacer()
                Button("Paste a line…") { importing = true }.buttonStyle(HairlineButtonStyle())
                Button("Save my settings…") { newName = ""; saving = true }.buttonStyle(HairlineButtonStyle(emphasized: true))
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 6)
        .background(Palette.void)
    }

    private var sortPicker: some View {
        Picker("Sort by", selection: $sort) { ForEach(CommunitySort.allCases) { Text($0.label).tag($0) } }
    }

    @ViewBuilder private var filters: some View {
        Picker("Chip", selection: $filter.family) {
            Text("Any chip").tag(nil as Int?)
            ForEach(Catalogue.app.chips.families) { family in
                Text(family.label + (family.family == MacHardware.familyNumber ? " (this Mac)" : "")).tag(Optional(family.family))
            }
        }.labelsHidden().fixedSize()
        Picker("Memory", selection: $filter.memory) {
            ForEach(ConfigFilter.Memory.allCases) { Text($0.rawValue).tag($0) }
        }.labelsHidden().fixedSize()
        Toggle("With a frame rate", isOn: $filter.onlyWithFPS)
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ash)
            .fixedSize()
    }

    @ViewBuilder private var notices: some View {
        let beaten = s.f10Wins().filter { !ConfigMapping.personal.contains($0.id) }
        if !beaten.isEmpty || !s.f10Cleared.isEmpty {
            F10Note(s: s, wins: beaten).padding(.horizontal, 24).padding(.vertical, 10)
        }
        if let message = store.message {
            VStack(spacing: 0) {
                SpectralTopRule(state: .ready)
                HStack(spacing: 10) {
                    Text(message).font(.system(size: 12.5)).foregroundStyle(Palette.bone).wraps()
                    Spacer()
                    if let undo, message.contains(undo.name) {
                        Button("Undo") {
                            s.settings = undo.settings
                            self.undo = nil
                            store.message = "Your earlier settings are back."
                        }.buttonStyle(HairlineButtonStyle())
                    }
                    Button("OK") { store.message = nil; undo = nil }.buttonStyle(HairlineButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 9)
                .background(Palette.plateElevated)
                HairlineDivider()
            }
        }
        if !store.online && tab == "community" {
            HStack(spacing: 10) {
                SpectralDash(state: .caution)
                Text("The community server does not answer. This is the last list this Mac has. Preferring and sharing need a connection.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ember)
                    .wraps()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.plate)
            HairlineDivider()
        }
    }

    // MARK: Community

    @ViewBuilder private func community(_ shown: [CommunityConfig], wide: Bool) -> some View {
        if shown.isEmpty && store.loading {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Palette.plateElevated)
                                    .frame(width: i.isMultiple(of: 2) ? 210 : 170, height: 12)
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Palette.plate)
                                    .frame(width: 120, height: 10)
                            }
                            Spacer()
                            RoundedRectangle(cornerRadius: 3).fill(Palette.plate).frame(width: 72, height: 11)
                            if wide {
                                RoundedRectangle(cornerRadius: 3).fill(Palette.plate).frame(width: 58, height: 11)
                            }
                            RoundedRectangle(cornerRadius: 3).fill(Palette.plate).frame(width: 34, height: 11)
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        HairlineDivider(subtle: true).padding(.leading, 24)
                    }
                }
            }
            .background(Palette.void)
            .accessibilityLabel("Loading configs")
        } else if shown.isEmpty && !store.loading {
            VStack(spacing: 10) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Palette.muted)
                Text("No config fits").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.bone)
                Text("Choose any chip and any memory to see more, or share your own.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                Button("Show all") { filter = ConfigFilter(); search = "" }
                    .buttonStyle(HairlineButtonStyle(emphasized: true))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.void)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { c in
                        let selected = selection == c.id || (selection == nil && c.id == shown.first?.id)
                        CommunityRow(c: c, wide: wide, selected: selected) {
                            selection = c.id
                        }
                        HairlineDivider(subtle: true).padding(.leading, 24)
                    }
                }
                .padding(.bottom, 20)
            }
            .background(Palette.void)
        }
    }

    private func fit(_ c: CommunityConfig) -> String {
        let chip = c.hardware.chip, family = c.hardware.family
        let sameRAM = c.hardware.ramGB == MacHardware.ramGB
        if chip == nil { return sameRAM || c.hardware.ramGB == nil ? "Made for any chip" : "Made for \(c.ramTag)" }
        if chip == MacHardware.chipName { return sameRAM ? "Same chip and memory as yours" : "Same chip as yours" }
        return family == MacHardware.familyNumber ? "Same chip family as yours" : "Another chip family"
    }

    private func detail(_ c: CommunityConfig?) -> some View {
        ScrollView {
            if let c {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.bone).wraps()
                        if c.name != c.title { Text(c.name).font(.system(size: 12.5)).foregroundStyle(Palette.ash).wraps() }
                    }
                    HStack(spacing: 6) {
                        if c.verified { Tag("Maintainer tested", color: Palette.teal) }
                        Tag(fit(c), color: Palette.ash)
                    }
                    Button("Use these settings") { use(c.title, c.switches) }
                        .disabled(s.running)
                        .buttonStyle(Primary())
                        .help(s.running ? "Stop the game first." : "Your settings are kept, so you can go back")
                    HStack(spacing: 8) {
                        Button { Task { await store.prefer(c) } } label: {
                            Label(c.preferred ? "Preferred" : "Prefer", systemImage: c.preferred ? "hand.thumbsup.fill" : "hand.thumbsup")
                        }
                        .buttonStyle(HairlineButtonStyle(emphasized: c.preferred))
                        .disabled(!store.online || c.mine)
                        .help(c.mine ? "Your own config" : "Tell others that it works well for you. Once per Mac.")
                        Button("Save") {
                            store.save(SavedConfig(name: c.name, switches: c.switches))
                            store.message = "Saved under My configs."
                        }.buttonStyle(HairlineButtonStyle())
                        Spacer()
                        Menu {
                            Button("Copy the switch line") { copy(c.line) }
                            Button("Copy link") { copy(store.client.link(c.id).absoluteString) }
                            if store.online && !c.mine { Button("Report…") { reporting = c } }
                            if c.mine { Button("Remove from the community", role: .destructive) { Task { await store.unshare(c) } } }
                        } label: { Image(systemName: "ellipsis.circle").foregroundStyle(Palette.ash) }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .accessibilityLabel("More")
                    }
                    if !c.note.isEmpty {
                        Text(c.note).font(.system(size: 12.5)).foregroundStyle(Palette.bone.opacity(0.9)).lineSpacing(3).wraps().textSelection(.enabled)
                    }
                    HairlineDivider()
                    Text("TESTED ON")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Palette.muted)
                    VStack(alignment: .leading, spacing: 7) {
                        Fact("Chip", (c.hardware.chip ?? "Any") + (c.hardware.gpuCores.map { ", \($0)-core GPU" } ?? ""))
                        Fact("Memory", c.hardware.ramGB.map { "\($0) GB" } ?? "Any")
                        if let model = c.hardware.model { Fact("Mac", model + (c.hardware.fanless == true ? ", no fan" : "")) }
                        Fact("macOS", c.hardware.macos ?? "Not given")
                        if let version = c.appVersion { Fact("WinMac", version) }
                        Fact("Frame rate", c.fps.map { String(format: "%g fps, ", $0) + (c.fpsSource == "measured" ? "measured by WinMac" : "typed by the player") } ?? "Not given")
                        Fact("Added", (c.created?.formatted(date: .abbreviated, time: .omitted) ?? "") + (c.author.isEmpty ? "" : ", by \(c.author)"))
                    }
                    HairlineDivider()
                    Changes(list: ConfigFacts.changes(applying: c.switches, to: s.settings, in: .app),
                            beaten: beaten(ConfigMapping.apply(c.switches, to: s.settings)))
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(store.loading
                     ? "Loading community configs for this Mac…"
                     : "Select a community config to inspect its hardware profile and which settings it changes.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                    .wraps()
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func beaten(_ settings: Settings) -> [F10Win] {
        s.f10Wins(over: settings).filter { !ConfigMapping.personal.contains($0.id) }
    }

    private func use(_ name: String, _ switches: [String: String]) {
        let before = s.settings
        store.save(SavedConfig(name: "Before \(name)", from: before, backup: true))
        s.settings = ConfigMapping.apply(switches, to: before)
        undo = (before, name)
        store.message = "You now play with “\(name)”. Your earlier settings are in My configs."
    }

    // MARK: My configs

    @ViewBuilder private var mine: some View {
        if store.saved.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Palette.muted)
                Text("Nothing saved yet").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.bone)
                Text("Save the settings you play with, and switch between them here.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                Button("Save my settings…") { newName = ""; saving = true }
                    .buttonStyle(HairlineButtonStyle(emphasized: true))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.void)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(store.saved) { c in
                        let selected = mineSelection == c.id || (mineSelection == nil && c.id == store.saved.first?.id)
                        SavedConfigRow(c: c, selected: selected) {
                            mineSelection = c.id
                        }
                        HairlineDivider(subtle: true).padding(.leading, 24)
                    }
                }
                .padding(.bottom, 20)
            }
            .background(Palette.void)
        }
    }

    private func mineDetail(_ c: SavedConfig?) -> some View {
        ScrollView {
            if let c {
                let line = SwitchLine.format(c.switches)
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.bone).wraps()
                        Text(ConfigTitle.of(c.switches)).font(.system(size: 12.5)).foregroundStyle(Palette.ash).wraps()
                    }
                    Button("Use these settings") {
                        let before = s.settings
                        store.save(SavedConfig(name: "Before \(c.name)", from: before, backup: true))
                        s.settings = c.apply(to: before)
                        undo = (before, c.name)
                        store.message = "You now play with “\(c.name)”. Your earlier settings are in My configs."
                    }.buttonStyle(Primary()).disabled(s.running)
                    HStack(spacing: 8) {
                        Button("Share…") { sharing = c }
                            .buttonStyle(HairlineButtonStyle())
                            .disabled(line.isEmpty || c.sharedID != nil || !store.online)
                            .help(c.sharedID != nil ? "Already shared" : "Share it with the community")
                        Button("Rename…") { newName = c.name; renaming = c }
                            .buttonStyle(HairlineButtonStyle())
                        Spacer()
                        Menu {
                            Button("Copy the switch line") { copy(line) }.disabled(line.isEmpty)
                            if let id = c.sharedID { Button("Copy community link") { copy(store.client.link(id).absoluteString) } }
                            Button("Delete", role: .destructive) { store.remove(c) }
                        } label: { Image(systemName: "ellipsis.circle").foregroundStyle(Palette.ash) }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .accessibilityLabel("More")
                    }
                    HairlineDivider()
                    Changes(list: ConfigFacts.difference(from: s.settings, to: c.apply(to: s.settings), in: .app),
                            beaten: beaten(c.apply(to: s.settings)))
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Save your current settings or paste a switch line to compare and switch presets here.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Palette.ash)
                    .wraps()
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var importSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Paste a line of switches").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.bone)
            Text("As players post them, for example RAYS='1' WINMAC_OUTPUT='1920x1080'. It is saved under My configs. Your settings do not change yet.")
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.ash)
                .wraps()
            TextEditor(text: $importText)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 110)
                .darkWell()
                .accessibilityLabel("Switches")
            HStack {
                let found = SwitchLine.parse(importText)
                Text(importText.isEmpty ? "" : found.count == 1 ? "1 switch found" : "\(found.count) switches found")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ash)
                Spacer()
                Button("Cancel") { importing = false }.buttonStyle(HairlineButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Save") {
                    store.save(SavedConfig(name: ConfigTitle.of(found), switches: found))
                    mineSelection = store.saved.first?.id
                    importText = ""
                    importing = false
                }.buttonStyle(Primary()).keyboardShortcut(.defaultAction).disabled(found.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520)
        .darkSheet()
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        store.message = "Copied."
    }
}

private struct CommunityRow: View {
    let c: CommunityConfig
    let wide: Bool
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                EmissionRailTick(active: selected)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(c.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone).lineLimit(1)
                        if c.verified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Palette.teal)
                                .help("Tested by the maintainer")
                                .accessibilityLabel("Tested by the maintainer")
                        }
                        if c.isNew() { Tag("New", color: Palette.sodium) }
                        if c.mine { Tag("Yours", color: Palette.indigo) }
                    }
                    Text(c.name == c.title ? (c.author.isEmpty ? "No name given" : c.author) : c.name)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.ash)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.hardware.chip ?? "Any chip").font(.system(size: 12.5)).foregroundStyle(Palette.bone)
                    Text(c.ramTag).font(.system(size: 11.5)).foregroundStyle(Palette.muted)
                }.frame(width: 92, alignment: .leading)
                if wide {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.fps.map { String(format: "%g fps", $0) } ?? "No fps")
                            .font(.system(size: 12.5, weight: c.fps == nil ? .regular : .medium))
                            .monospacedDigit()
                            .foregroundStyle(c.fps == nil ? Palette.muted : Palette.bone)
                        if c.fps != nil {
                            Text(c.fpsSource == "measured" ? "Measured" : "Typed")
                                .font(.system(size: 11))
                                .foregroundStyle(c.fpsSource == "measured" ? Palette.teal : Palette.muted)
                        }
                    }.frame(width: 78, alignment: .leading)
                    Text(c.created?.formatted(.dateTime.day().month(.abbreviated)) ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 58, alignment: .leading)
                }
                Label("\(c.prefers)", systemImage: c.preferred ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(.system(size: 12))
                    .foregroundStyle(c.preferred ? Palette.sodium : Palette.ash)
                    .monospacedDigit()
                    .frame(width: 48, alignment: .leading)
                    .accessibilityLabel("\(c.prefers) players prefer it")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .background(selected ? Palette.plateElevated : (hovered ? Palette.plate : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
    }
}

private struct SavedConfigRow: View {
    let c: SavedConfig
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                EmissionRailTick(active: selected)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(c.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone).lineLimit(1)
                        if c.backup { Tag("Backup", color: Palette.ember) }
                        if c.sharedID != nil { Tag("Shared", color: Palette.teal) }
                    }
                    Text(ConfigTitle.of(c.switches)).font(.system(size: 12)).foregroundStyle(Palette.ash).lineLimit(1)
                }
                Spacer()
                Text(c.created.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .background(selected ? Palette.plateElevated : (hovered ? Palette.plate : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
    }
}

/// The settings that would change, before the player decides.
private struct Changes: View {
    let list: [SettingChange]
    /// Choices saved in the game that would beat the config.
    let beaten: [F10Win]
    var body: some View {
        if !beaten.isEmpty {
            Text("Your F10 choices stay for " + beaten.map(\.name).joined(separator: ", ") + ". You can clear them once you use these settings.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.ember)
                .wraps()
        }
        Text(list.isEmpty ? "Nothing would change" : list.count == 1 ? "1 setting would change" : "\(list.count) settings would change")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.bone)
        if list.isEmpty {
            Text("You already play with these settings.").font(.system(size: 12.5)).foregroundStyle(Palette.ash)
        }
        VStack(alignment: .leading, spacing: 9) {
            ForEach(list) { change in
                VStack(alignment: .leading, spacing: 2) {
                    Text(change.name).foregroundStyle(Palette.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(change.from).strikethrough().foregroundStyle(Palette.muted)
                        Image(systemName: "arrow.right").font(.caption).foregroundStyle(Palette.muted).accessibilityLabel("becomes")
                        Text(change.to).fontWeight(.medium).foregroundStyle(Palette.bone)
                    }
                }.font(.system(size: 12)).help(change.id).accessibilityElement(children: .combine)
            }
        }
    }
}

/// Uploads one saved config. Everything here is public, so the server checks the text too.
struct ShareConfigSheet: View {
    let config: SavedConfig
    let client: CommunityClient
    /// A benchmark result, shared with the settings it was measured at. It takes the place of a typed frame rate.
    var measured: CommunityClient.Measured?
    let onShared: (String, [String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("communityAuthor") private var author = ""
    @State private var name = ""
    @State private var note = ""
    @State private var fps = ""
    @State private var sending = false
    @State private var error: String?

    private var title: String { ConfigTitle.of(config.switches) }
    private var version: String? { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String }

    var body: some View {
        let hw = MacHardware.hardware
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Share your settings").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.bone)
                Text("Everything below becomes public. Nothing else is sent.").font(.system(size: 12.5)).foregroundStyle(Palette.ash)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("TITLE, MADE FROM YOUR SETTINGS")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(Palette.muted)
                        Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.bone).wraps()
                    }
                    field("Name (optional)", "For example: Quiet evening drive", $name)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What is it good for? (optional)").font(.system(size: 12)).foregroundStyle(Palette.ash)
                        TextField("What you noticed while you played", text: $note, axis: .vertical).lineLimit(2...4).textFieldStyle(.roundedBorder).labelsHidden()
                    }
                    field("Your name (optional)", "", $author)
                    if let measured {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack { Text("Result").font(.system(size: 12)).foregroundStyle(Palette.ash); Tag("Measured by WinMac", color: Palette.teal) }
                            Text(String(format: "%.1f fps", measured.fps)).font(.system(size: 20, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.bone)
                            Text("In “\(measured.scene)”, version \(measured.sceneVersion)"
                                 + (measured.low.map { String(format: ". Slowest 5 seconds: %.1f fps", $0) } ?? "")).font(.system(size: 12)).foregroundStyle(Palette.ash).wraps()
                        }
                    } else {
                        field("Average frame rate (optional)", "As the counter showed it", $fps)
                    }
                }.frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    Panel(spacing: 8) {
                        Text("THIS MAC").font(.system(size: 11, weight: .semibold)).tracking(0.8).foregroundStyle(Palette.muted)
                        Fact("Chip", (hw.chip ?? "Unknown") + (hw.gpuCores.map { ", \($0)-core GPU" } ?? ""))
                        Fact("Memory", "\(MacHardware.ramGB) GB")
                        if let model = hw.model { Fact("Mac", model + (hw.fanless == true ? ", no fan" : "")) }
                        Fact("macOS", MacHardware.macOS)
                        if let version { Fact("WinMac", version) }
                    }
                    Panel(spacing: 6) {
                        Text("NEVER SHARED").font(.system(size: 11, weight: .semibold)).tracking(0.8).foregroundStyle(Palette.muted)
                        Text("Your game, folders, saves, controls, logs and serial number.").font(.system(size: 12)).foregroundStyle(Palette.ash).wraps()
                    }
                }.frame(width: 260)
            }
            DisclosureGroup("The \(config.switches.count) switches") {
                Text(SwitchLine.format(config.switches))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(Palette.sodium)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .darkWell()
                    .padding(.top, 6)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ash)
            if let error { Text(error).font(.system(size: 12.5)).foregroundStyle(Palette.ember).wraps() }
            HStack {
                Text("Leave out links, file hashes and build numbers: the server refuses them.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(HairlineButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Share") { Task { await send() } }.buttonStyle(Primary()).keyboardShortcut(.defaultAction).disabled(sending)
            }
        }
        .padding(24)
        .frame(width: 700)
        .darkSheet()
        .onAppear { if name.isEmpty && !config.backup && config.name != title { name = config.name } }
    }

    private func field(_ label: String, _ prompt: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12)).foregroundStyle(Palette.ash)
            TextField(prompt, text: text).textFieldStyle(.roundedBorder).labelsHidden().accessibilityLabel(label)
        }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        let typed = Double(fps.replacingOccurrences(of: ",", with: "."))
        if !fps.trimmingCharacters(in: .whitespaces).isEmpty && typed == nil {
            error = "Enter the frame rate as a number, or leave it empty."
            return
        }
        let own = name.trimmingCharacters(in: .whitespaces)
        do {
            let result = try await client.upload(.init(
                name: own.isEmpty ? title : own, author: author.trimmingCharacters(in: .whitespaces),
                note: note, fps: measured?.fps ?? typed, appVersion: version, hardware: MacHardware.hardware, switches: config.switches,
                result: measured))
            onShared(result.id, result.dropped ?? [])
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
