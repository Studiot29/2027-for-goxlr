import GoXLRKit
import SwiftUI

// Ce qui se pose par-dessus la scène : menus, panneau rapide, feuille Licences.

/// Menu de Studio (source, cible, profils), posé sous le bouton qui l'a ouvert.
struct MenuLayer: View {
    let session: AppSession
    let state: StudioState
    let request: StudioState.MenuRequest

    @Environment(\.studio) private var p

    var body: some View {
        let items = state.menuItems(request.kind, session: session)
        let frame = StudioState.menuFrame(anchor: request.anchor, count: items.count)
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture { state.menu = nil }
                .accessibilityLabel(L("Fermer le menu", "Close the menu"))
                .accessibilityAddTraits(.isButton)
            VStack(spacing: 0) {
                ForEach(items) { item in
                    row(item)
                }
            }
            .padding(6)
            .frame(width: frame.width, height: frame.height, alignment: .top)
            .clipped()
            .sFloating(p, radius: 14)
            .offset(x: frame.minX, y: frame.minY)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Menu")
        }
        .frame(width: StudioScene.size.width, height: StudioScene.size.height, alignment: .topLeading)
    }

    private func row(_ item: StudioState.MenuItem) -> some View {
        Button {
            state.menu = nil
            item.action()
        } label: {
            HStack(spacing: 8) {
                SIcon(SGlyph.check, 14).foregroundStyle(p.accent).opacity(item.checked ? 1 : 0)
                if let dot = item.dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(item.label).sFont(13, item.checked ? .semibold : .regular).lineLimit(1)
                Spacer(minLength: 8)
                if !item.trailing.isEmpty {
                    Text("Fader \(item.trailing)").sFont(11).foregroundStyle(p.ink3)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowStyle())
        .disabled(item.disabledReason != nil)
        .opacity(item.disabledReason == nil ? 1 : 0.4)
        .help(item.disabledReason ?? "")
        .accessibilityLabel(item.disabledReason.map { L("\(item.label), indisponible : \($0)", "\(item.label), unavailable: \($0)") } ?? item.label)
        .accessibilityAddTraits(item.checked ? .isSelected : [])
    }
}

private struct MenuRowStyle: ButtonStyle {
    @Environment(\.studio) private var p

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(configuration.isPressed ? p.raised : .clear) }
    }
}

/// Panneau rapide : le micro, les quatre faders, les profils.
struct QuickPanel: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p

    var body: some View {
        ZStack(alignment: .topTrailing) {
            p.scrim
                .contentShape(Rectangle())
                .onTapGesture { state.panel = false }
                .accessibilityLabel(L("Fermer le panneau", "Close the panel"))
                .accessibilityAddTraits(.isButton)
            VStack(spacing: 10) {
                micButton
                VStack(spacing: 6) {
                    ForEach(FaderName.allCases, id: \.self) { fader in
                        line(fader)
                    }
                }
                VStack(spacing: 4) {
                    MenuRow(state: state, kind: .profile, title: L("Profil", "Profile"), value: session.mixer?.profileName ?? L("Aucun", "None"), height: 40)
                    MenuRow(state: state, kind: .micProfile, title: L("Profil micro", "Mic profile"), value: session.mixer?.micProfileName ?? L("Aucun", "None"), height: 40)
                }
                .padding(.top, 8)
                .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
            }
            .padding(12)
            .frame(width: 336)
            .sFloating(p, radius: 20)
            .padding(.trailing, 16)
            .padding(.top, 60)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Panneau rapide", "Quick panel"))
        }
        .frame(width: StudioScene.size.width, height: StudioScene.size.height)
    }

    private var micButton: some View {
        let muted = session.micMuted
        let reason = session.micToggleUnavailableReason
        return Button {
            session.toggleMic()
        } label: {
            HStack(spacing: 10) {
                SIcon(muted ? SGlyph.micOff : SGlyph.mic, 20)
                Text(muted ? L("Micro coupé", "Mic muted") : L("Micro ouvert", "Mic open")).sFont(14, .bold)
            }
            .foregroundStyle(muted ? Color.white : p.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(muted ? p.danger : p.raised) }
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.glassLine, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason == nil ? 1 : 0.45)
        .help(reason ?? "")
        .accessibilityLabel(muted ? L("Rétablir le micro", "Unmute the mic") : L("Couper le micro", "Mute the mic"))
        .accessibilityHint(reason ?? "")
    }

    private func line(_ fader: FaderName) -> some View {
        let channel = session.channel(of: fader)
        let muted = session.muteState(of: fader).isMuted
        let percent = session.percent(channel)
        return HStack(spacing: 10) {
            VStack(spacing: 0) {
                HStack {
                    Text(channel.studioName).sFont(12, .semibold)
                    Spacer()
                    Text(SFmt.percent(percent)).sFont(12).foregroundStyle(p.ink2)
                }
                SSlider(
                    label: L("Volume \(channel.studioName)", "\(channel.studioName) volume"), value: percent.rounded(), range: 0...100, colour: channel.studioColour,
                    valueText: SFmt.percent(percent)
                ) { session.setVolume(channel, percent: $0) }
            }
            Button {
                session.muteTap(fader)
            } label: {
                SIcon(muted ? SGlyph.speakerOff : SGlyph.speaker, 18)
                    .foregroundStyle(muted ? Color.white : p.ink)
                    .frame(width: 44, height: 44)
                    .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(muted ? p.danger : p.raised) }
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.glassLine, lineWidth: 1) }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel((muted ? L("Rétablir ", "Unmute ") : L("Couper ", "Mute ")) + channel.studioName)
            .accessibilityAddTraits(muted ? .isSelected : [])
        }
    }
}

/// Feuille « Licences ».
struct LicenceSheet: View {
    let state: StudioState

    @Environment(\.studio) private var p

    var body: some View {
        ZStack {
            p.scrim
                .contentShape(Rectangle())
                .onTapGesture { state.sheet = false }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(L("Licences", "Licenses")).font(.system(size: 18, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        state.sheet = false
                    } label: {
                        SIcon(SGlyph.close, 16).frame(width: 44, height: 44).background { Circle().fill(p.raised) }
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(L("Fermer", "Close"))
                }
                .padding(.bottom, 8)
                row(AppName.full, Licences.app)
                row("GoXLR Utility", L("Licence MIT · © 2022–2024 Craig McLure, Nathan Adams", "MIT License · © 2022–2024 Craig McLure, Nathan Adams"))
                row(L("Code et documentation de protocole", "Protocol code and documentation"), L("© 2022 Music Tribe Brands CA Ltd. · autorisation d’usage jointe au moteur", "© 2022 Music Tribe Brands CA Ltd. · usage permission shipped with the engine"))
                ScrollView {
                    Text(Licences.fullText)
                        .font(.system(size: 11, design: .monospaced)).lineSpacing(2).foregroundStyle(p.ink2)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(height: 240)
                .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.raised) }
                .accessibilityLabel(L("Texte complet des licences du moteur", "Full text of the engine licenses"))
                Text(Licences.disclaimer)
                    .sFont(12).lineSpacing(2).foregroundStyle(p.ink2).padding(.top, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(width: 520)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(p.surface).shadow(color: .black.opacity(0.45), radius: 40, y: 30)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Licences", "Licenses"))
            .accessibilityAddTraits(.isModal)
        }
        .frame(width: StudioScene.size.width, height: StudioScene.size.height)
    }

    private func row(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).sFont(13, .semibold)
            Text(detail).sFont(12).foregroundStyle(p.ink2)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}
