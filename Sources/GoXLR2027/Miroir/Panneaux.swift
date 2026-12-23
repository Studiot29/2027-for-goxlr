import GoXLRKit
import SwiftUI

/// Panneau rapide de la barre d'outils : couper le micro, les quatre faders, les profils.
struct MenuPanel: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.sRGB, red: 8 / 255, green: 6 / 255, blue: 14 / 255, opacity: 0.18)
                .frame(width: 1280, height: 744)
                .offset(y: 56)
                .onTapGesture { state.menuOpen = false }
                .accessibilityLabel(L("Fermer le panneau", "Close the panel"))
                .accessibilityAddTraits(.isButton)
            VStack(spacing: 10) {
                micButton
                VStack(spacing: 0) {
                    ForEach(FaderName.allCases, id: \.self) { fader in
                        faderRow(fader)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p.card) }
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
                profileList
            }
            .padding(14)
            .frame(width: 340)
            .navGlass(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .offset(x: 1280 - 16 - 340, y: 56)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Panneau rapide", "Quick panel"))
        }
        .frame(width: 1280, height: 800, alignment: .topLeading)
    }

    private var micButton: some View {
        let muted = session.micMuted
        let reason = session.micToggleUnavailableReason
        return Button {
            session.toggleMic()
        } label: {
            HStack(spacing: 14) {
                Icon(d: Glyph.mic, size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(muted ? L("Micro coupé", "Mic muted") : L("Couper le micro", "Mute the mic")).mText(15, .bold)
                    Text(muted ? L("Cliquer pour réactiver", "Click to unmute") : L("Le micro est en direct", "The mic is live")).mText(12)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(muted ? Color.white : p.txt)
            .padding(.horizontal, 18)
            .frame(height: 64)
            .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(muted ? p.danger : p.card) }
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason == nil ? 1 : 0.45)
        .help(reason ?? "")
    }

    private func faderRow(_ fader: FaderName) -> some View {
        let channel = session.channel(of: fader)
        let muted = session.muteState(of: fader).isMuted
        let text = session.percentText(channel)
        return HStack(spacing: 8) {
            Text(channel.label).mText(12, .semibold).lineLimit(1).frame(width: 64, alignment: .leading)
            MSlider(label: L("Volume \(channel.label)", "\(channel.label) volume"), value: session.percent(channel).rounded(), range: 0...100, valueText: text) {
                session.setVolume(channel, percent: $0)
            }
            Text(text).mText(12).frame(width: 40, alignment: .trailing)
            Button {
                session.muteTap(fader)
            } label: {
                Icon(d: muted ? Glyph.speakerOff : Glyph.speakerOn, size: 16, lineWidth: 2)
                    .foregroundStyle(muted ? Color.white : p.txt)
                    .frame(width: 32, height: 32)
                    .background { Circle().fill(muted ? p.danger : p.card2) }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel((muted ? L("Réactiver ", "Unmute ") : L("Couper ", "Mute ")) + channel.label)
        }
        .frame(height: 40)
    }

    private var profileList: some View {
        let current = session.mixer?.profileName ?? ""
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(L("Profil", "Profile")).padding(.horizontal, 8).padding(.bottom, 4)
            ForEach(session.profiles.prefix(9), id: \.self) { name in
                let on = name == current
                Button {
                    session.perform(.loadProfile(name, true))
                } label: {
                    HStack(spacing: 8) {
                        Icon(d: Glyph.check, size: 14, lineWidth: 3).opacity(on ? 1 : 0)
                        Text(name).mText(13, .medium).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(on ? p.accTxt : p.txt)
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(p.card) }
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
    }
}

/// Feuilles de la maquette (FetHead, Licences), posées sur la scène.
struct SheetLayer: View {
    let session: AppSession
    let state: MiroirState
    let sheet: MiroirState.Sheet

    @Environment(\.palette) private var p

    var body: some View {
        ZStack {
            Color(.sRGB, red: 8 / 255, green: 6 / 255, blue: 14 / 255, opacity: 0.44)
                .onTapGesture { state.sheet = nil }
            Group {
                switch sheet {
                case .fethead: fethead
                case .licences: licences
                }
            }
            .card(p, radius: 28)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .frame(width: 1280, height: 800)
        .onExitCommand { state.sheet = nil }
    }

    private func pillButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .mText(13, .semibold)
                .foregroundStyle(filled ? p.onAcc : p.txt)
                .padding(.horizontal, 20)
                .frame(height: 44)
                .background { Capsule().fill(filled ? p.acc : p.card2) }
                .overlay { Capsule().strokeBorder(filled ? Color.clear : p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
    }

    // MARK: FetHead

    private var fethead: some View {
        let type = session.mixer?.micStatus.micType ?? .dynamic
        let done = type == .condenser
        return VStack(alignment: .leading, spacing: 0) {
            Text(L("Micro dynamique + préampli en ligne", "Dynamic mic + inline preamp")).font(.system(size: 24, weight: .bold)).tracking(-0.5)
            fetheadDiagram.frame(width: 576, height: 112).padding(.vertical, 20)
            Text(LK(
                "Il faut choisir \(Text("Condenser").bold()), même avec un micro dynamique : le FetHead a besoin de courant pour amplifier, et la Mini n’en envoie (24 V) que dans ce mode. Ce courant s’arrête au préampli, il n’atteint pas le micro.",
                "You have to pick \(Text("Condenser").bold()), even with a dynamic mic: the FetHead needs power to amplify, and the Mini only sends it (24 V) in this mode. That power stops at the preamp, it never reaches the mic."
            ))
                .font(.system(size: 15))
                .fixedSize(horizontal: false, vertical: true)
            Text(L("Vérifiez dans la notice de votre préampli qu’il accepte 24 V. Réglez ensuite le gain en parlant, jusqu’à la zone « Bon ».", "Check in your preamp’s manual that it accepts 24 V. Then set the gain while talking, up to the “Good” zone."))
                .mText(13).foregroundStyle(p.txt2).padding(.top, 8).fixedSize(horizontal: false, vertical: true)
            Text(done ? L("Condenser est déjà sélectionné.", "Condenser is already selected.") : L("Type actuel : \(type.rawValue). Le préampli reste muet.", "Current type: \(type.rawValue). The preamp stays silent."))
                .mText(13, .semibold).padding(.top, 12)
            HStack(spacing: 8) {
                Spacer()
                pillButton(L("Fermer", "Close"), filled: false) { state.sheet = nil }
                pillButton(L("Passer en Condenser, gain 30 dB", "Switch to Condenser, 30 dB gain"), filled: true) {
                    // `SetMicrophoneGain` règle le gain du type donné et le rend actif.
                    session.perform(.setMicrophoneGain(.condenser, 30))
                    state.sheet = nil
                }
            }
            .padding(.top, 20)
        }
        .padding(32)
        .frame(width: 640)
        .accessibilityLabel(L("Micro dynamique avec préampli en ligne", "Dynamic mic with inline preamp"))
    }

    private var fetheadDiagram: some View {
        let p = p
        return Canvas { ctx, _ in
            func box(_ x: Double, _ label: String, accent: Bool) {
                let rect = Path(roundedRect: CGRect(x: x, y: 24, width: 140, height: 56), cornerRadius: 16)
                ctx.fill(rect, with: .color(p.card2))
                ctx.stroke(rect, with: .color(accent ? p.accTxt : p.line2), lineWidth: accent ? 2 : 1)
                ctx.draw(Text(label).font(.system(size: 13, weight: .bold)).foregroundStyle(p.txt), at: CGPoint(x: x + 70, y: 52))
            }
            box(1, L("Micro dynamique", "Dynamic mic"), accent: false)
            box(218, "FetHead", accent: true)
            box(435, "Mini (XLR)", accent: false)
            ctx.stroke(SVG.path("M141 44H218M358 44H435"), with: .color(p.txt), lineWidth: 3)
            ctx.stroke(
                SVG.path("M435 62H362M372 54l-10 8l10 8"), with: .color(Color(hex: "FF9F0A")),
                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            ctx.draw(Text("24 V").font(.system(size: 12)).foregroundStyle(p.txt2), at: CGPoint(x: 396, y: 96))
            ctx.draw(Text(L("signal amplifié →", "amplified signal →")).font(.system(size: 12)).foregroundStyle(p.txt2), at: CGPoint(x: 180, y: 96))
        }
        .accessibilityLabel(L("Le micro est branché au FetHead, lui-même branché à la GoXLR Mini qui lui envoie 24 volts", "The mic is plugged into the FetHead, itself plugged into the GoXLR Mini, which sends it 24 volts"))
    }

    // MARK: Licences

    private var licences: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Licences", "Licenses")).font(.system(size: 24, weight: .bold))
            licenceRow(AppName.full, Licences.app).padding(.top, 20)
            licenceRow(L("GoXLR Utility (moteur)", "GoXLR Utility (engine)"), L("Licence MIT. Copyright © 2022-2024 Craig McLure, Nathan Adams. Autorisation de Music Tribe Brands CA Ltd. pour le protocole.", "MIT License. Copyright © 2022-2024 Craig McLure, Nathan Adams. Permission from Music Tribe Brands CA Ltd. for the protocol."))
            ScrollView {
                Text(Licences.fullText)
                    .font(.system(size: 11, design: .monospaced)).lineSpacing(2).foregroundStyle(p.txt2)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(height: 240)
            .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.card2) }
            .accessibilityLabel(L("Texte complet des licences du moteur", "Full text of the engine licenses"))
            .padding(.bottom, 14)
            Text(Licences.disclaimer)
                .mText(12).foregroundStyle(p.txt2).padding(.top, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
            HStack {
                Spacer()
                pillButton(L("Fermer", "Close"), filled: true) { state.sheet = nil }
            }
            .padding(.top, 16)
        }
        .padding(32)
        .frame(width: 560)
        .accessibilityLabel(L("Licences", "Licenses"))
    }

    private func licenceRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mText(15, .semibold)
            Text(detail).mText(13).foregroundStyle(p.txt2)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
    }
}
