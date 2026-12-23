import Foundation
import GoXLRKit

// Essais en direct sur le moteur. Aucun n'affiche le numéro de série.
//
//   swift run EssaiDirect lecture    lecture seule : HTTP, WebSocket, attente d'un patch (optionnelle)
//   swift run EssaiDirect formats    vérifie que le moteur sait décoder chaque commande, en visant un
//                                    numéro de série qui n'existe pas (aucun réglage touché)
//   swift run EssaiDirect reconnexion [port] [secondes]
//                                    suit l'état de connexion du magasin (à lancer derrière un relais
//                                    TCP qu'on coupe puis relance, pour ne pas toucher au moteur)
//   swift run EssaiDirect ecriture   change d'un cran la couleur du bouton Bleep, vérifie le retour
//                                    par patch, remet la valeur d'origine et compare tout l'état

let http = DaemonHTTPClient()
var knownSerials: [String] = []

@MainActor func masked(_ text: String) -> String {
    knownSerials.reduce(text) { $0.replacingOccurrences(of: $1, with: "MASQUE") }
}

@MainActor func say(_ text: String) {
    print(masked(text))
}

@MainActor func fail(_ text: String) -> Never {
    say("ÉCHEC : \(text)")
    exit(1)
}

@MainActor func describe(_ error: Error) -> String {
    (error as? LocalizedError)?.errorDescription ?? "\(error)"
}

/// Garde tous les patchs reçus et l'état tenu à jour avec eux.
actor Journal {
    var state: JSONValue
    var patches: [[JSONPatchOperation]] = []
    var failures = 0

    init(state: JSONValue) { self.state = state }

    func record(_ patch: [JSONPatchOperation]) {
        patches.append(patch)
        do { try state.apply(patch) } catch { failures += 1 }
    }

    func count() -> Int { patches.count }
    func current() -> JSONValue { state }
    func failureCount() -> Int { failures }
    func paths(from index: Int) -> [String] {
        patches.dropFirst(index).flatMap { $0.map(\.path.description) }
    }
}

@MainActor func waitForPatch(in journal: Journal, after index: Int, containing fragment: String, seconds: Double) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if await journal.paths(from: index).contains(where: { $0.contains(fragment) }) { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return false
}

/// Chemins dont la valeur diffère entre deux états.
@MainActor func differences(_ a: JSONValue, _ b: JSONValue, at path: String = "") -> [String] {
    if a == b { return [] }
    if let x = a.objectValue, let y = b.objectValue {
        return Set(x.keys).union(y.keys).sorted().flatMap { key -> [String] in
            guard let left = x[key], let right = y[key] else { return ["\(path)/\(key)"] }
            return differences(left, right, at: "\(path)/\(key)")
        }
    }
    return [path]
}

@MainActor func connect() async -> (DaemonStatus, JSONValue, DaemonSocket, Journal, String) {
    do {
        let viaHTTP = try await http.fetchStatusValue()
        let status = try viaHTTP.decode(DaemonStatus.self)
        knownSerials = Array(status.mixers.keys)
        say("HTTP get-devices : moteur \(status.config.daemonVersion), \(status.mixers.count) appareil(s), décodage typé réussi")
        guard let serial = status.mixers.keys.sorted().first, let mixer = status.mixers[serial] else {
            fail("aucun appareil branché")
        }
        say("Appareil : \(mixer.hardware.usbDevice.productName), type \(mixer.hardware.deviceType.rawValue), firmware \(mixer.hardware.versions.firmware)")
        for (fader, f) in mixer.faderStatus.ordered {
            say("  Fader \(fader.rawValue) : \(f.channel.rawValue), volume \(mixer.volume(of: f.channel))/255, \(f.muteState.rawValue)")
        }
        say("  Micro : \(mixer.micStatus.micType.rawValue) · profil « \(mixer.profileName) » · profil micro « \(mixer.micProfileName) »")
        let c = mixer.micStatus.compressor
        let g = mixer.micStatus.noiseGate
        say("  Compresseur : ratio \(c.ratio.ratio):1, attaque \(c.attack.milliseconds) ms, relâchement \(c.release.milliseconds) ms")
        say("  Gate : attaque \(g.attack.milliseconds) ms, relâchement \(g.release.milliseconds) ms")
        say("  Stream Mix 2 disponible : \(mixer.capabilities.supportsStreamMix2) · verrouillage des faders : \(mixer.capabilities.supportsFaderLock)")

        let socket = DaemonSocket()
        let initial = try await socket.connect()
        say("WebSocket ouvert, état initial reçu (identique à HTTP : \(initial == viaHTTP))")
        let journal = Journal(state: initial)
        Task {
            for await event in socket.events {
                switch event {
                case let .patch(operations): await journal.record(operations)
                case .status: break
                case let .closed(reason): say("WebSocket fermé : \(reason)")
                }
            }
        }
        return (status, initial, socket, journal, serial)
    } catch {
        fail("connexion au moteur : \(describe(error))")
    }
}

@MainActor func lecture(seconds: Double) async {
    let (_, _, socket, journal, _) = await connect()
    say("Attente d'un patch pendant \(Int(seconds)) s (bouger un fader ou appuyer sur un bouton en fait arriver un)…")
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline, await journal.count() == 0 {
        try? await Task.sleep(for: .milliseconds(100))
    }
    let count = await journal.count()
    say(count > 0 ? "Patch(s) reçu(s) : \(count) · chemins : \(await journal.paths(from: 0).prefix(6))" : "Aucun patch pendant l'attente.")
    await socket.close()
}

