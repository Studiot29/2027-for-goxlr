import GoXLRKit
import SwiftUI

/// Écran Mixeur : quatre tranches, puis le niveau du micro, Cough, Bleep et les voies sans fader.
struct StudioMixer: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            HStack(spacing: 8) {
                ForEach(FaderName.allCases, id: \.self) { fader in
                    MixerStrip(session: session, state: state, fader: fader)
                }
            }
            VStack(spacing: 8) {
                levelCard
                HStack(alignment: .top, spacing: 8) {
                    coughCard
                    bleepCard
                }
                .frame(height: 192)
                othersCard
            }
            .frame(width: 304, height: 728)
        }
        .frame(width: 1032, height: 728, alignment: .topLeading)
    }

    // MARK: Niveau du micro

    private var levelCard: some View {
        let muted = session.micMuted
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                STitle(L("Niveau du micro", "Mic level"))
                Spacer(minLength: 0)
                Circle().fill(muted ? p.danger : p.ok).frame(width: 8, height: 8)
                SCaption(muted ? L("Coupé", "Muted") : L("Ouvert", "Open"))
            }
            HStack(alignment: .center) {
                Text(SFmt.db(session.micLevelDb)).font(.system(size: 28, weight: .light)).monospacedDigit().tracking(-0.5)
                Spacer(minLength: 0)
                Button {
                    state.go(.mic)
                } label: {
                    HStack(spacing: 4) {
                        Text(L("Régler", "Adjust")).sFont(12)
                        SIcon(SGlyph.arrow, 13)
                    }
                    .foregroundStyle(p.accent)
                    .frame(height: 32)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(L("Régler le micro", "Adjust the mic"))
            }
            .padding(.top, 6)
            .padding(.bottom, 8)
            SLevelBar(level: session.micLevel)
                .frame(height: 18)
                .opacity(muted ? 0.35 : 1)
                .accessibilityElement()
                .accessibilityLabel(L("Niveau du micro", "Mic level"))
                .accessibilityValue(muted ? L("coupé", "muted") : SFmt.db(session.micLevelDb))
            HStack {
                Text("−60")
                Spacer()
                Text("−40")
                Spacer()
                Text("−20")
                Spacer()
                Text("0 dB")
            }
            .sFont(10)
            .foregroundStyle(p.ink3)
            .padding(.top, 4)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .sCard(p)
    }

    // MARK: Cough

    private var coughCard: some View {
        let cough = session.mixer?.coughButton
        let toggle = cough?.isToggle ?? false
        let muted = cough?.state.isMuted ?? false
        let target = cough?.muteType ?? .all
        let reason = session.coughPressUnavailableReason
        let sub = muted
            ? L("Coupé : \(cough?.state == .mutedToAll ? MuteFunction.all.label : target.label)", "Muted: \(cough?.state == .mutedToAll ? MuteFunction.all.label : target.label)")
            : toggle ? L("Bascule", "Toggle") : L("Sur l’appareil", "On the device")
        return VStack(spacing: 6) {
            HoldButton(
                label: L("Cough, coupe-micro", "Cough, mic mute"), hint: reason ?? L("Un appui coupe vers la cible, un appui long coupe partout.", "A press mutes to the target, a long press mutes everywhere."), pressed: muted,
                holdMilliseconds: Int(session.mixer?.settings.muteHoldDuration ?? 500), barColour: p.danger, tapOnShortRelease: true,
                onTap: { session.coughTap() }, onLong: { session.coughLongPress() }
            ) {
                bigButton(SGlyph.cough, "Cough", sub, fill: muted ? p.danger : p.raised, ink: muted ? .white : p.ink)
            }
            .disabled(reason != nil)
            .opacity(reason == nil || muted ? 1 : 0.6)
            SSegments {
                SSeg(label: L("Maintenir", "Hold"), on: !toggle, height: 40, fontSize: 11) { session.perform(.setCoughIsHold(true)) }
                SSeg(label: L("Bascule", "Toggle"), on: toggle, height: 40, fontSize: 11) { session.perform(.setCoughIsHold(false)) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Mode du bouton Cough", "Cough button mode"))
            MenuRow(state: state, kind: .coughTarget, title: L("Cible", "Target"), value: target.label, padding: 8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sCard(p)
    }

    private func bigButton(_ glyph: String, _ title: String, _ sub: String, fill: Color, ink: Color) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                SIcon(glyph, 18)
                Text(title).sFont(15, .bold)
            }
            Text(sub).sFont(11).opacity(0.82).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill) }
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
    }

    // MARK: Bleep

    private var bleepCard: some View {
        let db = session.level("bleep", session.mixer?.levels.bleep ?? -20)
        let range = EngineRanges.bleepVolume
        let active = session.mixer?.buttonDown[.bleep] ?? false
        let reason = L("Le bip ne se déclenche que depuis le bouton de l’appareil.", "The bleep can only be triggered from the button on the device.")
        return VStack(spacing: 6) {
            bigButton(
                SGlyph.bleep, "Bleep", active ? L("Bip en cours", "Bleeping") : L("Sur l’appareil", "On the device"), fill: active ? p.accent : p.raised,
                ink: active ? p.onAccent : p.ink)
                .opacity(active ? 1 : 0.6)
                .help(reason)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Bleep, censure", "Bleep, censor"))
                .accessibilityValue(active ? L("bip en cours", "bleeping") : L("au repos", "idle"))
                .accessibilityHint(reason)
            VStack(alignment: .leading, spacing: 0) {
                SCaption(L("Volume du bip", "Bleep volume"))
                Text(SFmt.db(db)).sFont(18).padding(.top, 4).padding(.bottom, 2)
                SSlider(
                    label: L("Volume du bleep", "Bleep volume"), value: db, range: Double(range.lowerBound)...Double(range.upperBound), valueText: SFmt.db(db)
                ) { session.setBleep($0) }
            }
            .padding(.horizontal, 4)
            .frame(maxHeight: .infinity)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sCard(p)
    }

    // MARK: Voies sans fader

    private var looseChannels: [ChannelName] {
        let used = FaderName.allCases.map { session.channel(of: $0) }
        return ChannelName.studioOrder.filter { !used.contains($0) }
    }

    private var othersCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            STitle(L("Canaux sans fader", "Channels without a fader")).padding(.bottom, 4)
            ForEach(looseChannels, id: \.self) { channel in
                let text = SFmt.percent(session.percent(channel))
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2).fill(channel.studioColour).frame(width: 4, height: 16)
                    Text(channel.studioName).sFont(12).lineLimit(1).frame(width: 84, alignment: .leading)
                    SSlider(
                        label: L("Volume \(channel.studioName)", "\(channel.studioName) volume"), value: session.percent(channel).rounded(), range: 0...100,
                        colour: channel.studioColour, valueText: text
                    ) { session.setVolume(channel, percent: $0) }
                    Text(text).sFont(12).foregroundStyle(p.ink2).frame(width: 40, alignment: .trailing)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Volumes des canaux sans fader", "Volumes of channels without a fader"))
    }
}

