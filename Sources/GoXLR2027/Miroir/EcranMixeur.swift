import GoXLRKit
import SwiftUI

/// Grille à colonnes égales (les `grid-template-columns:repeat(n,1fr)` de la maquette).
struct EqualGrid<Item, Cell: View>: View {
    let items: [Item]
    let columns: Int
    var spacing: CGFloat = 6
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        let rows = (items.count + columns - 1) / max(1, columns)
        VStack(spacing: spacing) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        if index < items.count {
                            cell(items[index]).frame(maxWidth: .infinity)
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                        }
                    }
                }
            }
        }
    }
}

extension View {
    /// Carte posée dans la scène : marges, taille imposée, décor, position.
    func panel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, padding: EdgeInsets, palette: Palette, radius: CGFloat = 20) -> some View {
        self.padding(padding)
            .frame(width: width, height: height, alignment: .topLeading)
            .card(palette, radius: radius)
            .offset(x: x, y: y)
    }
}

extension EdgeInsets {
    init(_ all: CGFloat) { self.init(top: all, leading: all, bottom: all, trailing: all) }
    init(v: CGFloat, h: CGFloat) { self.init(top: v, leading: h, bottom: v, trailing: h) }
}

/// Barre de niveau à segments : vert, orange, rouge. `level` de 0 à 1.
struct LevelBar: View {
    @Environment(\.palette) private var p
    let level: Double
    var vertical = true
    /// Seuils orange et rouge (fractions de la longueur).
    var amber = 0.68
    var red = 0.88
    var stripe = 0.28

    var body: some View {
        Canvas { ctx, size in
            let length = vertical ? size.height : size.width
            let lit = length * max(0, min(1, level))
            func band(_ from: Double, _ to: Double, _ colour: String) {
                let a = length * from, b = min(length * to, lit)
                guard b > a else { return }
                let rect = vertical
                    ? CGRect(x: 0, y: size.height - b, width: size.width, height: b - a)
                    : CGRect(x: a, y: 0, width: b - a, height: size.height)
                ctx.fill(Path(rect), with: .color(Color(hex: colour)))
            }
            band(0, amber, "1FBF55")
            band(amber, red, "FFB000")
            band(red, 1, "FF3B30")
            var position = 6.0
            while position < lit {
                let rect = vertical
                    ? CGRect(x: 0, y: size.height - position - 2, width: size.width, height: 2)
                    : CGRect(x: position, y: 0, width: 2, height: size.height)
                ctx.fill(Path(rect), with: .color(.black.opacity(stripe)))
                position += 8
            }
        }
        .background(p.track)
        .clipShape(Capsule())
    }
}

/// En-tête d'inspecteur : étiquette, titre, grand nombre facultatif.
struct InspectorHeader: View {
    @Environment(\.palette) private var p
    let label: String
    let title: String
    var big: Int?

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(label)
                Text(title).font(.system(size: 28, weight: .bold)).tracking(-0.5).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let big {
                Text("\(Text("\(big)").font(.system(size: 48, weight: .bold, design: .rounded)).monospacedDigit())\(Text(L(" %", "%")).font(.system(size: 18)).foregroundStyle(p.txt2))")
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Section « étiquette + contenu » des inspecteurs.
struct LabelledBlock<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(label)
            content
        }
    }
}

