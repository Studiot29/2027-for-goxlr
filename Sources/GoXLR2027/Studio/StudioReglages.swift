import GoXLRKit
import SwiftUI

/// Écran Réglages : boutons, faders, application, appareil.
struct StudioSettings: View {
    let session: AppSession
    let state: StudioState
    let router: InterfaceRouter

    @Environment(\.studio) private var p
    @State private var launchAtLogin = LoginItem.isEnabled
    /// Essai de l'appui long : 0 au repos, 1 pendant le maintien, 2 une fois déclenché.
    @State private var trial = 0

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                buttonsGroup
                fadersGroup
                Spacer(minLength: 0)
            }
            VStack(spacing: 8) {
                applicationGroup
                deviceGroup
                Spacer(minLength: 0)
            }
        }
        .frame(width: 1032, height: 728, alignment: .topLeading)
    }

    // MARK: Briques

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            STitle(title, size: 15).padding(.bottom, 10)
            rows()
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 4, trailing: 18))
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func row<Control: View>(_ title: String, _ detail: String = "", dimmed: Bool = false, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).sFont(13, .semibold)
                if !detail.isEmpty {
                    Text(detail).sFont(12).foregroundStyle(p.ink2).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                }
            }
            .opacity(dimmed ? 0.6 : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            control().fixedSize(horizontal: true, vertical: false)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
    }

    private func value(_ text: String) -> some View {
        Text(text).sFont(13).foregroundStyle(p.ink2)
    }

    // MARK: Boutons

    private var buttonsGroup: some View {
        let settings = session.mixer?.settings
        let hold = session.level("hold", settings?.muteHoldDuration ?? 500)
        let vcMute = settings?.vcMuteAlsoMuteCm ?? false
        let trialText = [L("Maintenez le bouton pendant \(SFmt.ms(hold))", "Hold the button for \(SFmt.ms(hold))"), L("Continuez…", "Keep holding…"), L("L’appui long s’est déclenché", "The long press was triggered")][trial]
        return group(L("Boutons", "Buttons")) {
            row(L("Durée de l’appui long", "Long-press duration"), L("Temps de maintien avant le déclenchement", "Hold time before it triggers")) {
                HStack(spacing: 10) {
                    SSlider(
                        label: L("Durée de l’appui long", "Long-press duration"), value: hold, range: min(200, hold)...max(2000, hold), step: 50, height: 44,
                        valueText: SFmt.ms(hold)
                    ) { session.drag("hold", $0, .setMuteHoldDuration(UInt16($0))) }
                    Text(SFmt.ms(hold)).sFont(12, .semibold).frame(width: 58, alignment: .trailing)
                }
                .frame(width: 208)
            }
            row(L("Essayer l’appui long", "Try the long press"), trialText) {
                HoldButton(
                    label: L("Essayer l’appui long", "Try the long press"), hint: L("Rien n’est envoyé à l’appareil.", "Nothing is sent to the device."), holdMilliseconds: Int(hold), barColour: p.accent,
                    onTap: {}, onLong: { trial = 2 }, onHolding: { if $0 { trial = 1 } else if trial == 1 { trial = 0 } }
                ) {
                    Text([L("Maintenez ici", "Hold here"), L("Ne relâchez pas", "Don’t let go"), L("Déclenché", "Triggered")][trial])
                        .sFont(12, .semibold)
                        .foregroundStyle(trial == 2 ? p.onAccent : p.ink)
                        .frame(width: 208, height: 44)
                        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(trial == 2 ? p.accent : p.raised) }
                        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
                }
            }
            row(L("Le mute du chat coupe aussi le micro du chat", "Muting chat also mutes the chat mic"), L("Vos correspondants ne vous entendent plus quand vous coupez le chat", "The people in chat can’t hear you when you mute chat")) {
                SSwitch(label: L("Le mute du chat coupe aussi le micro du chat", "Muting chat also mutes the chat mic"), on: vcMute) { session.perform(.setVCMuteAlsoMuteCM(!vcMute)) }
            }
        }
    }

    // MARK: Faders

    private var fadersGroup: some View {
        let lockReason = session.capabilities?.supportsFaderLock == true
            ? L("Cette version ne pilote pas encore le verrouillage des faders.", "This version doesn’t control fader locking yet.")
            : L("Sans effet sur la Mini : ses faders ne sont pas motorisés.", "No effect on the Mini: its faders aren’t motorized.")
        let submixReason = session.reason(for: .setSubMixEnabled(true))
        let submix = session.submixEnabled
        return group("Faders") {
            row(L("Verrouiller les faders", "Lock the faders"), lockReason, dimmed: true) {
                SSwitch(label: L("Verrouiller les faders", "Lock the faders"), on: session.mixer?.settings.lockFaders ?? false, disabledReason: lockReason) {}
            }
            row(L("Sous-mixages", "Submixes"), submixReason ?? L("Un second volume par voie, dosé à part", "A second volume per channel, balanced separately"), dimmed: submixReason != nil) {
                SSwitch(label: L("Sous-mixages", "Submixes"), on: submix, disabledReason: submixReason) { session.perform(.setSubMixEnabled(!submix)) }
            }
            if submix { submixOutputs.padding(.bottom, 10) }
        }
    }

    /// Mix A ou B envoyé à chaque sortie (visible quand les sous-mixages sont actifs).
    private var submixOutputs: some View {
        HStack(spacing: 6) {
            ForEach(OutputDevice.routed, id: \.self) { output in
                let mix = session.mixer?.levels.submix?.outputs[output] ?? .a
                let reason = session.reason(for: .setSubMixOutputMix(output, .b))
                VStack(spacing: 4) {
                    Text(output.label).sFont(11).foregroundStyle(p.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    SSegments {
                        SSeg(label: "A", on: mix == .a, height: 28, disabledReason: reason) { session.perform(.setSubMixOutputMix(output, .a)) }
                        SSeg(label: "B", on: mix == .b, height: 28, disabledReason: reason) { session.perform(.setSubMixOutputMix(output, .b)) }
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L("Mix envoyé à \(output.label)", "Mix sent to \(output.label)"))
            }
        }
    }

    // MARK: Application

    private var applicationGroup: some View {
        let loginReason = LoginItem.unavailableReason
        let language = LanguageCenter.shared.choice
        return group("Application") {
            row("Interface", L("Classique ouvre l’interface du moteur dans le navigateur", "Classic opens the engine’s interface in the browser")) {
                HStack(spacing: 6) {
                    SSegments {
                        ForEach(InterfaceChoice.allCases) { choice in
                            SSeg(label: choice.title, on: router.current == choice, height: 32) { router.current = choice }
                        }
                    }
                    .frame(width: 150)
                    SoftButton(title: L("Classique", "Classic")) { router.openClassic() }
                }
            }
            row("Langue / Language", L("Automatique suit la langue du Mac", "Automatic follows the Mac’s language")) {
                SSegments {
                    ForEach(LanguageChoice.allCases) { choice in
                        SSeg(label: choice.title, on: language == choice, height: 32) { LanguageSetting.choose(choice) }
                    }
                }
                .frame(width: 252)
            }
            row(
                L("Lancer à l’ouverture de session", "Launch at login"), loginReason ?? L("\(AppName.full) démarre avec le Mac", "\(AppName.full) starts with the Mac"), dimmed: loginReason != nil
            ) {
                SSwitch(label: L("Lancer à l’ouverture de session", "Launch at login"), on: launchAtLogin, disabledReason: loginReason) {
                    if let message = LoginItem.toggle() { session.report(message) }
                    launchAtLogin = LoginItem.isEnabled
                }
            }
            row(L("Licences", "Licenses"), L("Logiciels libres utilisés par \(AppName.full)", "Open-source software used by \(AppName.full)")) {
                SoftButton(title: L("Afficher", "Show"), padding: 14) { state.sheet = true }
            }
        }
    }

    // MARK: Appareil

    private var deviceGroup: some View {
        let hardware = session.mixer?.hardware
        let model = switch hardware?.deviceType {
        case .mini: "GoXLR Mini"
        case .full: "GoXLR"
        default: L("Appareil", "Device")
        }
        return group(L("Appareil", "Device")) {
            row(L("Modèle", "Model")) { value(model) }
            row(L("Version du micrologiciel", "Firmware version"), L("Lecture seule : \(AppName.full) ne met jamais le micrologiciel à jour", "Read-only: \(AppName.full) never updates the firmware")) {
                value(hardware?.versions.firmware.description ?? "—")
            }
            row(L("Moteur GoXLR Utility", "GoXLR Utility engine")) { value(session.status?.config.daemonVersion ?? "—") }
        }
    }
}