// MARK: - Tranche

/// Une tranche : source, fader, volume, bouton mute, cible et geste du mute.
struct MixerStrip: View {
    let session: AppSession
    let state: StudioState
    let fader: FaderName

    @Environment(\.studio) private var p

    private var channel: ChannelName { session.channel(of: fader) }
    private var mute: MuteState { session.muteState(of: fader) }
    private var target: MuteFunction { session.mixer?.faderStatus[fader]?.muteType ?? .all }
    /// Vrai quand la voie ne passe plus : son mute, ou le cough pour le micro.
    private var dim: Bool {
        mute.isMuted || (channel == .mic && session.mixer?.coughButton.state.isMuted == true)
    }

    var body: some View {
        let colour = channel.studioColour
        VStack(spacing: 0) {
            sourceButton.padding(.top, 2)
            faderArea.padding(.top, 14).padding(.bottom, 10)
            volumeNumber
            if let mixB = session.submixPercent(channel) { submixRow(mixB) }
            muteButton.padding(.top, 10)
            MenuRow(state: state, kind: .target(fader), title: L("Cible", "Target"), value: target.label).padding(.top, 6)
            SSegments {
                SSeg(label: L("Appui", "Press"), on: state.mode(of: fader) == .press, height: 40) { state.muteMode[fader] = .press }
                SSeg(label: L("Appui long", "Long press"), on: state.mode(of: fader) == .long, height: 40) { state.muteMode[fader] = .long }
            }
            .padding(.top, 6)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Geste du bouton Couper", "Mute button gesture"))
        }
        .padding(12)
        .frame(width: 172, height: 728)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(p.surface)
                .overlay(alignment: .top) { Rectangle().fill(colour).frame(height: 4) }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: p.cardShadow, radius: 4, y: 2)
        }
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(p.cardRing, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Fader \(fader.letter), \(channel.studioName)")
    }

    private var sourceButton: some View {
        MenuAnchor(state: state, kind: .source(fader), label: L("Source du fader \(fader.letter)", "Source of fader \(fader.letter)"), value: channel.studioName) {
            HStack(spacing: 8) {
                Text(fader.letter)
                    .sFont(14, .bold)
                    .foregroundStyle(p.onChannel)
                    .frame(width: 28, height: 28)
                    .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(channel.studioColour) }
                Text(channel.studioName).sFont(14, .semibold).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                SIcon(SGlyph.chevron, 14)
            }
            .padding(.leading, 6)
            .padding(.trailing, 8)
            .frame(height: 44)
            .soft(p)
        }
    }

    private var faderArea: some View {
        let percent = session.percent(channel)
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(["100", "75", "50", "25", "0"], id: \.self) { mark in
                    Text(mark)
                    if mark != "0" { Spacer(minLength: 0) }
                }
            }
            .sFont(10)
            .foregroundStyle(p.ink3)
            .padding(.vertical, 22)
            .frame(width: 20, alignment: .trailing)
            .accessibilityHidden(true)
            VFader(session: session, channel: channel, colour: dim ? p.ink3 : channel.studioColour)
                .frame(width: 48)
            HStack(spacing: 3) {
                VolumeLeds(fraction: percent / 100, colour: channel.studioColour, lit: !dim)
                VolumeLeds(fraction: percent / 100, colour: channel.studioColour, lit: !dim)
            }
            .padding(.vertical, 20)
            .accessibilityHidden(true)
        }
        .frame(maxHeight: .infinity)
    }

    private var volumeNumber: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(Int(session.percent(channel).rounded()))")
                .font(.system(size: 30, weight: .light)).monospacedDigit().tracking(-0.6)
                .foregroundStyle(dim ? p.ink3 : p.ink)
            Text("%").sFont(13).foregroundStyle(p.ink2)
        }
        .frame(height: 42)
        .accessibilityHidden(true)
    }

    private func submixRow(_ percent: Double) -> some View {
        let linked = session.submixLinked(channel)
        let text = SFmt.percent(percent)
        return HStack(spacing: 4) {
            SCaption("Mix B").fixedSize()
            SSlider(
                label: L("Sous-mix \(channel.studioName)", "\(channel.studioName) submix"), value: percent.rounded(), range: 0...100, colour: channel.studioColour, valueText: text
            ) { session.setSubmix(channel, percent: $0) }
            Button {
                session.perform(.setSubMixLinked(channel, !linked))
            } label: {
                SIcon(SGlyph.link, 13)
                    .foregroundStyle(linked ? p.onAccent : p.ink2)
                    .frame(width: 22, height: 22)
                    .background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(linked ? p.accent : p.raised) }
            }
            .buttonStyle(PressStyle())
            .help(linked ? L("Mix B lié au mix A : cliquer pour délier", "Mix B linked to mix A: click to unlink") : L("Lier le mix B au mix A", "Link mix B to mix A"))
            .accessibilityLabel(L("Lier le mix B au mix A", "Link mix B to mix A"))
            .accessibilityAddTraits(linked ? .isSelected : [])
        }
        .frame(height: 32)
    }

    private var muteButton: some View {
        let muted = mute.isMuted
        let long = state.mode(of: fader) == .long
        let hold = Int(session.mixer?.settings.muteHoldDuration ?? 500)
        let sub = muted ? (mute == .mutedToAll ? MuteFunction.all.label : target.label) : (long ? L("Maintenir", "Hold") : L("Appui", "Press"))
        let hint = long
            ? L("Maintenir \(SFmt.ms(Double(hold))) : coupe partout, comme l’appui long de l’appareil.", "Hold for \(SFmt.ms(Double(hold))): mutes everywhere, like a long press on the device.")
            : L("Un clic coupe vers la cible, comme l’appui court de l’appareil.", "A click mutes to the target, like a short press on the device.")
        return HoldButton(
            label: (muted ? L("Rétablir ", "Unmute ") : L("Couper ", "Mute ")) + channel.studioName, hint: hint, pressed: muted,
            holdMilliseconds: long ? hold : nil, barColour: muted ? .white : p.danger,
            onTap: { session.muteTap(fader) }, onLong: { session.holdMute(fader) }
        ) {
            HStack(spacing: 10) {
                SIcon(muted ? SGlyph.speakerOff : SGlyph.speaker, 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text(muted ? L("Coupé", "Muted") : L("Couper", "Mute")).sFont(14, .semibold)
                    Text(sub).sFont(11).opacity(0.82).lineLimit(1)
                }
            }
            .foregroundStyle(muted ? Color.white : p.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(muted ? p.danger : p.raised) }
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
        }
    }
}