struct MixerScreen: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p

    var body: some View {
        ZStack(alignment: .topLeading) {
            micColumn.frame(width: 80).offset(x: 48, y: 88)
            looseCard
            inspector
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    // MARK: Colonne du micro

    private var micColumn: some View {
        let muted = session.micMuted
        let reason = session.micToggleUnavailableReason
        return VStack(spacing: 12) {
            SectionLabel(L("Micro", "Mic"))
            MicMeter(session: session, vertical: true)
                .frame(width: 14, height: 320)
                .accessibilityLabel(L("Vumètre du micro", "Mic meter"))
            Text(muted ? L("Coupé", "Muted") : L("En direct", "Live")).mText(12, .semibold).foregroundStyle(muted ? p.danger : p.txt)
            Button {
                session.toggleMic()
            } label: {
                Text(muted ? L("Réactiver", "Unmute") : L("Couper", "Mute"))
                    .mText(12, .semibold)
                    .foregroundStyle(muted ? Color.white : p.txt)
                    .frame(width: 80, height: 44)
                    .background { Capsule().fill(muted ? p.danger : p.card).shadow(color: p.shadow, radius: 10, y: 6) }
                    .overlay { Capsule().strokeBorder(p.line, lineWidth: 1) }
            }
            .buttonStyle(PressStyle())
            .disabled(reason != nil)
            .opacity(reason == nil ? 1 : 0.4)
            .help(reason ?? "")
            .accessibilityLabel(muted ? L("Réactiver le micro", "Unmute the mic") : L("Couper le micro", "Mute the mic"))
        }
    }

    // MARK: Canaux sans fader

    private var looseChannels: [ChannelName] {
        let used = FaderName.allCases.map { session.channel(of: $0) }
        return ChannelName.allCases.filter { !used.contains($0) }
    }

    private var looseCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(L("Sans fader", "No fader"))
            HStack(alignment: .top, spacing: 8) {
                ForEach(looseChannels, id: \.self) { channel in
                    looseCell(channel)
                }
            }
        }
        .panel(16, 604, 840, 124, padding: EdgeInsets(v: 12, h: 16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Volumes des canaux sans fader", "Volumes of channels without a fader"))
    }

    private func looseCell(_ channel: ChannelName) -> some View {
        let on = state.selection == .channel(channel)
        let text = session.percentText(channel)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                state.selection = .channel(channel)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(channel.label).mText(12, .semibold).lineLimit(1)
                    Text(text).mText(12).foregroundStyle(p.txt2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 40)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(L("Volume \(channel.label)", "\(channel.label) volume"))
            MSlider(label: channel.label, value: session.percent(channel).rounded(), range: 0...100, valueText: text) {
                session.setVolume(channel, percent: $0)
            }
        }
        .padding(EdgeInsets(top: 4, leading: 6, bottom: 0, trailing: 6))
        .frame(maxWidth: .infinity)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? p.accSoft : .clear) }
    }

    // MARK: Inspecteur

    private var inspector: some View {
        Group {
            switch state.selection {
            case let .fader(fader): faderInspector(fader)
            case .cough: coughInspector
            case .bleep: bleepInspector
            case let .channel(channel): channelInspector(channel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panel(872, 16, 392, 712, padding: EdgeInsets(24), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Réglage de l’élément choisi", "Settings for the selected element"))
    }

    private func volumeSlider(_ channel: ChannelName, label: String) -> some View {
        MSlider(label: label, value: session.percent(channel).rounded(), range: 0...100, valueText: session.percentText(channel)) {
            session.setVolume(channel, percent: $0)
        }
    }

    private func faderInspector(_ fader: FaderName) -> some View {
        let channel = session.channel(of: fader)
        let status = session.mixer?.faderStatus[fader]
        let target = status?.muteType ?? .all
        let mute = status?.muteState ?? .unmuted
        let hold = Fmt.ms(Double(session.mixer?.settings.muteHoldDuration ?? 500))
        let sentence = mute == .unmuted
            ? L("Le son passe.", "Sound is passing.")
            : mute == .mutedToAll || target == .all ? L("\(channel.label) est coupé partout.", "\(channel.label) is muted everywhere.") : L("\(channel.label) est coupé vers : \(target.label).", "\(channel.label) is muted to: \(target.label).")
        return VStack(alignment: .leading, spacing: 16) {
            InspectorHeader(label: "Fader \(fader.letter)", title: channel.label, big: Int(session.percent(channel).rounded()))
            volumeSlider(channel, label: L("Volume du fader", "Fader volume"))
            if let mixB = session.submixPercent(channel) { submixRow(channel, mixB) }
            LabelledBlock(label: "Source") {
                EqualGrid(items: ChannelName.allCases, columns: 3) { source in
                    let other = session.fader(of: source)
                    let swap = other != nil && other != fader
                    Chip(
                        label: source.label, on: source == channel,
                        tip: swap ? L("Sur le fader \(other?.letter ?? "") : les deux seront échangés", "On fader \(other?.letter ?? ""): the two will be swapped") : "",
                        height: 34, expand: true, tag: swap ? other?.letter ?? "" : ""
                    ) {
                        session.perform(.setFader(fader, source))
                    }
                }
            }
            Rectangle().fill(p.line).frame(height: 1)
            LabelledBlock(label: L("Le bouton mute coupe", "The mute button mutes")) {
                FlowLayout(spacing: 6) {
                    ForEach(muteTargets, id: \.self) { function in
                        let allowed = AppSession.muteTargetAllowed(channel, function)
                        Chip(
                            label: function.label, on: target == function, disabled: !allowed,
                            tip: allowed ? "" : channel == .chat ? L("Le chat ne peut pas être coupé vers lui-même", "Chat can’t be muted to itself") : L("Cette source se coupe seulement partout", "This source can only be muted everywhere")
                        ) {
                            session.perform(.setFaderMuteFunction(fader, function))
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                LabelledBlock(label: L("État", "State")) {
                    EqualGrid(items: [(L("Actif", "Active"), MuteState.unmuted), (L("Appui", "Press"), .mutedToX), (L("Appui long", "Long press"), .mutedToAll)], columns: 3) { item in
                        Chip(label: item.0, on: mute == item.1, expand: true) {
                            session.perform(.setFaderMuteState(fader, item.1))
                        }
                    }
                }
                Text(sentence).mText(13, .semibold).padding(.top, 8)
                Text(L("Appui : coupe vers la cible. Appui long (\(hold)) : coupe partout.", "Press: mutes to the target. Long press (\(hold)): mutes everywhere."))
                    .mText(13).foregroundStyle(p.txt2).padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            lightButton(fader)
        }
    }

    /// Cibles de mute proposées : celles de la maquette, plus celles de Stream Mix 2 si l'appareil l'a.
    private var muteTargets: [MuteFunction] {
        session.capabilities?.muteFunctions ?? [.all, .toStream, .toVoiceChat, .toPhones, .toLineOut]
    }

    private func submixRow(_ channel: ChannelName, _ percent: Double) -> some View {
        let linked = session.submixLinked(channel)
        let text = L("\(Int(percent.rounded())) %", "\(Int(percent.rounded()))%")
        return HStack(spacing: 8) {
            SectionLabel("Mix B")
            MSlider(label: L("Volume du mix B", "Mix B volume"), value: percent.rounded(), range: 0...100, valueText: text) {
                session.setSubmix(channel, percent: $0)
            }
            Text(text).mText(13).frame(width: 44, alignment: .trailing)
            Chip(label: L("Lier à A", "Link to A"), on: linked) { session.perform(.setSubMixLinked(channel, !linked)) }
        }
    }

    private func lightButton(_ fader: FaderName) -> some View {
        let colours = session.mixer?.lighting.faders[fader]?.colours
        return Button {
            state.lightSelection = .fader(fader)
            state.go(.light)
        } label: {
            HStack(spacing: 12) {
                VStack(spacing: 0) {
                    Color(hex: colours?.colourOne ?? "000000")
                    Color(hex: colours?.colourTwo ?? "000000")
                }
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(p.line2, lineWidth: 1) }
                Text(L("Lumière de ce fader", "This fader’s lighting")).mText(13, .semibold)
                Spacer()
                Icon(d: Glyph.chevron, size: 16, lineWidth: 2)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.card2) }
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
    }

    // MARK: Cough

    private var coughInspector: some View {
        let cough = session.mixer?.coughButton
        let toggle = cough?.isToggle ?? false
        let target = cough?.muteType ?? .all
        let muted = cough?.state.isMuted ?? false
        let where_ = target == .all ? L("partout", "everywhere") : L("vers : \(target.label)", "to: \(target.label)")
        let hold = Fmt.ms(Double(session.mixer?.settings.muteHoldDuration ?? 500))
        let help = toggle
            ? L("Un appui coupe \(where_), un second réactive. Un appui long (\(hold)) coupe partout et le bouton clignote.", "One press mutes \(where_), a second unmutes. A long press (\(hold)) mutes everywhere and the button blinks.")
            : L("Le micro est coupé \(where_) tant que le bouton reste enfoncé.", "The mic is muted \(where_) while the button is held down.")
        return VStack(alignment: .leading, spacing: 20) {
            InspectorHeader(label: L("Coupe-micro", "Mic mute"), title: "Cough")
            LabelledBlock(label: "Mode") {
                HStack(spacing: 6) {
                    Chip(label: L("Maintenir", "Hold"), on: !toggle, expand: true) { session.perform(.setCoughIsHold(true)) }
                    Chip(label: L("Bascule", "Toggle"), on: toggle, expand: true) { session.perform(.setCoughIsHold(false)) }
                }
            }
            LabelledBlock(label: L("Cible", "Target")) {
                FlowLayout(spacing: 6) {
                    ForEach(muteTargets, id: \.self) { function in
                        Chip(label: function.label, on: target == function) { session.perform(.setCoughMuteFunction(function)) }
                    }
                }
            }
            Text(help).mText(13).foregroundStyle(p.txt2).fixedSize(horizontal: false, vertical: true)
            PressZoneButton(
                title: toggle ? L("Appuyer pour essayer", "Press to try") : L("Maintenez le bouton de l’appareil", "Hold the button on the device"),
                disabled: !toggle, tip: session.coughPressUnavailableReason ?? "",
                holdMilliseconds: Int(session.mixer?.settings.muteHoldDuration ?? 500),
                onLong: { session.coughLongPress() }, onTap: { session.coughTap() })
            Text(muted ? L("Micro coupé", "Mic muted") : L("Micro ouvert", "Mic open")).mText(13, .semibold).frame(maxWidth: .infinity)
            if let reason = session.coughPressUnavailableReason {
                Text(reason).mText(12).foregroundStyle(p.txt2).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
        }
    }

    // MARK: Bleep

    private var bleepInspector: some View {
        let db = session.level("bleep", session.mixer?.levels.bleep ?? -20)
        let range = EngineRanges.bleepVolume
        let span = Double(range.upperBound - range.lowerBound)
        let down = session.mixer?.buttonDown[.bleep] ?? false
        return VStack(alignment: .leading, spacing: 20) {
            InspectorHeader(label: L("Censure", "Censor"), title: "Bleep", big: Int(((db - Double(range.lowerBound)) / span * 100).rounded()))
            MSlider(
                label: L("Volume du bleep", "Bleep volume"), value: db, range: Double(range.lowerBound)...Double(range.upperBound), valueText: Fmt.db(db)
            ) {
                session.drag("bleep", $0, .setSwearButtonVolume(Int8($0)))
            }
            Text(L("\(Fmt.db(db)). Le bip remplace votre voix tant que le bouton reste enfoncé.", "\(Fmt.db(db)). The bleep replaces your voice while the button is held down."))
                .mText(13).foregroundStyle(p.txt2).fixedSize(horizontal: false, vertical: true)
            PressZoneButton(
                title: down ? L("Bleep en cours", "Bleeping") : L("Maintenez le bouton de l’appareil pour essayer", "Hold the button on the device to try"), disabled: true,
                tip: L("Le bip ne se déclenche que depuis le bouton de l’appareil.", "The bleep can only be triggered from the button on the device."), holdMilliseconds: nil, onLong: {}, onTap: {})
        }
    }

    // MARK: Canal sans fader

    private func channelInspector(_ channel: ChannelName) -> some View {
        let onFader = session.fader(of: channel)
        return VStack(alignment: .leading, spacing: 20) {
            InspectorHeader(label: L("Canal", "Channel"), title: channel.label, big: Int(session.percent(channel).rounded()))
            volumeSlider(channel, label: L("Volume du canal", "Channel volume"))
            Text(onFader.map { L("Sur le fader \($0.letter).", "On fader \($0.letter).") } ?? L("Sans fader pour le moment.", "Not on a fader for now.")).mText(13).foregroundStyle(p.txt2)
            LabelledBlock(label: L("Placer sur un fader", "Assign to a fader")) {
                HStack(spacing: 8) {
                    ForEach(FaderName.allCases, id: \.self) { fader in
                        assignButton(channel, fader)
                    }
                }
            }
        }
    }

    private func assignButton(_ channel: ChannelName, _ fader: FaderName) -> some View {
        let on = session.channel(of: fader) == channel
        let blocked = channel == .micMonitor
        return Button {
            session.perform(.setFader(fader, channel))
            state.selection = .fader(fader)
        } label: {
            VStack(spacing: 0) {
                Text(fader.letter).mText(18, .bold)
                Text(session.channel(of: fader).label).mText(11).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .foregroundStyle(on ? p.onAcc : p.txt)
            .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? p.acc : p.card2) }
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Color.clear : p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
        .disabled(blocked)
        .opacity(blocked ? 0.36 : 1)
        .help(blocked ? L("Mic Monitor ne se place pas sur un fader", "Mic Monitor can’t be assigned to a fader") : "")
        .accessibilityLabel("Fader \(fader.letter), \(session.channel(of: fader).label)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Vumètre du micro : lit le niveau mesuré, ou rien si le micro est coupé.
struct MicMeter: View {
    let session: AppSession
    var vertical = true

    var body: some View {
        LevelBar(
            level: session.micMuted ? 0 : session.micLevel, vertical: vertical,
            red: vertical ? 0.88 : 0.86, stripe: vertical ? 0.28 : 0.24)
            .accessibilityElement()
            .accessibilityValue(session.micMuted ? L("coupé", "muted") : L("\(Int((session.micLevel * 100).rounded())) %", "\(Int((session.micLevel * 100).rounded()))%"))
    }
}

/// Grand bouton d'essai des inspecteurs Cough et Bleep.
struct PressZoneButton: View {
    @Environment(\.palette) private var p
    let title: String
    var disabled = false
    var tip = ""
    let holdMilliseconds: Int?
    let onLong: () -> Void
    let onTap: () -> Void

    var body: some View {
        Text(title)
            .mText(15, .semibold)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 96)
            .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(p.card2) }
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(p.line, lineWidth: 1) }
            .overlay {
                PressZone(label: title, hint: tip, radius: 20, holdMilliseconds: holdMilliseconds, onLong: onLong, onTap: onTap)
            }
            .disabled(disabled)
            .opacity(disabled ? 0.5 : 1)
    }
}
