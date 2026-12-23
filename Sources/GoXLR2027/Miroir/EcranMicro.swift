import GoXLRKit
import SwiftUI

struct MicScreen: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p

    var body: some View {
        ZStack(alignment: .topLeading) {
            inputCard
            equaliserCard
            gateCard
            compressorCard
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    private var mic: MicSettings? { session.mixer?.micStatus }

    // MARK: Entrée

    private var inputCard: some View {
        let type = mic?.micType ?? .dynamic
        let gain = session.level("gain.\(type.rawValue)", mic?.micGains[type] ?? 0)
        let monitored = session.mixer?.isRouted(.microphone, to: .headphones) ?? false
        let muted = session.micMuted
        let monitor = session.percent(.micMonitor)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                typeButton(.dynamic, "Dynamic", "XLR", type)
                typeButton(.condenser, "Condenser", "XLR + 24 V", type)
                typeButton(.jack, "Jack", L("3,5 mm", "3.5 mm"), type)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Circle().fill(type.hasPhantomPower ? Color(hex: "FF9F0A") : p.track).frame(width: 8, height: 8)
                Text(type.hasPhantomPower ? L("Alimentation fantôme 24 V active", "24 V phantom power on") : L("Alimentation fantôme coupée", "Phantom power off"))
                    .mText(12).foregroundStyle(p.txt2)
            }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                HStack {
                    SectionLabel("Gain")
                    Spacer()
                    Text("\(Int(gain)) dB").mText(13, .semibold)
                }
                MSlider(
                    label: L("Gain du micro", "Mic gain"), value: gain, range: 0...Double(EngineRanges.microphoneGain.upperBound), valueText: "\(Int(gain)) dB"
                ) {
                    session.drag("gain.\(type.rawValue)", $0, .setMicrophoneGain(type, UInt16($0)))
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                HStack {
                    SectionLabel(L("Niveau", "Level"))
                    Spacer()
                    Text(muted ? L("Coupé", "Muted") : L("En direct", "Live")).mText(12, .semibold).foregroundStyle(muted ? p.danger : p.txt)
                }
                .padding(.bottom, 4)
                MicMeter(session: session, vertical: false)
                    .frame(height: 12)
                    .accessibilityLabel(L("Niveau du micro en direct", "Live mic level"))
                GeometryReader { geo in
                    Text(L("Bon", "Good")).mText(11).foregroundStyle(p.txt2).offset(x: geo.size.width * 0.58)
                    Text(L("Trop fort", "Too loud")).mText(11).foregroundStyle(p.txt2).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(height: 16)
                .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                HStack {
                    Text(L("M’entendre dans le casque", "Hear myself in the headphones")).mText(13, .semibold)
                    Spacer()
                    MSwitch(label: L("M’entendre dans le casque", "Hear myself in the headphones"), on: monitored) {
                        session.perform(.setRouter(.microphone, .headphones, !monitored))
                    }
                }
                HStack(spacing: 8) {
                    MSlider(
                        label: L("Volume du retour micro", "Mic monitor volume"), value: monitor.rounded(), range: 0...100,
                        valueText: session.percentText(.micMonitor)
                    ) {
                        session.setVolume(.micMonitor, percent: $0)
                    }
                    Text(session.percentText(.micMonitor)).mText(13).frame(width: 44, alignment: .trailing)
                }
                .opacity(monitored ? 1 : 0.4)
            }
            Spacer(minLength: 0)
            Button {
                state.sheet = .fethead
            } label: {
                Text(L("Micro dynamique + préampli (FetHead)", "Dynamic mic + preamp (FetHead)"))
                    .mText(13, .semibold)
                    .foregroundStyle(p.accTxt)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(p.accTxt, lineWidth: 1) }
            }
            .buttonStyle(PressStyle())
        }
        .panel(16, 360, 360, 368, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Entrée micro", "Mic input"))
    }

    private func typeButton(_ type: MicrophoneType, _ title: String, _ sub: String, _ current: MicrophoneType) -> some View {
        let on = type == current
        return Button {
            session.perform(.setMicrophoneType(type))
        } label: {
            VStack(spacing: 0) {
                Text(title).mText(13, .semibold)
                Text(sub).mText(11)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .foregroundStyle(on ? p.onAcc : p.txt)
            .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? p.acc : p.card2) }
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.clear : p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(title), \(sub)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Égaliseur

    private var equaliserCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(Text(L("Égaliseur", "Equalizer"))) \(Text("· \(session.mixer?.micProfileName ?? "")").fontWeight(.regular).foregroundStyle(p.txt2))")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    session.flattenEqualiser()
                } label: {
                    Text(L("Mettre à plat", "Flatten"))
                        .mText(12, .semibold)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background { Capsule().fill(p.card2) }
                        .overlay { Capsule().strokeBorder(p.line, lineWidth: 1) }
                }
                .buttonStyle(PressStyle())
            }
            .frame(height: 28)
            .padding(.bottom, 8)
            EqualiserGraph(session: session)
                .frame(width: 840, height: 200)
            HStack(alignment: .top, spacing: 12) {
                ForEach(MiniEqFrequencies.allCases, id: \.self) { band in
                    bandColumn(band)
                }
            }
            .padding(.top, 12)
        }
        .panel(392, 16, 872, 384, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Égaliseur", "Equalizer"))
    }

    private func bandColumn(_ band: MiniEqFrequencies) -> some View {
        let gain = session.eqGain(band)
        let frequency = session.eqFrequency(band)
        let range = band.frequencyRange
        let ratio = range.upperBound / range.lowerBound
        let position = (log(max(frequency, range.lowerBound) / range.lowerBound) / log(ratio) * 1000).rounded()
        return VStack(spacing: 4) {
            HStack {
                Text(band.label).mText(12, .semibold)
                Spacer(minLength: 2)
                Text(Fmt.hz(frequency)).mText(12).foregroundStyle(p.txt2).lineLimit(1)
            }
            HStack(spacing: 0) {
                stepButton("−", L("Baisser la bande \(band.label)", "Lower the \(band.label) band")) { session.setEqGain(band, gain - 1) }
                Spacer(minLength: 0)
                Text(Fmt.db(gain)).mText(13, .semibold)
                Spacer(minLength: 0)
                stepButton("+", L("Monter la bande \(band.label)", "Raise the \(band.label) band")) { session.setEqGain(band, gain + 1) }
            }
            .frame(height: 32)
            .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.card2) }
            MSlider(label: L("Fréquence de la bande \(band.label)", "Frequency of the \(band.label) band"), value: position, range: 0...1000, valueText: Fmt.hz(frequency)) {
                session.setEqFrequency(band, range.lowerBound * pow(ratio, $0 / 1000))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(_ sign: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(sign).font(.system(size: 18)).frame(width: 32, height: 32)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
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
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L("Gate", "Noise Gate")).mText(15, .semibold)
                Spacer()
                MSwitch(label: L("Activer le gate", "Enable the noise gate"), on: on) { session.perform(.setGateActive(!on)) }
            }
            .frame(height: 28)
            .padding(.bottom, 8)
            HStack(alignment: .top, spacing: 20) {
                TransferCurve(path: gatePath(on: on, threshold: threshold, attenuation: attenuation), thresholdX: (threshold + 60) * 2)
                VStack(spacing: 10) {
                    SliderRow(
                        label: L("Seuil", "Threshold"), accessibilityLabel: L("Seuil du gate", "Gate threshold"), text: Fmt.db(threshold), value: threshold,
                        range: Double(EngineRanges.gateThreshold.lowerBound)...0
                    ) { session.drag("gate.thr", $0, .setGateThreshold(Int8($0))) }
                    SliderRow(
                        label: L("Atténuation", "Attenuation"), accessibilityLabel: L("Atténuation du gate", "Gate attenuation"), text: L("\(Int(attenuation)) %", "\(Int(attenuation))%"), value: attenuation,
                        range: 0...100
                    ) { session.drag("gate.att", $0, .setGateAttenuation(UInt8($0))) }
                    SliderRow(
                        label: L("Attaque", "Attack"), accessibilityLabel: L("Attaque du gate", "Gate attack"), text: Fmt.ms(GateTimes(uncheckedIndex: UInt8(attack)).milliseconds),
                        value: attack, range: 0...last
                    ) { session.drag("gate.a", $0, .setGateAttack(GateTimes(uncheckedIndex: UInt8($0)))) }
                    SliderRow(
                        label: L("Relâchement", "Release"), accessibilityLabel: L("Relâchement du gate", "Gate release"),
                        text: Fmt.ms(GateTimes(uncheckedIndex: UInt8(release)).milliseconds), value: release, range: 0...last
                    ) { session.drag("gate.r", $0, .setGateRelease(GateTimes(uncheckedIndex: UInt8($0)))) }
                }
            }
            .opacity(on ? 1 : 0.4)
        }
        .panel(392, 416, 428, 312, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Gate", "Noise Gate"))
    }

    /// Courbe de transfert du gate, de −60 à 0 dB dans un carré de 120.
    private func gatePath(on: Bool, threshold: Double, attenuation: Double) -> Path {
        func tx(_ d: Double) -> Double { (d + 60) * 2 }
        func ty(_ d: Double) -> Double { 120 - (max(-60, min(0, d)) + 60) * 2 }
        var path = Path()
        guard on else {
            path.move(to: CGPoint(x: 0, y: 120))
            path.addLine(to: CGPoint(x: 120, y: 0))
            return path
        }
        let drop = attenuation * 0.4
        let foot = min(threshold, -60 + drop)
        path.move(to: CGPoint(x: tx(-60), y: ty(-60)))
        path.addLine(to: CGPoint(x: tx(foot), y: ty(-60)))
        path.addLine(to: CGPoint(x: tx(threshold), y: ty(threshold - drop)))
        path.addLine(to: CGPoint(x: tx(threshold), y: ty(threshold)))
        path.addLine(to: CGPoint(x: tx(0), y: ty(0)))
        return path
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
        return VStack(alignment: .leading, spacing: 0) {
            Text(L("Compresseur", "Compressor")).mText(15, .semibold)
                .frame(height: 28)
                .padding(.bottom, 4)
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 14) {
                    TransferCurve(
                        path: compressorPath(threshold: threshold, ratio: ratioValue, makeup: makeup), thresholdX: (threshold + 60) * 2)
                    SliderRow(
                        label: L("Dé-esseur", "De-esser"), accessibilityLabel: L("Dé-esseur", "De-esser"), text: L("\(Int(deess)) %", "\(Int(deess))%"), value: deess, range: 0...100
                    ) { session.drag("deess", $0, .setDeeser(UInt8($0))) }
                }
                .frame(width: 132)
                VStack(spacing: 4) {
                    SliderRow(
                        label: L("Seuil", "Threshold"), accessibilityLabel: L("Seuil du compresseur", "Compressor threshold"), text: Fmt.db(threshold), value: threshold,
                        range: Double(EngineRanges.compressorThreshold.lowerBound)...0
                    ) { session.drag("comp.thr", $0, .setCompressorThreshold(Int8($0))) }
                    SliderRow(
                        label: "Ratio", accessibilityLabel: L("Ratio du compresseur", "Compressor ratio"), text: Fmt.fr(ratioValue) + L(" : 1", ":1"), value: ratio,
                        range: 0...Double(CompressorRatio.count - 1)
                    ) { session.drag("comp.ratio", $0, .setCompressorRatio(CompressorRatio(uncheckedIndex: UInt8($0)))) }
                    SliderRow(
                        label: L("Attaque", "Attack"), accessibilityLabel: L("Attaque du compresseur", "Compressor attack"),
                        text: Fmt.ms(CompressorAttackTime(uncheckedIndex: UInt8(attack)).milliseconds), value: attack,
                        range: 0...Double(CompressorAttackTime.count - 1)
                    ) { session.drag("comp.a", $0, .setCompressorAttack(CompressorAttackTime(uncheckedIndex: UInt8($0)))) }
                    SliderRow(
                        label: L("Relâchement", "Release"), accessibilityLabel: L("Relâchement du compresseur", "Compressor release"),
                        text: Fmt.ms(CompressorReleaseTime(uncheckedIndex: UInt8(release)).milliseconds), value: release,
                        range: 0...Double(CompressorReleaseTime.count - 1)
                    ) { session.drag("comp.r", $0, .setCompressorReleaseTime(CompressorReleaseTime(uncheckedIndex: UInt8($0)))) }
                    SliderRow(
                        label: L("Gain de sortie", "Makeup gain"), accessibilityLabel: L("Gain de sortie du compresseur", "Compressor makeup gain"), text: Fmt.db(makeup), value: makeup,
                        range: Double(EngineRanges.compressorMakeupGain.lowerBound)...Double(EngineRanges.compressorMakeupGain.upperBound)
                    ) { session.drag("comp.mk", $0, .setCompressorMakeupGain(Int8($0))) }
                }
            }
        }
        .panel(836, 416, 428, 312, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Compresseur", "Compressor"))
    }

    private func compressorPath(threshold: Double, ratio: Double, makeup: Double) -> Path {
        var path = Path()
        var d = -60.0
        while d <= 0 {
            let out = (d <= threshold ? d : threshold + (d - threshold) / ratio) + makeup
            let point = CGPoint(x: (d + 60) * 2, y: 120 - (max(-60, min(0, out)) + 60) * 2)
            if d == -60 { path.move(to: point) } else { path.addLine(to: point) }
            d += 2
        }
        return path
    }
}

