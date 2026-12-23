import GoXLRKit
import SwiftUI

/// Écran Micro : entrée, FetHead, retour, trajet du signal, puis gate, égaliseur et compresseur.
struct StudioMic: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p

    private var mic: MicSettings? { session.mixer?.micStatus }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                inputCard
                fetHeadCard
                monitorCard
            }
            .frame(height: 152)
            signalPath.frame(height: 36)
            HStack(spacing: 8) {
                gateCard
                equaliserCard
                compressorCard
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: 1032, height: 728, alignment: .topLeading)
    }

    // MARK: Entrée

    private var inputCard: some View {
        let type = mic?.micType ?? .dynamic
        let gain = session.level("gain.\(type.rawValue)", mic?.micGains[type] ?? 0)
        let phantom = type.hasPhantomPower
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                STitle(L("Entrée", "Input"))
                Spacer(minLength: 0)
                Circle().fill(phantom ? p.accent : p.lineStrong).frame(width: 7, height: 7)
                SCaption(phantom ? L("Alimentation fantôme 24 V active", "24 V phantom power on") : L("Alimentation fantôme coupée", "Phantom power off"))
            }
            Spacer(minLength: 0)
            SSegments {
                SSeg(label: "Dynamic", on: type == .dynamic, height: 40) { session.perform(.setMicrophoneType(.dynamic)) }
                SSeg(label: "Condenser 24 V", on: type == .condenser, height: 40) { session.perform(.setMicrophoneType(.condenser)) }
                SSeg(label: L("Jack 3,5 mm", "Jack 3.5 mm"), on: type == .jack, height: 40) { session.perform(.setMicrophoneType(.jack)) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Type de micro", "Mic type"))
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                SCaption("Gain")
                SSlider(
                    label: L("Gain du micro", "Mic gain"), value: gain, range: 0...Double(EngineRanges.microphoneGain.upperBound), height: 40,
                    valueText: SFmt.db(gain)
                ) { session.drag("gain.\(type.rawValue)", $0, .setMicrophoneGain(type, UInt16($0))) }
                Text(SFmt.db(gain)).font(.system(size: 20, weight: .light)).monospacedDigit().frame(width: 60, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 376, height: 152)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Entrée micro", "Mic input"))
    }

    private var fetHeadCard: some View {
        let done = mic?.micType == .condenser
        return VStack(alignment: .leading, spacing: 4) {
            STitle(L("Micro dynamique + préampli en ligne (FetHead)", "Dynamic mic + inline preamp (FetHead)"))
            Text(LK(
                "Le FetHead a besoin de l’alimentation fantôme, qui passe par le câble XLR. La GoXLR ne l’envoie (24 V) qu’en mode \(Text("Condenser").fontWeight(.semibold).foregroundStyle(p.ink)), à choisir même avec un micro dynamique : en mode Dynamic, le préampli reste muet.",
                "The FetHead needs phantom power, which travels through the XLR cable. The GoXLR only sends it (24 V) in \(Text("Condenser").fontWeight(.semibold).foregroundStyle(p.ink)) mode, to be picked even with a dynamic mic: in Dynamic mode, the preamp stays silent."
            ))
                .sFont(12)
                .lineSpacing(2)
                .foregroundStyle(p.ink2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if done {
                HStack(spacing: 6) {
                    SIcon(SGlyph.check, 15)
                    Text(L("Le mode Condenser est actif", "Condenser mode is on")).sFont(12, .semibold)
                }
                .foregroundStyle(p.okInk)
                .frame(height: 28)
            } else {
                PrimaryButton(title: L("Passer en Condenser", "Switch to Condenser"), height: 28) {
                    session.applyFetHead()
                    if session.isLive { state.say(L("Préréglage appliqué : Condenser, 24 V", "Preset applied: Condenser, 24 V")) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 152)
        .sCard(p, fill: p.tint)
    }

    private var monitorCard: some View {
        let monitored = session.mixer?.isRouted(.microphone, to: .headphones) ?? false
        let percent = session.percent(.micMonitor)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                STitle(L("Retour micro", "Mic Monitor"))
                Spacer(minLength: 0)
                SSwitch(label: L("M’entendre dans le casque", "Hear myself in the headphones"), on: monitored, hit: CGSize(width: 40, height: 24)) {
                    session.perform(.setRouter(.microphone, .headphones, !monitored))
                }
                .help(L("M’entendre dans le casque", "Hear myself in the headphones"))
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(SFmt.percent(percent)).font(.system(size: 28, weight: .light)).monospacedDigit()
                SCaption(monitored ? L("dans le casque", "in the headphones") : L("casque coupé", "headphones off"))
            }
            Spacer(minLength: 0)
            SSlider(
                label: L("Volume du retour micro", "Mic monitor volume"), value: percent.rounded(), range: 0...100, colour: ChannelName.micMonitor.studioColour,
                height: 40, valueText: SFmt.percent(percent)
            ) { session.setVolume(.micMonitor, percent: $0) }
            .opacity(monitored ? 1 : 0.45)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 232, height: 152)
        .sCard(p)
    }

    // MARK: Trajet du signal

    private var signalPath: some View {
        let signal = session.signalEstimate()
        let gateOn = mic?.noiseGate.enabled ?? false
        let gateDot = !gateOn ? p.lineStrong : signal.gateOpen ? p.ok : p.ink3
        return HStack(spacing: 0) {
            node(L("Micro", "Mic"), SFmt.db(signal.input), ChannelName.mic.studioColour)
            wire
            node(L("Gate", "Noise Gate"), "≈ " + SFmt.db(signal.afterGate), gateDot)
            wire
            node(L("Égaliseur", "Equalizer"), L("6 bandes", "6 bands"), p.accent)
            wire
            node(L("Compresseur", "Compressor"), "≈ " + SFmt.db(signal.afterCompressor), p.accent)
            wire
            node(L("Sortie", "Output"), "≈ " + SFmt.db(signal.output), p.ok)
        }
        .help(L("Le niveau d’entrée est mesuré ; la suite est calculée avec vos réglages.", "The input level is measured; the rest is computed from your settings."))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("Trajet du signal", "Signal path"))
    }

    private func node(_ name: String, _ value: String, _ dot: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(dot).frame(width: 8, height: 8)
            Text(name).sFont(12, .semibold)
            Text(value).sFont(12).foregroundStyle(p.ink2).frame(minWidth: 60, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background { Capsule().fill(p.surface).shadow(color: p.cardShadow, radius: 4, y: 2) }
        .overlay { Capsule().strokeBorder(p.cardRing, lineWidth: 1) }
        .fixedSize()
    }

    private var wire: some View {
        let p = p
        return Canvas { ctx, size in
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height / 2))
            line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            ctx.stroke(line, with: .color(p.lineStrong), style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
        }
        .frame(minWidth: 12, maxWidth: .infinity)
        .frame(height: 2)
        .accessibilityHidden(true)
    }

    // MARK: Gate

    private var gateCard: some View {
        let gate = mic?.noiseGate
        let on = gate?.enabled ?? false
        let threshold = session.level("gate.thr", gate?.threshold ?? 0)
        let attenuation = session.level("gate.att", gate?.attenuation ?? 0)
        let attack = session.level("gate.a", gate?.attack.index ?? 0)
        let release = session.level("gate.r", gate?.release.index ?? 0)
        let last = Double(GateTimes.count - 1)
        let signal = session.signalEstimate()
        let stateText = !on ? L("Désactivé", "Off") : signal.gateOpen ? L("Ouvert", "Open") : L("Fermé", "Closed")
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                STitle(L("1 · Gate", "1 · Noise Gate"))
                Spacer(minLength: 0)
                SCaption(stateText)
                SSwitch(label: L("Activer le gate", "Enable the noise gate"), on: on, hit: CGSize(width: 44, height: 32)) { session.perform(.setGateActive(!on)) }
            }
            .frame(height: 32)
            GateGraph(session: session, on: on, threshold: threshold, attenuation: attenuation, level: signal.input, after: signal.afterGate)
            VStack(spacing: 0) {
                SParam(
                    label: L("Seuil", "Threshold"), accessibilityLabel: L("Seuil du gate", "Gate threshold"), text: SFmt.db(threshold), value: threshold,
                    range: Double(EngineRanges.gateThreshold.lowerBound)...0
                ) { session.setGateThreshold($0) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Atténuation", "Attenuation"), accessibilityLabel: L("Atténuation du gate", "Gate attenuation"),
                    text: SFmt.percent(attenuation) + " · " + SFmt.db(AppSession.gateAttenuationDb(percent: attenuation)),
                    value: attenuation, range: 0...100
                ) { session.setGateAttenuation($0) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Attaque", "Attack"), accessibilityLabel: L("Attaque du gate", "Gate attack"),
                    text: SFmt.ms(GateTimes(uncheckedIndex: UInt8(attack)).milliseconds), value: attack, range: 0...last
                ) { session.drag("gate.a", $0, .setGateAttack(GateTimes(uncheckedIndex: UInt8($0)))) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Relâchement", "Release"), accessibilityLabel: L("Relâchement du gate", "Gate release"),
                    text: SFmt.ms(GateTimes(uncheckedIndex: UInt8(release)).milliseconds), value: release, range: 0...last
                ) { session.drag("gate.r", $0, .setGateRelease(GateTimes(uncheckedIndex: UInt8($0)))) }
            }
            .frame(maxHeight: .infinity)
            .opacity(on ? 1 : 0.5)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 288)
        .frame(maxHeight: .infinity)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Gate", "Noise Gate"))
    }

    // MARK: Égaliseur

    private var equaliserCard: some View {
        let band = state.eqBand
        let gain = session.eqGain(band)
        let frequency = session.eqFrequency(band)
        let range = band.frequencyRange
        let ratio = range.upperBound / range.lowerBound
        let position = (log(max(frequency, range.lowerBound) / range.lowerBound) / log(ratio) * 1000).rounded()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                STitle(L("2 · Égaliseur", "2 · Equalizer"))
                Spacer(minLength: 0)
                SCaption(L("Tirez les points", "Drag the points"))
                SoftButton(title: L("À plat", "Flatten"), height: 28, radius: 8, padding: 10) {
                    session.flattenEqualiser()
                    if session.isLive { state.say(L("Égaliseur à plat", "Equalizer flattened")) }
                }
            }
            .frame(height: 32)
            StudioEqGraph(session: session, state: state)
            HStack(spacing: 4) {
                ForEach(Array(MiniEqFrequencies.allCases.enumerated()), id: \.element) { index, item in
                    bandButton(index, item)
                }
            }
            Spacer(minLength: 0)
            SParam(
                label: L("Gain de la bande \(band.label)", "Gain of the \(band.label) band"), text: SFmt.signed(gain), value: gain,
                range: Double(EngineRanges.equaliserGain.lowerBound)...Double(EngineRanges.equaliserGain.upperBound)
            ) { session.setEqGain(band, $0) }
            SParam(
                label: L("Fréquence", "Frequency"), accessibilityLabel: L("Fréquence de la bande \(band.label)", "Frequency of the \(band.label) band"), text: SFmt.hz(frequency), value: position,
                range: 0...1000
            ) { session.setEqFrequency(band, range.lowerBound * pow(ratio, $0 / 1000)) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 444)
        .frame(maxHeight: .infinity)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Égaliseur", "Equalizer"))
    }

    private func bandButton(_ index: Int, _ band: MiniEqFrequencies) -> some View {
        let on = state.eqBand == band
        let gain = SFmt.signed(session.eqGain(band))
        let frequency = SFmt.hz(session.eqFrequency(band))
        return Button {
            state.eqBand = band
        } label: {
            VStack(spacing: 1) {
                Text(band.label).sFont(11).foregroundStyle(p.ink2)
                Text(gain).sFont(13, .semibold).lineLimit(1)
                Text(frequency).sFont(10).foregroundStyle(p.ink2).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? p.raised : .clear) }
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 1).fill(on ? p.accent : .clear).frame(height: 2).padding(.horizontal, 14)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(L("Bande \(index + 1), \(band.label) : \(gain) à \(frequency)", "Band \(index + 1), \(band.label): \(gain) at \(frequency)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Compresseur et dé-esseur

    private var compressorCard: some View {
        let comp = mic?.compressor
        let threshold = session.level("comp.thr", comp?.threshold ?? 0)
        let ratio = session.level("comp.ratio", comp?.ratio.index ?? 0)
        let attack = session.level("comp.a", comp?.attack.index ?? 0)
        let release = session.level("comp.r", comp?.release.index ?? 0)
        let makeup = session.level("comp.mk", comp?.makeupGain ?? 0)
        let deess = session.level("deess", session.mixer?.levels.deess ?? 0)
        let ratioValue = CompressorRatio(uncheckedIndex: UInt8(ratio)).ratio
        let signal = session.signalEstimate()
        let makeupRange = EngineRanges.compressorMakeupGain
        return VStack(alignment: .leading, spacing: 8) {
            STitle(L("3 · Compresseur", "3 · Compressor")).frame(height: 32)
            CompressorGraph(session: session, threshold: threshold, ratio: ratioValue, makeup: makeup, level: signal.afterGate)
                .frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                SCaption(L("Réduction", "Reduction"))
                GeometryReader { geo in
                    Capsule().fill(p.well)
                    Capsule().fill(Color(hex: "EEA93A"))
                        .frame(width: geo.size.width * max(0, min(1, signal.reduction / 18)))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(height: 6)
                Text(signal.reduction < 0.5 ? SFmt.db(0) : "≈ " + SFmt.db(-signal.reduction)).sFont(11).frame(width: 52, alignment: .trailing)
            }
            .frame(height: 16)
            .help(L("Calculée avec vos réglages à partir du niveau mesuré.", "Computed from your settings and the measured level."))
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                SParam(
                    label: L("Seuil", "Threshold"), accessibilityLabel: L("Seuil du compresseur", "Compressor threshold"), text: SFmt.db(threshold), value: threshold,
                    range: Double(EngineRanges.compressorThreshold.lowerBound)...0, sliderHeight: 20
                ) { session.setCompressorThreshold($0) }
                Spacer(minLength: 0)
                SParam(
                    label: "Ratio", accessibilityLabel: L("Ratio du compresseur", "Compressor ratio"), text: SFmt.ratio(ratioValue), value: ratio,
                    range: 0...Double(CompressorRatio.count - 1), sliderHeight: 20
                ) { session.setCompressorRatio(index: $0) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Attaque", "Attack"), accessibilityLabel: L("Attaque du compresseur", "Compressor attack"),
                    text: SFmt.ms(CompressorAttackTime(uncheckedIndex: UInt8(attack)).milliseconds), value: attack,
                    range: 0...Double(CompressorAttackTime.count - 1), sliderHeight: 20
                ) { session.drag("comp.a", $0, .setCompressorAttack(CompressorAttackTime(uncheckedIndex: UInt8($0)))) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Relâchement", "Release"), accessibilityLabel: L("Relâchement du compresseur", "Compressor release"),
                    text: SFmt.ms(CompressorReleaseTime(uncheckedIndex: UInt8(release)).milliseconds), value: release,
                    range: 0...Double(CompressorReleaseTime.count - 1), sliderHeight: 20
                ) { session.drag("comp.r", $0, .setCompressorReleaseTime(CompressorReleaseTime(uncheckedIndex: UInt8($0)))) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Gain de sortie", "Makeup gain"), accessibilityLabel: L("Gain de sortie du compresseur", "Compressor makeup gain"), text: SFmt.signed(makeup), value: makeup,
                    range: Double(makeupRange.lowerBound)...Double(makeupRange.upperBound), sliderHeight: 20
                ) { session.drag("comp.mk", $0, .setCompressorMakeupGain(Int8($0))) }
                Spacer(minLength: 0)
                SParam(
                    label: L("Dé-esseur", "De-esser"), text: SFmt.percent(deess), value: deess, range: 0...100, sliderHeight: 20
                ) { session.drag("deess", $0, .setDeeser(UInt8($0))) }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Compresseur et dé-esseur", "Compressor and de-esser"))
    }
}

// MARK: - Graphes

/// Dessin commun des graphes : grille, poignée, légendes.
enum GraphDraw {
    static func grid(_ ctx: inout GraphicsContext, _ size: CGSize, columns: Int, rows: Int, colour: Color) {
        var lines = Path()
        for i in 1..<columns {
            let x = size.width * Double(i) / Double(columns)
            lines.move(to: CGPoint(x: x, y: 0)); lines.addLine(to: CGPoint(x: x, y: size.height))
        }
        for i in 1..<rows {
            let y = size.height * Double(i) / Double(rows)
            lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y))
        }
        ctx.stroke(lines, with: .color(colour), lineWidth: 1)
    }

    static func handle(_ ctx: inout GraphicsContext, _ point: CGPoint, fill: Color, stroke: Color) {
        let dot = Path(ellipseIn: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14))
        ctx.fill(dot, with: .color(fill))
        ctx.stroke(dot, with: .color(stroke), lineWidth: 2.5)
    }

    static func axes(_ ctx: inout GraphicsContext, _ size: CGSize, colour: Color) {
        ctx.draw(Text(L("Sortie", "Output")).font(.system(size: 10)).foregroundStyle(colour), at: CGPoint(x: 6, y: 5), anchor: .topLeading)
        ctx.draw(
            Text(L("Entrée", "Input")).font(.system(size: 10)).foregroundStyle(colour), at: CGPoint(x: size.width - 6, y: size.height - 5),
            anchor: .bottomTrailing)
    }

    static func area(under path: Path, _ size: CGSize) -> Path {
        var area = path
        area.addLine(to: CGPoint(x: size.width, y: size.height))
        area.addLine(to: CGPoint(x: 0, y: size.height))
        area.closeSubpath()
        return area
    }
}