@MainActor func formats() async {
    let ghost = "ESSAI-FORMAT-SANS-APPAREIL"
    var refused: [String] = []
    for command in GoXLRCommand.examples {
        do {
            try await http.send(.command(serial: ghost, command))
            fail("\(command.name) : le moteur a répondu Ok pour un appareil qui n'existe pas")
        } catch let GoXLRError.engine(message) where message.contains("is not connected") {
            // Le moteur a décodé la commande, puis n'a pas trouvé l'appareil : format bon, rien de touché.
        } catch {
            refused.append("\(command.name) → \(describe(error))")
        }
    }
    do {
        try await http.send(.ping)
        say("Ping : Ok")
    } catch {
        refused.append("Ping → \(describe(error))")
    }
    if refused.isEmpty {
        say("Formats : \(GoXLRCommand.examples.count) commandes décodées par le moteur, 0 refus de format")
    } else {
        refused.forEach { say("  refus : \($0)") }
        fail("\(refused.count) commande(s) mal formée(s)")
    }
}

@MainActor func ecriture() async {
    let (status, initial, socket, journal, serial) = await connect()
    guard let lighting = status.mixers[serial]?.lighting.buttons[.bleep] else { fail("pas de bouton Bleep dans l'état") }
    let originalOne = lighting.colours.colourOne
    let originalTwo = lighting.colours.colourTwo
    guard EngineColour.isValid(originalOne), let number = UInt32(originalOne, radix: 16) else {
        fail("couleur d'origine illisible")
    }
    let changed = String(format: "%06X", number ^ 1)
    let fragment = "/lighting/buttons/Bleep"
    say("Bouton Bleep, couleur 1 : \(originalOne) → \(changed) (couleur 2 gardée : \(originalTwo))")

    var problems: [String] = []
    var mark = await journal.count()
    do {
        try await socket.request(.command(serial: serial, .setButtonColours(.bleep, changed, originalTwo)))
        say("Commande acceptée par le moteur")
        if await waitForPatch(in: journal, after: mark, containing: fragment, seconds: 5) {
            say("Patch reçu : \(await journal.paths(from: mark))")
        } else {
            problems.append("aucun patch après le changement")
        }
        let seen = try await journal.current().decode(DaemonStatus.self).mixers[serial]?.lighting.buttons[.bleep]?.colours.colourOne
        say("État tenu par patch : couleur 1 = \(seen ?? "?")")
        if seen != changed { problems.append("l'état patché ne montre pas la nouvelle couleur") }
    } catch {
        problems.append("changement : \(describe(error))")
    }

    // Remise en place, quoi qu'il se soit passé au-dessus.
    mark = await journal.count()
    do {
        try await socket.request(.command(serial: serial, .setButtonColours(.bleep, originalOne, originalTwo)))
        say("Valeur d'origine renvoyée, acceptée par le moteur")
        if await waitForPatch(in: journal, after: mark, containing: fragment, seconds: 5) {
            say("Patch reçu : \(await journal.paths(from: mark))")
        } else {
            problems.append("aucun patch après la remise en place")
        }
    } catch {
        problems.append("REMISE EN PLACE : \(describe(error))")
    }

    do {
        let final = try await http.fetchStatusValue()
        let patched = await journal.current()
        let diff = differences(initial, final)
        say("État final relu en HTTP, comparé à l'état d'avant l'essai : \(diff.isEmpty ? "identique, champ par champ" : "DIFFÉRENCES \(diff)")")
        say("État tenu par patch comparé à l'état relu : \(patched == final ? "identique" : "DIFFÉRENCES \(differences(patched, final))")")
        if !diff.isEmpty { problems.append("l'état final diffère de l'état d'origine") }
        if patched != final { problems.append("l'état patché diffère de l'état relu") }
        if await journal.failureCount() > 0 { problems.append("un patch ne s'est pas appliqué") }
    } catch {
        problems.append("relecture finale : \(describe(error))")
    }
    await socket.close()
    if problems.isEmpty {
        say("ESSAI D'ÉCRITURE RÉUSSI")
    } else {
        fail(problems.joined(separator: " ; "))
    }
}

@MainActor func reconnexion(port: Int, seconds: Double) async {
    let store = GoXLRStore(endpoint: DaemonEndpoint(port: port))
    store.reconnectDelay = .seconds(1)
    store.heartbeatInterval = .seconds(2)
    store.start()
    var last = ""
    let start = Date()
    while Date().timeIntervalSince(start) < seconds {
        knownSerials = Array(store.status?.mixers.keys ?? [:].keys)
        let line = "\(store.connection) · \(store.availability) · profil \(store.mixer?.profileName ?? "aucun")"
        if line != last {
            say(String(format: "%5.1f s  ", Date().timeIntervalSince(start)) + line)
            last = line
        }
        try? await Task.sleep(for: .milliseconds(100))
    }
    store.stop()
}

switch CommandLine.arguments.dropFirst().first {
case "lecture":
    await lecture(seconds: Double(CommandLine.arguments.dropFirst(2).first ?? "") ?? 10)
case "formats":
    await formats()
case "reconnexion":
    let arguments = Array(CommandLine.arguments.dropFirst(2))
    await reconnexion(port: Int(arguments.first ?? "") ?? 14564, seconds: Double(arguments.dropFirst().first ?? "") ?? 20)
case "ecriture":
    await ecriture()
default:
    print("Usage : EssaiDirect lecture [secondes] | formats | reconnexion [port] [secondes] | ecriture")
    exit(2)
}