/// Petit graphe « entrée → sortie » des cartes Gate et Compresseur (carré de 132 points).
struct TransferCurve: View {
    @Environment(\.palette) private var p
    let path: Path
    let thresholdX: Double

    var body: some View {
        Canvas { ctx, _ in
            ctx.translateBy(x: 6, y: 6)
            var diagonal = Path()
            diagonal.move(to: CGPoint(x: 0, y: 120))
            diagonal.addLine(to: CGPoint(x: 120, y: 0))
            ctx.stroke(diagonal, with: .color(p.line2), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            var bar = Path()
            bar.move(to: CGPoint(x: thresholdX, y: 0))
            bar.addLine(to: CGPoint(x: thresholdX, y: 120))
            ctx.stroke(bar, with: .color(p.line2), lineWidth: 1)
            ctx.stroke(path, with: .color(p.accTxt), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 132, height: 132)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.card2) }
        .accessibilityHidden(true)
    }
}

/// Courbe de l'égaliseur, avec ses six points à glisser (fréquence en abscisse, gain en ordonnée).
struct EqualiserGraph: View {
    let session: AppSession

    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @State private var dragged: MiniEqFrequencies?

    private static let width = 840.0, height = 200.0

    private static func x(_ hertz: Double) -> Double { log10(hertz / 20) / 3 * width }
    private static func y(_ gain: Double) -> Double { 100 - gain * 9 }

