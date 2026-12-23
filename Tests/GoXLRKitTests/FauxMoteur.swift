import Foundation
import Network
@testable import GoXLRKit

/// Faux moteur GoXLR Utility pour les tests : un serveur WebSocket local (Network.framework) qui
/// parle le protocole de `/api/websocket`. Il n'écoute que sur la boucle locale, sur un port libre.
final class FauxMoteur: @unchecked Sendable {
    /// Message à envoyer au client.
    enum Envoi: Sendable {
        /// Réponse à la requête en cours : `{"id": <id de la requête>, "data": …}`.
        case reponse(JSONValue)
        /// Message poussé sans demande, avec l'identifiant `u64::MAX` du moteur.
        case pousse(JSONValue)
    }

    private let queue = DispatchQueue(label: "faux-moteur")
    private let lock = NSLock()
    private var listener: NWListener?
    private var connections: [NWConnection] = []
    private var _etat: JSONValue
    private var _recues: [JSONValue] = []
    private var _repondre: (@Sendable (JSONValue) -> [Envoi]?)?
    private var _port: UInt16 = 0

    init(etat: JSONValue) {
        _etat = etat
    }

    deinit { couper() }

    /// État complet rendu à `GetStatus`.
    var etat: JSONValue {
        get { lock.withLock { _etat } }
        set { lock.withLock { _etat = newValue } }
    }

    /// Corps (`data`) de toutes les requêtes reçues, dans l'ordre d'arrivée.
    var recues: [JSONValue] { lock.withLock { _recues } }

    /// Requêtes reçues qui portent cette clé (`Command`, `GetMicLevel`…).
    func recues(_ cle: String) -> [JSONValue] { recues.compactMap { $0[cle] } }

    /// Commandes reçues, sans le numéro de série : `{"SetVolume": ["Music", 3]}`…
    var commandes: [JSONValue] { recues("Command").compactMap { $0[1] } }

    /// Réponse sur mesure : `nil` = réponse par défaut, `[]` = silence.
    var repondre: (@Sendable (JSONValue) -> [Envoi]?)? {
        get { lock.withLock { _repondre } }
        set { lock.withLock { _repondre = newValue } }
    }

    var port: UInt16 { lock.withLock { _port } }
    var endpoint: DaemonEndpoint { DaemonEndpoint(host: "127.0.0.1", port: Int(port)) }

    /// Ouvre le serveur. `port` à 0 : un port libre ; sinon ce port (pour revenir après `couper`).
    @discardableResult
    func demarrer(port: UInt16 = 0) async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.acceptLocalOnly = true
        let websocket = NWProtocolWebSocket.Options()
        websocket.autoReplyPing = true
        parameters.defaultProtocolStack.applicationProtocols.insert(websocket, at: 0)
        let listener = try NWListener(using: parameters, on: port == 0 ? .any : NWEndpoint.Port(rawValue: port)!)
        listener.newConnectionHandler = { [weak self] connection in self?.accepter(connection) }

        let bound: UInt16 = try await withCheckedThrowingContinuation { continuation in
            let once = NSLock()
            nonisolated(unsafe) var done = false
            listener.stateUpdateHandler = { state in
                let result: Result<UInt16, Error>?
                switch state {
                case .ready: result = .success(listener.port?.rawValue ?? 0)
                case let .failed(error): result = .failure(error)
                case .cancelled: result = .failure(CancellationError())
                default: result = nil
                }
                guard let result else { return }
                let first = once.withLock { () -> Bool in
                    defer { done = true }
                    return !done
                }
                if first { continuation.resume(with: result) }
            }
            listener.start(queue: queue)
        }
        lock.withLock {
            self.listener = listener
            _port = bound
        }
        return bound
    }

    /// Le moteur disparaît : plus d'écoute, connexions coupées.
    func couper() {
        let (listener, connections) = lock.withLock { () -> (NWListener?, [NWConnection]) in
            defer {
                self.listener = nil
                self.connections = []
            }
            return (self.listener, self.connections)
        }
        listener?.cancel()
        for connection in connections { connection.cancel() }
    }

    /// Pousse un message à tous les clients (un patch, le plus souvent).
    func pousser(_ data: JSONValue) {
        for connection in lock.withLock({ connections }) {
            envoyer(.pousse(data), id: .null, sur: connection)
        }
    }

    func pousser(patch texte: String) throws {
        pousser(.object(["Patch": try JSONValue(text: texte)]))
    }

    // MARK: Connexions

    private func accepter(_ connection: NWConnection) {
        lock.withLock { connections.append(connection) }
        connection.start(queue: queue)
        recevoir(connection)
    }

    private func recevoir(_ connection: NWConnection) {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self, error == nil else { return }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if metadata?.opcode == .close {
                connection.cancel()
                return
            }
            if let data, !data.isEmpty, let json = try? JSONValue(data: data), let body = json["data"] {
                let reponses = self.lock.withLock { () -> [Envoi] in
                    self._recues.append(body)
                    return self._repondre?(body) ?? Self.parDefaut(body, etat: self._etat)
                }
                for reponse in reponses { self.envoyer(reponse, id: json["id"] ?? .null, sur: connection) }
            }
            self.recevoir(connection)
        }
    }

    private static func parDefaut(_ body: JSONValue, etat: JSONValue) -> [Envoi] {
        if body.stringValue == "GetStatus" { return [.reponse(.object(["Status": etat]))] }
        if body["GetMicLevel"] != nil { return [.reponse(.object(["MicLevel": .double(0.5)]))] }
        return [.reponse(.string("Ok"))]
    }

    private func envoyer(_ envoi: Envoi, id: JSONValue, sur connection: NWConnection) {
        let texte: String
        switch envoi {
        case let .reponse(data): texte = #"{"id":\#(id.serialized()),"data":\#(data.serialized())}"#
        case let .pousse(data): texte = #"{"id":18446744073709551615,"data":\#(data.serialized())}"#
        }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "texte", metadata: [metadata])
        connection.send(content: Data(texte.utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }
}

struct AttenteDepassee: Error, CustomStringConvertible {
    let description: String
}

/// Attend qu'une condition devienne vraie (relue toutes les 10 ms), sinon échoue avec son nom.
@MainActor
func attendre(_ quoi: String, max: Duration = .seconds(5), _ condition: @MainActor () -> Bool) async throws {
    let fin = ContinuousClock.now + max
    while !condition() {
        if ContinuousClock.now > fin { throw AttenteDepassee(description: "pas arrivé à temps : \(quoi)") }
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// Boîte à résultats remplie depuis n'importe quel fil.
final class Boite<Valeur: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var contenu: [Valeur] = []

    func ajouter(_ valeur: Valeur) { lock.withLock { contenu.append(valeur) } }
    var valeurs: [Valeur] { lock.withLock { contenu } }
}