/// Courbe de transfert du gate, de −80 à 0 dB. Deux poignées : le seuil (à l'horizontale) et
/// l'atténuation (à la verticale).
struct GateGraph: View {
    let session: AppSession
    let on: Bool
    let threshold: Double
    let attenuation: Double
    /// Niveau mesuré du micro, et niveau calculé après le gate.
    let level: Double
    let after: Double

    @Environment(\.studio) private var p
    @Environment(\.isEnabled) private var enabled
    @State private var dragged: Handle?

    private enum Handle { case threshold, attenuation }

    nonisolated static let size = CGSize(width: 260, height: 256)

    private nonisolated static func gx(_ v: Double) -> Double { (v + 80) / 80 * size.width }
    private nonisolated static func gy(_ v: Double) -> Double { size.height - (max(-80, min(0, v)) + 80) / 80 * size.height }

    private var drop: Double { AppSession.gateAttenuationDb(percent: attenuation) }
    /// Abscisse (en dB) de la poignée d'atténuation.
    private var attenuationAt: Double { max((-80 + threshold) / 2, threshold - 9) }
    private var thresholdPoint: CGPoint { CGPoint(x: Self.gx(threshold), y: Self.gy(threshold)) }
    private var attenuationPoint: CGPoint { CGPoint(x: Self.gx(attenuationAt), y: Self.gy(attenuationAt + drop)) }