    var body: some View {
        let bands = MiniEqFrequencies.allCases.map { (f: session.eqFrequency($0), g: session.eqGain($0)) }
        Canvas { ctx, _ in
            var grid = Path()
            for y in [19.0, 55, 145, 181] {
                grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: Self.width, y: y))
            }
            for x in [165.0, 279, 392, 476, 560, 673, 756] {
                grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: Self.height))
            }
            ctx.stroke(grid, with: .color(p.line), lineWidth: 1)
            var zero = Path()
            zero.move(to: CGPoint(x: 0, y: 100)); zero.addLine(to: CGPoint(x: Self.width, y: 100))
            ctx.stroke(zero, with: .color(p.line2), lineWidth: 1)

            var curve = Path()
            var x = 0.0
            while x <= Self.width {
                let f = 20 * pow(10, x / Self.width * 3)
                var gain = 0.0
                for band in bands { gain += band.g * exp(-pow(log2(f / band.f) / 0.75, 2)) }
                let point = CGPoint(x: x, y: max(2, min(198, Self.y(gain))))
                if x == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
                x += 6
            }
            var area = curve
            area.addLine(to: CGPoint(x: Self.width, y: 100))
            area.addLine(to: CGPoint(x: 0, y: 100))
            area.closeSubpath()
            ctx.fill(area, with: .color(p.acc.opacity(0.2)))
            ctx.stroke(curve, with: .color(p.accTxt), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            for band in bands {
                let dot = Path(ellipseIn: CGRect(x: Self.x(band.f) - 9, y: Self.y(band.g) - 9, width: 18, height: 18))
                ctx.fill(dot, with: .color(p.card))
                ctx.stroke(dot, with: .color(p.accTxt), lineWidth: 3)
            }
        }
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.card2) }
        .overlay(alignment: .topLeading) { Text("+9 dB").mText(11).foregroundStyle(p.txt2).padding(.leading, 8).padding(.top, 4) }
        .overlay(alignment: .bottomLeading) { Text("−9 dB").mText(11).foregroundStyle(p.txt2).padding(.leading, 8).padding(.bottom, 4) }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard enabled else { return }
                    let point = gesture.location
                    if dragged == nil {
                        dragged = MiniEqFrequencies.allCases.min { a, b in
                            distance(a, point) < distance(b, point)
                        }
                    }
                    guard let band = dragged else { return }
                    let hertz = 20 * pow(10, max(0, min(Self.width, point.x)) / Self.width * 3)
                    session.setEqFrequency(band, hertz)
                    session.setEqGain(band, max(-9, min(9, (100 - point.y) / 9)))
                }
                .onEnded { _ in dragged = nil })
        .accessibilityElement()
        .accessibilityLabel(L("Courbe d’égaliseur, points à glisser", "Equalizer curve, draggable points"))
        .accessibilityHint(L("Les six bandes se règlent aussi avec les contrôles situés dessous.", "The six bands can also be set with the controls below."))
    }

    private func distance(_ band: MiniEqFrequencies, _ point: CGPoint) -> Double {
        hypot(Self.x(session.eqFrequency(band)) - point.x, Self.y(session.eqGain(band)) - point.y)
    }
}
