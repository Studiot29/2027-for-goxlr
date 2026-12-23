import GoXLRKit
import SwiftUI

/// Écran Routage : la table des entrées (lignes) vers les sorties (colonnes), et le détail d'une sortie.
struct StudioRouting: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            table
            detail
        }
        .frame(width: 1032, height: 728, alignment: .topLeading)
    }

    // MARK: Table

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Entrées en lignes", "Inputs in rows"))
                    Text(L("Sorties en colonnes", "Outputs in columns"))
                }
                .sFont(11)
                .foregroundStyle(p.ink2)
                .padding(.leading, 8)
                .frame(width: 172, alignment: .leading)
                ForEach(OutputDevice.routed, id: \.self) { output in
                    columnHead(output).frame(width: 116)
                }
            }
            .frame(height: 72)
            ForEach(InputDevice.allCases, id: \.self) { input in
                row(input)
            }
        }
        .padding(12)
        .frame(width: 776, height: 728)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Table de routage", "Routing table"))
    }

    private func columnHead(_ output: OutputDevice) -> some View {
        let on = state.routeOutput == output
        let reason = session.outputUnavailableReason(output)
        let count = session.inputs(routedTo: output).count
        return Button {
            state.routeOutput = output
        } label: {
            VStack(spacing: 2) {
                Text(output.label).sFont(12, .semibold).lineLimit(1).minimumScaleFactor(0.85)
                Text(reason == nil ? L("\(count) sur \(InputDevice.allCases.count)", "\(count) of \(InputDevice.allCases.count)") : L("Indisponible", "Unavailable")).sFont(11).opacity(0.75)
            }
            .foregroundStyle(on ? p.bg : p.ink)
            .frame(width: 108, height: 52)
            .background { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? p.ink : .clear) }
        }
        .buttonStyle(PressStyle())
        .opacity(reason == nil || on ? 1 : 0.5)
        .help(reason ?? L("Voir ce que reçoit \(output.label)", "See what \(output.label) receives"))
        .accessibilityLabel(L("Sortie \(output.label)", "Output \(output.label)"))
        .accessibilityValue(reason ?? L("\(count) entrées sur \(InputDevice.allCases.count)", "\(count) of \(InputDevice.allCases.count) inputs"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ input: InputDevice) -> some View {
        let channel = input.channel
        let muted = session.channelMuted(channel)
        return HStack(spacing: 0) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(channel.studioColour).frame(width: 4, height: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(input.studioName).sFont(13, .semibold).lineLimit(1)
                    Text(SFmt.percent(session.percent(channel)) + (muted ? L(" · coupé", " · muted") : ""))
                        .sFont(11).foregroundStyle(muted ? p.dangerInk : p.ink2)
                }
            }
            .padding(.leading, 8)
            .frame(width: 172, alignment: .leading)
            .accessibilityElement(children: .combine)
            ForEach(OutputDevice.routed, id: \.self) { output in
                cell(input, output)
                    .frame(width: 116)
                    .frame(maxHeight: .infinity)
                    .background { if state.routeOutput == output { Rectangle().fill(p.wash) } }
            }
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1) }
    }

    @ViewBuilder
    private func cell(_ input: InputDevice, _ output: OutputDevice) -> some View {
        let reason = session.routeBlockReason(input, output)
        let on = reason == nil && session.mixer?.isRouted(input, to: output) == true
        let colour = input.channel.studioColour
        Button {
            session.toggleRoute(input, output)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? colour : p.well)
                if reason != nil {
                    SIcon(SGlyph.lock, 15).foregroundStyle(p.ink3)
                } else if on {
                    SIcon(SGlyph.check, 20).foregroundStyle(p.onChannel)
                } else {
                    Circle().fill(p.lineStrong).frame(width: 6, height: 6)
                }
            }
            .frame(width: 96, height: 52)
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason == nil ? 1 : 0.55)
        .help(reason ?? "")
        .accessibilityLabel(L("\(input.studioName) vers \(output.label)", "\(input.studioName) to \(output.label)"))
        .accessibilityValue(reason ?? (on ? L("envoyé", "sent") : L("non envoyé", "not sent")))
        .accessibilityAddTraits(.isToggle)
    }

    // MARK: Détail d'une sortie

    private var detail: some View {
        let output = state.routeOutput
        let reason = session.outputUnavailableReason(output)
        let inputs = session.inputs(routedTo: output)
        return VStack(alignment: .leading, spacing: 0) {
            SCaption(L("Ce que reçoit", "Received by"))
            Text(output.label).font(.system(size: 20, weight: .bold)).tracking(-0.3).padding(.top, 2)
            SCaption(output.caption).padding(.bottom, 12)
            if let reason {
                Text(reason).sFont(12).foregroundStyle(p.ink2).fixedSize(horizontal: false, vertical: true)
            } else if inputs.isEmpty {
                Text(L("Aucune entrée. Cochez une case de cette colonne.", "No input. Check a box in this column."))
                    .sFont(12).foregroundStyle(p.ink2).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 12) {
                    ForEach(inputs, id: \.self) { input in
                        heard(input, output)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(output.heardTitle)
    }

    private func heard(_ input: InputDevice, _ output: OutputDevice) -> some View {
        let channel = input.channel
        let cut = session.isCut(input, to: output)
        let percent = session.percent(channel)
        return VStack(spacing: 5) {
            HStack(spacing: 8) {
                Circle().fill(channel.studioColour).frame(width: 8, height: 8)
                Text(input.studioName).sFont(12, .semibold).lineLimit(1)
                Spacer(minLength: 4)
                Text(cut ? L("Coupé", "Muted") : SFmt.percent(percent)).sFont(11).foregroundStyle(cut ? p.dangerInk : p.ink2)
            }
            GeometryReader { geo in
                Capsule().fill(p.well)
                Capsule().fill(cut ? p.ink3 : channel.studioColour).frame(width: geo.size.width * (cut ? 0 : percent / 100))
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .combine)
    }
}
