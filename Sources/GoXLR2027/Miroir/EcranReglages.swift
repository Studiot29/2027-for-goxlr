import GoXLRKit
import SwiftUI

struct SettingsScreen: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p
    /// Relu après chaque bascule de « lancer à l'ouverture de session ».
    @State private var launchAtLogin = SettingsScreen.loginItemEnabled

    var body: some View {
        ZStack(alignment: .topLeading) {
            deviceCard
            settingsCard
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    // MARK: Appareil

    private var deviceCard: some View {
        let hardware = session.mixer?.hardware
        let model = switch hardware?.deviceType {
        case .mini: "GoXLR Mini"
        case .full: "GoXLR"
        default: L("Appareil", "Device")
        }
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model).font(.system(size: 20, weight: .bold))
                Text(session.isLive ? L("Connectée en USB", "Connected over USB") : L("Dernier état connu", "Last known state")).mText(13).foregroundStyle(p.txt2)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("Firmware").mText(13, .semibold)
                Spacer()
                Text(hardware?.versions.firmware.description ?? "—").font(.system(size: 20, weight: .bold)).monospacedDigit()
            }
            .padding(.top, 14)
            .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
            Text(L("Lecture seule : \(AppName.full) ne met jamais le firmware à jour.", "Read-only: \(AppName.full) never updates the firmware."))
                .mText(12).foregroundStyle(p.txt2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            WideButton(title: L("Licences", "Licenses")) { state.sheet = .licences }
        }
        .panel(16, 440, 360, 288, padding: EdgeInsets(24), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Appareil", "Device"))
    }

    // MARK: Réglages

    private var settingsCard: some View {
        let settings = session.mixer?.settings
        let hold = session.level("hold", settings?.muteHoldDuration ?? 500)
        let vcMute = settings?.vcMuteAlsoMuteCm ?? false
        let lockReason = session.capabilities?.supportsFaderLock == true
            ? L("Cette version ne pilote pas encore le verrouillage des faders.", "This version doesn’t control fader locking yet.")
            : L("Sans effet sur la Mini : ses faders ne sont pas motorisés.", "No effect on the Mini: its faders aren’t motorized.")
        let submixReason = session.reason(for: .setSubMixEnabled(true))
        let submix = session.submixEnabled
        return VStack(alignment: .leading, spacing: 0) {
            settingRow(L("Durée de l’appui long", "Long-press duration"), L("Temps à tenir un bouton mute pour couper partout.", "How long to hold a mute button to mute everywhere.")) {
                HStack(spacing: 12) {
                    MSlider(label: L("Durée de l’appui long", "Long-press duration"), value: hold, range: 0...5000, step: 100, valueText: Fmt.ms(hold)) {
                        session.drag("hold", $0, .setMuteHoldDuration(UInt16($0)))
                    }
                    .frame(width: 240)
                    Text(Fmt.ms(hold)).mText(13, .semibold).frame(width: 72, alignment: .trailing)
                }
            }
            settingRow(L("Le mute du chat coupe aussi le micro du chat", "Muting chat also mutes the chat mic"), L("Quand vous n’entendez plus le chat, il ne vous entend plus.", "When you can’t hear chat, chat can’t hear you.")) {
                MSwitch(label: L("Le mute du chat coupe aussi le micro du chat", "Muting chat also mutes the chat mic"), on: vcMute) {
                    session.perform(.setVCMuteAlsoMuteCM(!vcMute))
                }
            }
            settingRow(L("Verrouiller les faders", "Lock the faders"), lockReason, dimmed: true) {
                MSwitch(label: L("Verrouiller les faders", "Lock the faders"), on: settings?.lockFaders ?? false, disabled: true, tip: lockReason) {}
            }
            VStack(spacing: 0) {
                settingRow(
                    L("Sous-mixages", "Submixes"), submixReason ?? L("Un second volume par source, pour doser le direct à part.", "A second volume per source, to balance the stream separately."),
                    dimmed: submixReason != nil, line: false
                ) {
                    MSwitch(label: L("Activer les sous-mixages", "Enable submixes"), on: submix, disabled: submixReason != nil, tip: submixReason ?? "") {
                        session.perform(.setSubMixEnabled(!submix))
                    }
                }
                if submix { submixOutputs.padding(.bottom, 16) }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(p.line).frame(height: 1) }
            settingRow(
                L("Lancer \(AppName.full) à l’ouverture de session", "Launch \(AppName.full) at login"),
                Self.loginItemReason ?? L("Vos réglages sont en place dès le démarrage du Mac.", "Your settings are in place as soon as the Mac starts."), dimmed: Self.loginItemReason != nil
            ) {
                MSwitch(
                    label: L("Lancer à l’ouverture de session", "Launch at login"), on: launchAtLogin, disabled: Self.loginItemReason != nil,
                    tip: Self.loginItemReason ?? ""
                ) {
                    toggleLoginItem()
                }
            }
            languageRow
            Spacer(minLength: 0)
            Text(L("Projet libre et non officiel, sans lien avec TC-Helicon ni Music Tribe. GoXLR est leur marque.", "Free, unofficial project, not affiliated with TC-Helicon or Music Tribe. GoXLR is their trademark."))
                .mText(12).foregroundStyle(p.txt2).padding(.vertical, 16)
        }
        .panel(392, 16, 872, 712, padding: EdgeInsets(v: 8, h: 32), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Réglages", "Settings"))
    }

    private func settingRow<Control: View>(
        _ title: String, _ detail: String, dimmed: Bool = false, line: Bool = true, @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mText(15, .semibold)
                Text(detail).mText(13).foregroundStyle(dimmed ? p.txt : p.txt2).fixedSize(horizontal: false, vertical: true)
            }
            .opacity(dimmed ? 0.62 : 1)
            Spacer(minLength: 0)
            control()
        }
        .frame(minHeight: 92)
        .overlay(alignment: .bottom) { if line { Rectangle().fill(p.line).frame(height: 1) } }
    }

    /// Langue de l'app : appliquée tout de suite, mémorisée.
    private var languageRow: some View {
        let current = LanguageCenter.shared.choice
        return settingRow(
            "Langue / Language", L("Automatique suit la langue du Mac.", "Automatic follows the Mac’s language.")
        ) {
            HStack(spacing: 4) {
                ForEach(LanguageChoice.allCases) { choice in
                    Chip(label: choice.title, on: current == choice) { LanguageSetting.choose(choice) }
                }
            }
        }
    }

    /// Mix A ou B envoyé à chaque sortie (visible quand les sous-mixages sont actifs).
    private var submixOutputs: some View {
        HStack(spacing: 8) {
            ForEach(OutputDevice.routed, id: \.self) { output in
                let mix = session.mixer?.levels.submix?.outputs[output] ?? .a
                let reason = session.reason(for: .setSubMixOutputMix(output, .b))
                VStack(spacing: 6) {
                    Text(output.label).mText(13, .semibold).lineLimit(1)
                    HStack(spacing: 4) {
                        Chip(label: "A", on: mix == .a, disabled: reason != nil, tip: reason ?? "", expand: true) {
                            session.perform(.setSubMixOutputMix(output, .a))
                        }
                        Chip(label: "B", on: mix == .b, disabled: reason != nil, tip: reason ?? "", expand: true) {
                            session.perform(.setSubMixOutputMix(output, .b))
                        }
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.card2) }
            }
        }
    }

    // MARK: Ouverture de session

    private static var loginItemReason: String? { LoginItem.unavailableReason }

    private static var loginItemEnabled: Bool { LoginItem.isEnabled }

    private func toggleLoginItem() {
        if let message = LoginItem.toggle() { session.report(message) }
        launchAtLogin = Self.loginItemEnabled
    }
}
