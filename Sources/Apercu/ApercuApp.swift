import AppKit
import GoXLRKit
import SwiftUI

// Fenêtre de preuve de bout en bout : elle lit le magasin et se met à jour en direct.
// Lecture seule, sans design : les vraies interfaces viendront par-dessus GoXLRKit.

@main
struct ApercuApp: App {
    @State private var store = GoXLRStore()

    init() {
        // Lancée par `swift run`, l'app n'a pas de bundle : on force l'icône du Dock et le premier plan.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("Aperçu GoXLR") {
            ApercuView(store: store)
                .task {
                    store.start()
                    await captureIfAsked(store: store)
                }
        }
        .windowResizability(.contentSize)
    }
}

/// Auto-contrôle : avec `APERCU_CAPTURE=/chemin/image.png`, le contenu de la fenêtre est rendu
/// en PNG au bout de 2 secondes puis l'app se ferme. L'écran n'est pas capturé.
@MainActor
private func captureIfAsked(store: GoXLRStore) async {
    guard let path = ProcessInfo.processInfo.environment["APERCU_CAPTURE"] else { return }
    try? await Task.sleep(for: .seconds(2))
    let renderer = ImageRenderer(content: ApercuView(store: store).background(Color.white).environment(\.colorScheme, .light))
    renderer.scale = 2
    if let tiff = renderer.nsImage?.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) {
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    NSApplication.shared.terminate(nil)
}

struct ApercuView: View {
    let store: GoXLRStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider()
            if let mixer = store.mixer {
                faders(mixer)
                Divider()
                LabeledContent("Type de micro", value: mixer.micStatus.micType.rawValue)
                LabeledContent("Gain du micro", value: "\(mixer.micStatus.activeGain) dB")
                LabeledContent("Profil", value: mixer.profileName)
                LabeledContent("Profil micro", value: mixer.micProfileName)
            } else {
                Text(absenceMessage)
                    .foregroundStyle(.secondary)
            }
            if let error = store.lastError {
                Text(error).foregroundStyle(.red).font(.callout)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private var absenceMessage: String {
        switch store.availability {
        case .noDevice: "Aucune GoXLR branchée."
        case .stateUnreadable: "L'état du moteur ne se lit pas."
        case .engineUnreachable, .ready: "Le moteur ne répond pas."
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle()
                    .fill(store.connection == .connected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(deviceName).font(.title2).bold()
            }
            Text(connectionText).font(.callout).foregroundStyle(.secondary)
        }
    }

    private var deviceName: String {
        guard let hardware = store.mixer?.hardware else { return "GoXLR" }
        return "\(hardware.usbDevice.productName) (firmware \(hardware.versions.firmware))"
    }

    private var connectionText: String {
        switch store.connection {
        case .idle: "À l'arrêt"
        case .connecting: "Connexion au moteur…"
        case .connected: "Connecté au moteur · \(store.patchCount) patch(s) reçu(s)"
        case let .disconnected(reason): "Moteur injoignable (\(reason)), nouvel essai…"
        }
    }

    private func faders(_ mixer: MixerStatus) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
            GridRow {
                Text("Fader").bold()
                Text("Canal").bold()
                Text("Volume").bold().gridCellColumns(2)
                Text("Mute").bold()
            }
            ForEach(mixer.faderStatus.ordered, id: \.key) { fader, status in
                let volume = mixer.volume(of: status.channel)
                GridRow {
                    Text(fader.rawValue)
                    Text(status.channel.rawValue)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.tint).frame(width: 150 * Double(volume) / 255)
                    }
                    .frame(width: 150, height: 6)
                    Text(verbatim: "\(Int((Double(volume) / 255 * 100).rounded())) %").monospacedDigit()
                    Text(muteText(status))
                        .foregroundStyle(status.muteState.isMuted ? .red : .secondary)
                }
            }
        }
    }

    private func muteText(_ status: FaderStatus) -> String {
        switch status.muteState {
        case .unmuted: "ouvert"
        case .mutedToX: "muet (\(status.muteType.rawValue))"
        case .mutedToAll: "muet (tout)"
        }
    }
}