    var body: some View {
        let p = p
        let drop = drop
        Canvas { ctx, size in
            GraphDraw.grid(&ctx, size, columns: 4, rows: 4, colour: p.line)
            let knee = max(-80, min(threshold, -80 - drop))
            var curve = Path()
            curve.move(to: CGPoint(x: Self.gx(-80), y: Self.gy(-80)))
            curve.addLine(to: CGPoint(x: Self.gx(knee), y: Self.gy(-80)))
            curve.addLine(to: CGPoint(x: Self.gx(threshold), y: Self.gy(threshold + drop)))
            curve.addLine(to: CGPoint(x: Self.gx(threshold), y: Self.gy(threshold)))
            curve.addLine(to: CGPoint(x: Self.gx(0), y: Self.gy(0)))
            var faded = ctx
            faded.opacity = on ? 1 : 0.35
            faded.fill(GraphDraw.area(under: curve, size), with: .color(p.accent.opacity(0.12)))
            faded.stroke(curve, with: .color(p.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            let live = CGPoint(x: Self.gx(max(-80, min(0, level))), y: Self.gy(on ? after : level))
            ctx.fill(Path(ellipseIn: CGRect(x: live.x - 4, y: live.y - 4, width: 8, height: 8)), with: .color(p.ink))
            GraphDraw.axes(&ctx, size, colour: p.ink3)
            GraphDraw.handle(&ctx, thresholdPoint, fill: p.surface, stroke: p.accent)
            GraphDraw.handle(&ctx, attenuationPoint, fill: p.surface, stroke: p.ink2)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.graph) }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard enabled else { return }
                    let point = gesture.location
                    if dragged == nil {
                        let a = hypot(thresholdPoint.x - point.x, thresholdPoint.y - point.y)
                        let b = hypot(attenuationPoint.x - point.x, attenuationPoint.y - point.y)
                        dragged = a <= b ? .threshold : .attenuation
                    }
                    switch dragged {
                    case .threshold:
                        session.setGateThreshold(point.x / Self.size.width * 80 - 80)
                    case .attenuation:
                        let want = (Self.size.height - point.y) / Self.size.height * 80 - 80 - attenuationAt
                        let table = AppSession.gateAttenuationTable
                        let best = table.indices.min { abs(table[$0] - want) < abs(table[$1] - want) } ?? 0
                        let percent = AppSession.gateAttenuationPercent(tableIndex: best)
                        if percent != attenuation { session.setGateAttenuation(percent) }
                    case nil: break
                    }
                }
                .onEnded { _ in dragged = nil })
        .accessibilityElement()
        .accessibilityLabel(L("Courbe du gate, poignées à glisser", "Gate curve, draggable handles"))
        .accessibilityHint(L("Le seuil et l’atténuation se règlent aussi avec les curseurs situés dessous.", "Threshold and attenuation can also be set with the sliders below."))
    }
}