/// Fader vertical : glisser sur la piste ; le déplacement est relatif quand on attrape le capuchon.
struct VFader: View {
    let session: AppSession
    let channel: ChannelName
    let colour: Color

    @Environment(\.studio) private var p
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool
    /// Écart entre le pointeur et le centre du capuchon au début du geste ; `nil` hors glissement.
    @State private var grab: Double?

    private static let cap = 56.0

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let travel = max(1, height - Self.cap)
            let percent = session.percent(channel)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 3).fill(p.well).frame(width: 6, height: max(0, height - 40)).offset(x: 21, y: 20)
                ticks(height: height)
                RoundedRectangle(cornerRadius: 3).fill(colour)
                    .frame(width: 6, height: travel * percent / 100)
                    .offset(x: 21, y: height - 20 - travel * percent / 100)
                capView.offset(x: 2, y: travel * (1 - percent / 100))
            }
            .frame(width: 48, height: height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard enabled else { return }
                        if grab == nil {
                            let centre = Self.cap / 2 + (1 - session.percent(channel) / 100) * travel
                            let offset = gesture.startLocation.y - centre
                            grab = abs(offset) <= Self.cap / 2 ? offset : 0
                        }
                        let y = gesture.location.y - (grab ?? 0) - Self.cap / 2
                        session.setVolume(channel, percent: (1 - y / travel) * 100)
                    }
                    .onEnded { _ in grab = nil })
        }
        .focusable(enabled)
        .focused($focused)
        .focusEffectDisabled()
        .modifier(SFocusRing(focused: focused, radius: 10))
        .onKeyPress(keys: [.upArrow, .rightArrow]) { _ in nudge(1) }
        .onKeyPress(keys: [.downArrow, .leftArrow]) { _ in nudge(-1) }
        .onKeyPress(.pageUp) { nudge(10) }
        .onKeyPress(.pageDown) { nudge(-10) }
        .onKeyPress(.home) { nudge(-100) }
        .onKeyPress(.end) { nudge(100) }
        .accessibilityElement()
        .accessibilityLabel(L("Volume \(channel.studioName)", "\(channel.studioName) volume"))
        .accessibilityValue(SFmt.percent(session.percent(channel)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: _ = nudge(1)
            case .decrement: _ = nudge(-1)
            @unknown default: break
            }
        }
    }

    private func ticks(height: Double) -> some View {
        let p = p
        return Canvas { ctx, size in
            let top = 28.0, span = size.height - 56
            guard span > 0 else { return }
            var lines = Path()
            for step in 0...8 {
                let y = (top + span * Double(step) * 0.1245).rounded() + 0.5
                lines.move(to: CGPoint(x: 8, y: y))
                lines.addLine(to: CGPoint(x: size.width - 8, y: y))
            }
            ctx.stroke(lines, with: .color(p.line), lineWidth: 1)
        }
        .frame(width: 48, height: height)
        .allowsHitTesting(false)
    }

    private var capView: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(LinearGradient(colors: [p.capTop, p.capBottom], startPoint: .top, endPoint: .bottom))
            .shadow(color: p.capShadow, radius: 6, y: 6)
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.capRing, lineWidth: 1) }
            .overlay {
                VStack(spacing: 5) {
                    Rectangle().fill(p.line).frame(width: 28, height: 1)
                    RoundedRectangle(cornerRadius: 2).fill(colour).frame(width: 36, height: 3)
                    Rectangle().fill(p.line).frame(width: 28, height: 1)
                }
            }
            .frame(width: 44, height: Self.cap)
    }

    private func nudge(_ step: Double) -> KeyPress.Result {
        session.setVolume(channel, percent: (session.percent(channel) + step).rounded())
        return .handled
    }
}

/// Colonne de diodes à côté du fader : allumée jusqu'au volume réglé, comme sur l'appareil.
/// (Le moteur ne donne pas le niveau sonore des voies : ce n'est pas un vumètre.)
struct VolumeLeds: View {
    @Environment(\.studio) private var p
    let fraction: Double
    let colour: Color
    let lit: Bool

    var body: some View {
        let p = p
        Canvas { ctx, size in
            let threshold = size.height * (1 - max(0, min(1, fraction)))
            var y = 0.0
            while y < size.height {
                let on = lit && y + 2.5 >= threshold
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: min(5, size.height - y))), with: .color(on ? colour : p.well))
                y += 7
            }
        }
        .frame(width: 7)
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }
}
