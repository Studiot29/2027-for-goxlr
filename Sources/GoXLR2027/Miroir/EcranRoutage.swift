import GoXLRKit
import SwiftUI

struct RouteScreen: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p

    var body: some View {
        ZStack(alignment: .topLeading) {
            heardCard
            tableCard
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    private func routed(_ input: InputDevice, _ output: OutputDevice) -> Bool {
        session.mixer?.isRouted(input, to: output) ?? false
    }

    // MARK: Ce qu'on entend

    private var heardCard: some View {
        let output = state.listening
        let sources = InputDevice.allCases.filter { routed($0, output) }
        let reason = session.outputUnavailableReason(output)
        return VStack(alignment: .leading, spacing: 14) {
            FlowLayout(spacing: 6) {
                ForEach(OutputDevice.routed, id: \.self) { candidate in
                    let missing = session.outputUnavailableReason(candidate)
                    Chip(label: candidate.label, on: output == candidate, disabled: missing != nil, tip: missing ?? "") {
                        state.listening = candidate
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(output.heardTitle).font(.system(size: 20, weight: .bold)).tracking(-0.2)
                Text(reason ?? "\(sources.count) \(sources.count > 1 ? "sources" : "source")").mText(13).foregroundStyle(p.txt2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if reason == nil {
                EqualGrid(items: sources, columns: 2) { input in
                    HStack(spacing: 8) {
                        Icon(d: input.glyph, size: 16)
                        Text(input.label).mText(13, .medium)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.card2) }
                }
                if sources.isEmpty {
                    Text(L("Aucune source n’arrive ici.", "No source arrives here.")).mText(13).foregroundStyle(p.txt2)
                }
            }
        }
        .panel(16, 372, 360, 356, padding: EdgeInsets(20), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Ce qu’on entend", "What is heard"))
    }

    // MARK: Table

    private var tableCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer()
                    Text(L("Routage", "Routing")).mText(15, .semibold)
                    Text(L("Qui entend quoi", "Who hears what")).mText(12).foregroundStyle(p.txt2)
                }
                .padding(.leading, 12)
                .padding(.bottom, 14)
                .frame(width: 200, alignment: .leading)
                ForEach(OutputDevice.routed, id: \.self) { output in
                    columnHeader(output)
                }
            }
            .frame(height: 104)
            ForEach(InputDevice.allCases, id: \.self) { input in
                row(input)
            }
        }
        .panel(392, 16, 872, 712, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Table de routage", "Routing table"))
    }

    private func columnHeader(_ output: OutputDevice) -> some View {
        let on = state.listening == output
        let reason = session.outputUnavailableReason(output)
        return Button {
            state.listening = output
        } label: {
            VStack(spacing: 4) {
                Icon(d: output.glyph, size: 24, lineWidth: 1.7)
                Text(output.label).mText(13, .bold)
                Text(reason == nil ? output.caption : L("Indisponible", "Unavailable")).mText(11).foregroundStyle(p.txt2).lineLimit(1)
            }
            .foregroundStyle(on ? p.accTxt : p.txt)
            .frame(width: 120, height: 96)
            .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? p.accSoft : .clear) }
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason == nil ? 1 : 0.42)
        .help(reason ?? "")
        .padding(.bottom, 8)
        .frame(width: 128)
        .accessibilityLabel(reason.map { L("\(output.label), indisponible : \($0)", "\(output.label), unavailable: \($0)") } ?? "\(output.label), \(output.caption)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ input: InputDevice) -> some View {
        let hot = state.routeRow == input
        return HStack(spacing: 0) {
            Button {
                state.routeRow = input
            } label: {
                HStack(spacing: 12) {
                    Icon(d: input.glyph, size: 20, lineWidth: 1.7)
                    Text(input.label).mText(14, .semibold)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(width: 200, height: 70)
            }
            .buttonStyle(PressStyle())
            .accessibilityAddTraits(hot ? .isSelected : [])
            ForEach(OutputDevice.routed, id: \.self) { output in
                cell(input, output).frame(width: 128, height: 70)
            }
        }
        .frame(height: 70)
        .background(hot ? p.accSoft : Color.clear)
        .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
        .padding(.bottom, 1)
    }

    private func cell(_ input: InputDevice, _ output: OutputDevice) -> some View {
        let on = routed(input, output)
        let reason = session.reason(for: .setRouter(input, output, !on))
        let banned = input == .chat && output == .chatMic
        let state = banned ? L(" : impossible", ": not possible") : reason != nil ? L(" : indisponible", ": unavailable") : on ? L(" : activé", ": on") : L(" : coupé", ": off")
        return Button {
            session.perform(.setRouter(input, output, !on))
            self.state.routeRow = input
            self.state.listening = output
        } label: {
            ZStack {
                if banned {
                    Hatching().clipShape(Circle())
                    Circle().strokeBorder(p.line2, lineWidth: 1.5)
                } else {
                    Circle().fill(on ? p.acc : p.card2).shadow(color: on ? p.accGlow : .clear, radius: 8)
                    Circle().strokeBorder(on ? Color.clear : p.line2, lineWidth: 1.5)
                    Icon(d: Glyph.check, size: 20, lineWidth: 3).foregroundStyle(p.onAcc).opacity(on ? 1 : 0)
                }
            }
            .frame(width: 44, height: 44)
            .scaleEffect(on || banned ? 1 : 0.86)
            .animation(.easeOut(duration: 0.15), value: on)
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason != nil && !banned ? 0.36 : 1)
        .help(banned ? L("Le chat s’entendrait lui-même", "Chat would hear itself") : reason ?? "")
        .accessibilityLabel(L("\(input.label) vers \(output.label)\(state)", "\(input.label) to \(output.label)\(state)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Hachures de la case interdite (Chat vers Chat Mic).
struct Hatching: View {
    @Environment(\.palette) private var p

    var body: some View {
        Canvas { ctx, size in
            var lines = Path()
            var offset = -size.height
            while offset < size.width {
                lines.move(to: CGPoint(x: offset, y: size.height))
                lines.addLine(to: CGPoint(x: offset + size.height, y: 0))
                offset += 7
            }
            ctx.stroke(lines, with: .color(p.line2), lineWidth: 2)
        }
    }
}