/// Courbe de transfert du compresseur, de −60 à 0 dB (sortie jusqu'à +6). Deux poignées : le
/// seuil (à l'horizontale) et le ratio (à la verticale).
struct CompressorGraph: View {
    let session: AppSession
    let threshold: Double
    let ratio: Double
    let makeup: Double
    /// Niveau calculé à l'entrée du compresseur.
    let level: Double

    @Environment(\.studio) private var p
    @Environment(\.isEnabled) private var enabled
    @State private var dragged: Handle?

    private enum Handle { case threshold, ratio }

    nonisolated static let size = CGSize(width: 244, height: 220)

    private nonisolated static func cx(_ v: Double) -> Double { (v + 60) / 60 * size.width }
    private nonisolated static func cy(_ v: Double) -> Double { size.height - (max(-60, min(6, v)) + 60) / 66 * size.height }

    private func curve(_ v: Double) -> Double { (v > threshold ? threshold + (v - threshold) / ratio : v) + makeup }
    private var thresholdPoint: CGPoint { CGPoint(x: Self.cx(threshold), y: Self.cy(curve(threshold))) }
    private var ratioPoint: CGPoint { CGPoint(x: Self.cx(0) - 9, y: Self.cy(curve(-2.2))) }

    var body: some View {
        let p = p
        Canvas { ctx, size in
            GraphDraw.grid(&ctx, size, columns: 4, rows: 4, colour: p.line)
            var unity = Path()
            unity.move(to: CGPoint(x: Self.cx(-60), y: Self.cy(-60)))
            unity.addLine(to: CGPoint(x: Self.cx(0), y: Self.cy(0)))
            ctx.stroke(unity, with: .color(p.lineStrong), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            var line = Path()
            line.move(to: CGPoint(x: Self.cx(-60), y: Self.cy(curve(-60))))
            line.addLine(to: CGPoint(x: Self.cx(threshold), y: Self.cy(curve(threshold))))
            line.addLine(to: CGPoint(x: Self.cx(0), y: Self.cy(curve(0))))
            ctx.fill(GraphDraw.area(under: line, size), with: .color(p.accent.opacity(0.12)))
            ctx.stroke(line, with: .color(p.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            let input = max(-60, min(0, level))
            let live = CGPoint(x: Self.cx(input), y: Self.cy(curve(input)))
            ctx.fill(Path(ellipseIn: CGRect(x: live.x - 4, y: live.y - 4, width: 8, height: 8)), with: .color(p.ink))
            GraphDraw.axes(&ctx, size, colour: p.ink3)
            GraphDraw.handle(&ctx, thresholdPoint, fill: p.surface, stroke: p.accent)
            GraphDraw.handle(&ctx, ratioPoint, fill: p.surface, stroke: p.ink2)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.graph) }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard enabled else { return }
                    let point = gesture.location
                    if dragged == nil {
                        let a = hypot(thresholdPoint.x - point.x, thresholdPoint.y - point.y)
                        let b = hypot(ratioPoint.x - point.x, ratioPoint.y - point.y)
                        dragged = a <= b ? .threshold : .ratio
                    }
                    switch dragged {
                    case .threshold:
                        session.setCompressorThreshold(point.x / Self.size.width * 60 - 60)
                    case .ratio:
                        let want = (Self.size.height - point.y) / Self.size.height * 66 - 60 - makeup
                        let table = CompressorRatio.table
                        func at(_ r: Double) -> Double { threshold + (-2.2 - threshold) / r }
                        let best = table.indices.min { abs(at(table[$0]) - want) < abs(at(table[$1]) - want) } ?? 0
                        if table[best] != ratio { session.setCompressorRatio(index: Double(best)) }
                    case nil: break
                    }
                }
                .onEnded { _ in dragged = nil })
        .accessibilityElement()
        .accessibilityLabel(L("Courbe du compresseur, poignées à glisser", "Compressor curve, draggable handles"))
        .accessibilityHint(L("Le seuil et le ratio se règlent aussi avec les curseurs situés dessous.", "Threshold and ratio can also be set with the sliders below."))
    }
}

