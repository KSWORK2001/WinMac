import GameController
import SwiftUI

// Discovery is read-only. Leave pairing, engines and actuator selection to the runtime.
struct PadStatus: Equatable {
    var count = 0
    var haptics = false
    var split = false
    var light = false

    @MainActor static func connected() -> PadStatus {
        let pads = GCController.controllers().filter { $0.extendedGamepad is GCDualSenseGamepad }
        guard let first = pads.first else { return PadStatus() }
        let sites = first.haptics?.supportedLocalities ?? []
        return PadStatus(count: pads.count, haptics: !sites.isEmpty,
                         split: sites.contains(.leftHandle) && sites.contains(.rightHandle),
                         light: first.light != nil)
    }

    var title: String {
        if count == 0 { return "No DualSense detected" }
        return count == 1 ? "DualSense connected" : "\(count) DualSense controllers connected"
    }

    var detail: String {
        guard count > 0 else { return "Configure offline or connect via USB or Bluetooth. Other controllers use Wine." }
        let grip = split ? "Split grips" : haptics ? "Haptics reported" : "No haptics reported"
        let bar = light ? "Light bar" : "No light reported"
        let usb = count > 1 ? "Connect just one for detailed haptics." : "Check pad audio in F10."
        return "\(grip) · Adaptive triggers · Touchpad · \(bar). \(usb)"
    }
}

// DualSense settings apply across layouts. Opening them must not change KEYMAP.
struct DualSenseControls: View {
    @Binding var settings: Settings
    let seed: Settings
    @State private var showing = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("DualSense").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone)
                Text("Input, vibration, adaptive triggers and controller audio.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.ash)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Configure…") { showing = true }
                .buttonStyle(HairlineButtonStyle())
                .accessibilityLabel("Configure DualSense")
                .sheet(isPresented: $showing) { DualSenseSettings(settings: $settings, seed: seed) }
        }
    }
}

private struct DualSenseSettings: View {
    @Binding var settings: Settings
    let seed: Settings
    @Environment(\.dismiss) private var dismiss
    @State private var status = PadStatus()
    @State private var expanded = false
    @State private var reset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("DualSense").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.bone)
                Spacer()
                Button("Reset DualSense") { reset = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Palette.sodium)
            }
            ScrollView {
                PadPanel(settings: $settings, status: status, expanded: $expanded)
                    .padding(.trailing, 12).padding(.vertical, 2)
            }
            HairlineDivider()
            HStack {
                Text("Changes apply on the next launch.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(Primary()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 720, height: 610)
        .darkSheet()
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in refresh() }
        .alert("Reset DualSense launch options?", isPresented: $reset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) { settings.resetPad(to: seed) }
        } message: {
            Text("Restore DualSense defaults and button prompts. Your control layout and saved F10 choices stay unchanged.")
        }
    }

    private func refresh() {
        let next = PadStatus.connected()
        if status != next { status = next }
    }
}

struct PadPanel: View {
    @Binding var settings: Settings
    let status: PadStatus
    @Binding var expanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Panel(spacing: 6) {
                HStack(spacing: 10) {
                    SpectralDash(state: status.count == 0 ? .inactive : .ready)
                    Text(status.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(status.count == 0 ? Palette.ash : Palette.bone)
                }
                Text(status.detail).font(.system(size: 12)).foregroundStyle(Palette.ash).wraps()
                if settings.padValue("WINMAC_HOST_PADS") == "0" {
                    Label("Return to Controls and turn on Game controllers.", systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.ember)
                } else if settings.padValue("WINMAC_DUALSENSE") == "1" && settings.padValue("WINMAC_DUALSENSE_FEEDBACK") == "0" {
                    Label("Turn on Native feedback under Advanced → Input and prompts.", systemImage: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sodium)
                }
                if let problem = settings.padProblem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.ember)
                }
            }
            group("Basic", settings.padBasics)
            DisclosureGroup(isExpanded: $expanded) {
                advanced.padding(.top, 12)
            } label: {
                HStack {
                    Text("Advanced").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.bone)
                    Spacer()
                    Text("Driving, USB audio, radio and more").font(.system(size: 12)).foregroundStyle(Palette.ash)
                }
            }
            .tint(Palette.sodium)
            Text("Saved F10 choices take priority. Choose Default in F10 to use the launcher setting.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Experimental · supported Series build")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.sodium)
            Text("Driving, game effects, map gestures, USB audio and prompt replacement need a supported build. Default follows the launch environment.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.ash)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(PadOptions.advanced, id: \.title) { section in
                group(section.title, section.options, live: section.live)
            }
            let colorReason = settings.padDisabledReason(PadOptions.rgb)
            let colorHelp = colorReason ?? "Enter six hexadecimal digits, such as 2864FF. Clear to inherit. Applies on the next launch."
            Panel(spacing: 8) {
                HStack {
                    Text("Custom light RGB").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.bone)
                    Spacer()
                    TextField("RRGGBB", text: Binding(
                        get: { settings.values[PadOptions.rgb] ?? "" },
                        set: { settings.values[PadOptions.rgb] = $0.isEmpty ? nil : $0 }
                    )).textFieldStyle(.roundedBorder).frame(width: 175)
                        .accessibilityLabel("Custom light color, six hexadecimal digits")
                        .accessibilityHint(colorHelp)
                        .disabled(colorReason != nil)
                }
                Text(colorHelp).font(.system(size: 12)).foregroundStyle(Palette.ash)
            }.help(colorReason ?? PadOptions.rgb)
        }
    }

    private func hint(_ option: Option) -> String {
        if option.id == "WINMAC_DUALSENSE_CONTROLLER_SPEAKER" { return settings.speakerHint }
        if option.id == "WINMAC_DUALSENSE_SCANNER" && settings.padValue("WINMAC_DUALSENSE_CONTROLLER_SPEAKER") == "0" {
            return "Turn on Controller speaker under Basic to hear the police scanner."
        }
        return option.hint
    }

    private func group(_ title: String, _ options: [Option], live: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title.uppercased()).tracking(1.1).accessibilityAddTraits(.isHeader)
                Spacer()
                if !live || options.contains(where: { settings.padDisabledReason($0.id) == nil }) {
                    Text(live ? "Live in F10" : "Next launch").foregroundStyle(live ? Palette.teal : Palette.muted)
                }
            }.font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
            Panel(spacing: 10) {
                ForEach(options) { option in
                    let reason = settings.padDisabledReason(option.id)
                    let help = reason ?? hint(option)
                    if option.id != options.first?.id { HairlineDivider(subtle: true) }
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(reason == nil ? Palette.bone : Palette.muted)
                            if !help.isEmpty {
                                Text(help)
                                    .font(.system(size: 12))
                                    .foregroundStyle(reason != nil ? Palette.ember : Palette.ash)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer()
                        Picker(option.name, selection: Binding<String?>(
                            get: { settings.values[option.id] }, set: { settings.selectPad(option.id, $0) }
                        )) {
                            Text(settings.padDefault(option)).tag(nil as String?)
                            ForEach(option.choices, id: \.0) { value, label in
                                Text(label).tag(Optional(value))
                            }
                        }.labelsHidden().frame(width: 175).accessibilityLabel(option.name)
                            .accessibilityHint(help).disabled(reason != nil)
                    }.help(reason ?? option.id)
                }
            }
        }
    }
}
