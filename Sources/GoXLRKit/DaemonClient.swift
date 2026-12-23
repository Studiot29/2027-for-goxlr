import Foundation

/// Adresse du moteur GoXLR Utility (par défaut `localhost:14564`).
public struct DaemonEndpoint: Sendable, Equatable {
    public var host: String
    public var port: Int

    public init(host: String = "localhost", port: Int = 14564) {
        self.host = host
        self.port = port
    }

    public var statusURL: URL { URL(string: "http://\(host):\(port)/api/get-devices")! }
    public var commandURL: URL { URL(string: "http://\(host):\(port)/api/command")! }
    public var websocketURL: URL { URL(string: "ws://\(host):\(port)/api/websocket")! }
}

/// Client HTTP : lecture ponctuelle de l'état et envoi de commandes sans WebSocket.
public struct DaemonHTTPClient: Sendable {
    public let endpoint: DaemonEndpoint
    private let session: URLSession

    public init(endpoint: DaemonEndpoint = DaemonEndpoint(), session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    /// État complet en JSON brut (`GET /api/get-devices`).
    public func fetchStatusValue() async throws -> JSONValue {
        var request = URLRequest(url: endpoint.statusURL)
        request.timeoutInterval = 5
        let (data, response) = try await session.data(for: request)
        try Self.check(response)
        return try JSONValue(data: data)
    }

    /// État complet décodé.
    public func fetchStatus() async throws -> DaemonStatus {
        try await fetchStatusValue().decode(DaemonStatus.self)
    }

    /// Envoie une requête (`POST /api/command`). Le moteur répond toujours en HTTP 200 :
    /// un refus arrive dans le corps (`{"Error": "..."}`) et devient ici `GoXLRError.engine`.
    @discardableResult
    public func send(_ daemonRequest: DaemonRequest) async throws -> DaemonResponse {
        var request = URLRequest(url: endpoint.commandURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 5
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = daemonRequest.jsonValue.serializedData()
        let (data, response) = try await session.data(for: request)
        try Self.check(response)
        let decoded = try DaemonResponse(json: JSONValue(data: data))
        if case let .error(message) = decoded { throw GoXLRError.engine(message) }
        return decoded
    }

    private static func check(_ response: URLResponse) throws {
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw GoXLRError.http(http.statusCode)
        }
    }
}

/// Connexion WebSocket au moteur (`/api/websocket`).
///
/// Protocole : chaque requête part sous la forme `{"id": n, "data": <DaemonRequest>}` et reçoit
/// `{"id": n, "data": <DaemonResponse>}`. Le moteur pousse aussi, sans qu'on le demande, des
/// messages `{"id": 18446744073709551615, "data": {"Patch": [...]}}` : un JSON Patch à appliquer
/// à l'état reçu par `GetStatus`.
///
/// Envoi : une seule file. Les requêtes partent dans l'ordre des appels à `enqueue` (ou à
/// `request`), une à la fois. Le moteur traite lui aussi une requête à la fois par connexion.
///
/// Délais : une échéance par requête et un seul minuteur pour toute la connexion, armé sur
/// l'échéance la plus proche.
///
/// Une instance sert une seule connexion ; la reconnexion est faite par `GoXLRStore`.
public actor DaemonSocket {
    public enum Event: Sendable {
        /// Patch poussé par le moteur.
        case patch([JSONPatchOperation])
        /// État complet reçu en réponse à un `GetStatus` (celui de `connect` compris), livré ici
        /// à sa place parmi les patchs : tout patch placé avant lui dans le flux est déjà compris
        /// dans cet état, tout patch placé après s'y applique.
        case status(JSONValue)
        /// La connexion est tombée (dernier événement du flux).
        case closed(reason: String)
    }

    private struct Outgoing: Sendable {
        let request: DaemonRequest
        let deadline: ContinuousClock.Instant
        let completion: @Sendable (Result<DaemonResponse, Error>) -> Void
    }

    private struct Pending {
        let deadline: ContinuousClock.Instant
        let completion: @Sendable (Result<DaemonResponse, Error>) -> Void
    }

    private let task: URLSessionWebSocketTask
    private var nextID: UInt64 = 1
    private var pending: [UInt64: Pending] = [:]
    private var continuation: AsyncStream<Event>.Continuation?
    private var receiveLoop: Task<Void, Never>?
    private var closed = false

    /// File d'envoi unique : `enqueue` y dépose, `sendLoop` la vide dans l'ordre.
    private nonisolated let outbox: AsyncStream<Outgoing>.Continuation
    private nonisolated let outgoing: AsyncStream<Outgoing>
    private var sendLoop: Task<Void, Never>?

    /// Le seul minuteur de la connexion, et l'échéance sur laquelle il est armé.
    private var timer: Task<Void, Never>?
    private var timerDeadline: ContinuousClock.Instant?
    private var timerGeneration = 0

    /// Événements poussés par le moteur. À parcourir une seule fois.
    public nonisolated let events: AsyncStream<Event>

    public init(endpoint: DaemonEndpoint = DaemonEndpoint(), session: URLSession = .shared) {
        task = session.webSocketTask(with: endpoint.websocketURL)
        // L'état complet peut dépasser la limite par défaut (1 Mio) quand il y a beaucoup de samples.
        task.maximumMessageSize = 64 * 1024 * 1024
        let (stream, continuation) = AsyncStream<Event>.makeStream(bufferingPolicy: .unbounded)
        events = stream
        self.continuation = continuation
        let (outgoing, outbox) = AsyncStream<Outgoing>.makeStream(bufferingPolicy: .unbounded)
        self.outgoing = outgoing
        self.outbox = outbox
    }

    deinit {
        task.cancel(with: .goingAway, reason: nil)
        continuation?.finish()
        outbox.finish()
        timer?.cancel()
        if sendLoop == nil {
            // Jamais connectée : personne ne videra la file, on répond ici à ce qui attend.
            let outgoing = self.outgoing
            Task { for await item in outgoing { item.completion(.failure(GoXLRError.notConnected)) } }
        }
    }

    /// Délai par défaut d'une requête : court pour le vumètre (une mesure en retard ne sert à
    /// rien), 5 s pour le battement (`Ping`, `GetStatus`), 15 s pour une commande (charger un
    /// profil ou écrire sur l'appareil peut prendre plusieurs secondes).
    public static func defaultTimeout(for request: DaemonRequest) -> Duration {
        switch request {
        case .getMicLevel: .seconds(1)
        case .ping, .getStatus: .seconds(5)
        case .command: .seconds(15)
        }
    }

    /// Ouvre la connexion et renvoie l'état complet initial, en JSON brut.
    public func connect(timeout: Duration = .seconds(5)) async throws -> JSONValue {
        task.resume()
        receiveLoop = Task { [weak self, task] in
            while true {
                do {
                    let message = try await task.receive()
                    guard let self else { return }
                    await self.handle(message)
                } catch {
                    await self?.shutDown(reason: error.localizedDescription)
                    return
                }
            }
        }
        startSendLoop()
        return try await requestStatus(timeout: timeout)
    }

    /// Redemande l'état complet (sert aussi de battement de cœur). L'état arrive aussi dans `events`.
    public func requestStatus(timeout: Duration = .seconds(5)) async throws -> JSONValue {
        guard case let .status(value) = try await request(.getStatus, timeout: timeout) else {
            throw GoXLRError.unexpectedResponse("GetStatus")
        }
        return value
    }

    /// Envoie une requête et attend sa réponse. Un refus du moteur devient `GoXLRError.engine`.
    /// `timeout` à `nil` : `defaultTimeout(for:)`.
    @discardableResult
    public func request(_ request: DaemonRequest, timeout: Duration? = nil) async throws -> DaemonResponse {
        try await withCheckedThrowingContinuation { continuation in
            enqueue(request, timeout: timeout) { continuation.resume(with: $0) }
        }
    }

    /// Dépose une requête dans la file d'envoi, sans attendre. Les requêtes partent dans l'ordre
    /// des appels, même depuis du code synchrone. `completion` est appelé une seule fois, depuis un
    /// fil quelconque : réponse, refus du moteur (`GoXLRError.engine`), délai dépassé
    /// (`GoXLRError.timeout`, compté depuis cet appel) ou connexion fermée (`GoXLRError.notConnected`).
    public nonisolated func enqueue(
        _ request: DaemonRequest, timeout: Duration? = nil,
        completion: @escaping @Sendable (Result<DaemonResponse, Error>) -> Void = { _ in }
    ) {
        let deadline = ContinuousClock.now + (timeout ?? Self.defaultTimeout(for: request))
        let item = Outgoing(request: request, deadline: deadline, completion: completion)
        if case .terminated = outbox.yield(item) {
            completion(.failure(GoXLRError.notConnected))
        }
    }

    /// Ferme la connexion. Le flux `events` se termine.
    public func close(reason: String = L("fermée par l'app", "closed by the app")) {
        shutDown(reason: reason)
    }

    /// Nombre de requêtes parties qui attendent leur réponse (diagnostic).
    public var pendingCount: Int { pending.count }

    // MARK: Envoi

    private func startSendLoop() {
        guard sendLoop == nil else { return }
        sendLoop = Task { [weak self, outgoing] in
            for await item in outgoing {
                guard let self else {
                    item.completion(.failure(GoXLRError.notConnected))
                    continue
                }
                await self.transmit(item)
            }
        }
    }

    private func transmit(_ item: Outgoing) async {
        guard !closed else {
            item.completion(.failure(GoXLRError.notConnected))
            return
        }
        let id = nextID
        nextID += 1
        pending[id] = Pending(deadline: item.deadline, completion: item.completion)
        armTimer()
        let text = JSONValue.object(["id": .int(Int64(id)), "data": item.request.jsonValue]).serialized()
        do {
            try await task.send(.string(text))
        } catch {
            resolve(id, with: .failure(error))
        }
    }

    private func resolve(_ id: UInt64, with result: Result<DaemonResponse, Error>) {
        guard let waiting = pending.removeValue(forKey: id) else { return }
        if case let .success(.error(message)) = result {
            waiting.completion(.failure(GoXLRError.engine(message)))
        } else {
            waiting.completion(result)
        }
    }

    // MARK: Délais

    /// Arme le minuteur unique sur l'échéance la plus proche ; ne fait rien s'il l'est déjà.
    private func armTimer() {
        guard !closed, let earliest = pending.values.lazy.map(\.deadline).min() else {
            timer?.cancel()
            timer = nil
            timerDeadline = nil
            return
        }
        if timer != nil, let timerDeadline, timerDeadline <= earliest { return }
        timer?.cancel()
        timerGeneration += 1
        timerDeadline = earliest
        timer = Task { [weak self, generation = timerGeneration] in
            try? await Task.sleep(until: earliest, clock: .continuous)
            guard !Task.isCancelled else { return }
            await self?.expire(generation: generation)
        }
    }

    private func expire(generation: Int) {
        guard generation == timerGeneration else { return }
        timer = nil
        timerDeadline = nil
        let now = ContinuousClock.now
        for id in pending.filter({ $0.value.deadline <= now }).keys.sorted() {
            resolve(id, with: .failure(GoXLRError.timeout))
        }
        armTimer()
    }

    // MARK: Réception

    private func handle(_ message: URLSessionWebSocketTask.Message) {
        let data: Data
        switch message {
        case let .string(text): data = Data(text.utf8)
        case let .data(binary): data = binary
        @unknown default: return
        }
        guard let json = try? JSONValue(data: data), let payload = json["data"],
              let response = try? DaemonResponse(json: payload)
        else { return }

        if case let .patch(operations) = response {
            continuation?.yield(.patch(operations))
        } else if let id = json["id"]?.intValue, id >= 0 {
            // L'état passe par le flux, à sa place parmi les patchs, avant de réveiller le demandeur.
            if case let .status(value) = response { continuation?.yield(.status(value)) }
            resolve(UInt64(id), with: .success(response))
        }
    }

    private func shutDown(reason: String) {
        guard !closed else { return }
        closed = true
        receiveLoop?.cancel()
        task.cancel(with: .goingAway, reason: nil)
        timer?.cancel()
        timer = nil
        timerDeadline = nil
        for id in pending.keys.sorted() {
            resolve(id, with: .failure(GoXLRError.notConnected))
        }
        // Plus rien n'entre dans la file ; ce qui y attend encore reçoit « non connecté ».
        outbox.finish()
        startSendLoop()
        continuation?.yield(.closed(reason: reason))
        continuation?.finish()
        continuation = nil
    }
}