/// Courbe de l'égaliseur : six points numérotés à glisser (fréquence en abscisse, gain en ordonnée).
struct StudioEqGraph: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p
    @Environment(\.isEnabled) private var enabled
    @State private var dragged: MiniEqFrequencies?

    nonisolated static let size = CGSize(width: 416, height: 280)

    private nonisolated static func fx(_ hertz: Double) -> Double { log10(hertz / 20) / 3 * size.width }
    private nonisolated static func ey(_ gain: Double) -> Double { size.height / 2 - gain / 12 * (size.height / 2) }

    var body: some View {
        let p = p
        let all = MiniEqFrequencies.allCases
        let bands = all.map { (f: session.eqFrequency($0), g: session.eqGain($0)) }
        let selected = all.firstIndex(of: state.eqBand) ?? 0
        Canvas { ctx, size in
            let half = size.height / 2
            let range = state.eqBand.frequencyRange
            let zone = CGRect(x: Self.fx(range.lowerBound), y: 0, width: Self.fx(range.upperBound) - Self.fx(range.lowerBound), height: size.height)
            ctx.fill(Path(zone), with: .color(p.accent.opacity(0.07)))

            var grid = Path()
            for hertz in [50.0, 100, 200, 500, 1000, 2000, 5000, 10000] {
                grid.move(to: CGPoint(x: Self.fx(hertz), y: 0)); grid.addLine(to: CGPoint(x: Self.fx(hertz), y: size.height))
            }
            for gain in [9.0, 6, 3, -3, -6, -9] {
                grid.move(to: CGPoint(x: 0, y: Self.ey(gain))); grid.addLine(to: CGPoint(x: size.width, y: Self.ey(gain)))
            }
            ctx.stroke(grid, with: .color(p.line), lineWidth: 1)
            var zero = Path()
            zero.move(to: CGPoint(x: 0, y: half)); zero.addLine(to: CGPoint(x: size.width, y: half))
            ctx.stroke(zero, with: .color(p.lineStrong), lineWidth: 1)
            for (hertz, label) in [(100.0, "100"), (1000, "1 k"), (10000, "10 k")] {
                ctx.draw(
                    Text(label).font(.system(size: 10)).foregroundStyle(p.ink3), at: CGPoint(x: Self.fx(hertz) + 4, y: size.height - 3),
                    anchor: .bottomLeading)
            }
            for (gain, label) in [(9.0, "+9"), (0, "0"), (-9, "−9")] {
                ctx.draw(
                    Text(label).font(.system(size: 10)).foregroundStyle(p.ink3), at: CGPoint(x: 4, y: Self.ey(gain) - 2),
                    anchor: .bottomLeading)
            }

            func response(_ hertz: Double, only: Int?) -> Double {
                var sum = 0.0
                for (i, band) in bands.enumerated() where only == nil || only == i {
                    let d = log2(hertz / band.f) / 1.05
                    sum += band.g * exp(-d * d)
                }
                return max(-12, min(12, sum))
            }
            func trace(only: Int?) -> Path {
                var path = Path()
                var x = 0.0
                while x <= size.width {
                    let point = CGPoint(x: x, y: Self.ey(response(20 * pow(10, 3 * x / size.width), only: only)))
                    if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    x += 4
                }
                return path
            }
            func closed(_ path: Path) -> Path {
                var area = path
                area.addLine(to: CGPoint(x: size.width, y: half))
                area.addLine(to: CGPoint(x: 0, y: half))
                area.closeSubpath()
                return area
            }
            let line = trace(only: nil)
            ctx.fill(closed(trace(only: selected)), with: .color(p.accent.opacity(0.14)))
            ctx.fill(closed(line), with: .color(p.accent.opacity(0.10)))
            ctx.stroke(line, with: .color(p.accent), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))

            for (i, band) in bands.enumerated() {
                let on = i == selected
                let radius = on ? 9.0 : 7.0
                let centre = CGPoint(x: Self.fx(band.f), y: Self.ey(band.g))
                let dot = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
                ctx.fill(dot, with: .color(on ? p.accent : p.surface))
                ctx.stroke(dot, with: .color(p.accent), lineWidth: 2)
                ctx.draw(Text("\(i + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(on ? p.onAccent : p.ink), at: centre)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.graph) }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard enabled else { return }
                    let point = gesture.location
                    if dragged == nil {
                        dragged = all.min { distance($0, point) < distance($1, point) }
                        if let dragged { state.eqBand = dragged }
                    }
                    guard let band = dragged else { return }
                    let x = max(0, min(Self.size.width, point.x))
                    session.setEqFrequency(band, 20 * pow(10, 3 * x / Self.size.width))
                    session.setEqGain(band, (Self.size.height / 2 - point.y) / (Self.size.height / 2) * 12)
                }
                .onEnded { _ in dragged = nil })
        .accessibilityElement()
        .accessibilityLabel(L("Courbe d’égaliseur, points à glisser", "Equalizer curve, draggable points"))
        .accessibilityHint(L("Les six bandes se règlent aussi avec les boutons et les curseurs situés dessous.", "The six bands can also be set with the buttons and sliders below."))
    }

    private func distance(_ band: MiniEqFrequencies, _ point: CGPoint) -> Double {
        hypot(Self.fx(session.eqFrequency(band)) - point.x, Self.ey(session.eqGain(band)) - point.y)
    }
}
