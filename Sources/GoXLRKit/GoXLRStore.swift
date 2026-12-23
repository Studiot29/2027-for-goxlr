import Foundation
import Observation

/// Magasin d'état que les interfaces SwiftUI lisent.
///
/// Il garde la connexion WebSocket au moteur ouverte, applique les patchs à l'état, se
/// reconnecte tout seul quand le moteur disparaît puis revient, et envoie les commandes.
///
/// ```swift
/// @State private var store = GoXLRStore()
/// // …
/// .task { store.start() }
/// Text(store.mixer?.profileName ?? "—")
/// Button("Mute") { store.perform(.setFaderMuteState(.a, .mutedToX)) }
/// ```
@MainActor
@Observable
public final class GoXLRStore {
    public enum Connection: Sendable, Equatable {
        /// Pas encore démarré, ou arrêté par `stop()`.
        case idle
        case connecting
        case connected
        /// Le moteur ne répond pas ; une nouvelle tentative suit toute seule.
        case disconnected(reason: String)
    }

    /// Résumé en une valeur pour l'interface.
    public enum Availability: Sendable, Equatable {
        /// Le moteur ne répond pas (pas lancé, ou en cours de reconnexion).
        case engineUnreachable
        /// Le moteur tourne mais aucune GoXLR n'est branchée.
        case noDevice
        case ready
        /// Le moteur répond, mais son dernier état ne se lit pas : `status` et `mixer` montrent
        /// le dernier état lu (ou rien), qui n'est peut-être plus vrai. Détail dans `lastError`.
        case stateUnreadable
    }

    /// Identifiant d'un curseur pour `slide` / `endSlide` : un texte libre, stable pour un même réglage.
    public struct SliderID: Hashable, Sendable, ExpressibleByStringLiteral {
        public let rawValue: String

        public init(_ rawValue: String) { self.rawValue = rawValue }
        public init(stringLiteral value: String) { rawValue = value }

        /// Curseur de volume d'un canal.
        public static func volume(_ channel: ChannelName) -> SliderID { SliderID("volume/\(channel.rawValue)") }
    }

    // MARK: État observable

    public private(set) var connection: Connection = .idle
    /// Dernier état complet LU. Gardé tel quel pendant une coupure ou quand l'état reçu ne se lit
    /// plus : regarder `availability` (ou `connection` et `stateIsUnreadable`) pour savoir s'il est à jour.
    public private(set) var status: DaemonStatus?
    /// Vrai tant que le dernier état reçu du moteur ne se décode pas : `status` est alors périmé.
    public private(set) var stateIsUnreadable = false
    /// Variantes d'énumération que le moteur envoie et que cette version ne connaît pas : le champ
    /// montre une valeur de repli. Vide en temps normal. Textes affichables, sans numéro de série.
    public private(set) var unknownValues: [String] = []
    /// Valeur locale de chaque curseur en cours de glissement (voir `slide`).
    public private(set) var slidingValues: [SliderID: Double] = [:]
    /// Dernière erreur à montrer (commande refusée, état illisible…). `nil` après un succès.
    public private(set) var lastError: String?
    /// Numéro de série choisi quand plusieurs appareils sont branchés. `nil` = le premier.
    public var selectedSerial: String?

    /// Nombre de patchs appliqués depuis le démarrage (diagnostic).
    public private(set) var patchCount = 0
    /// Nombre de relectures complètes forcées par un écart ou un patch inapplicable (diagnostic).
    public private(set) var resyncCount = 0

    // MARK: Réglages

    public let endpoint: DaemonEndpoint
    /// Attente entre deux tentatives de connexion.
    public var reconnectDelay: Duration = .seconds(2)
    /// Période du battement de cœur (relecture complète de contrôle).
    public var heartbeatInterval: Duration = .seconds(10)
    /// Pendant un glissement, écart minimal entre deux envois d'un même curseur.
    public var sliderSendInterval: Duration = .milliseconds(50)
    /// Après le relâchement et la réponse du moteur, temps pendant lequel la valeur locale reste
    /// affichée, pour laisser arriver le patch (sinon le curseur reviendrait un instant en arrière).
    public var sliderReleaseHold: Duration = .milliseconds(250)

    @ObservationIgnored private var raw: JSONValue?
    /// Vrai entre un patch inapplicable et l'état complet redemandé : les patchs reçus d'ici là
    /// sont déjà compris dans cet état, ils sont ignorés.
    @ObservationIgnored private var awaitingStatus = false
    @ObservationIgnored private var micLevelRequest: Task<Double, Error>?
    @ObservationIgnored private var slides: [SliderID: Slide] = [:]
    @ObservationIgnored private var socket: DaemonSocket?
    @ObservationIgnored private var runTask: Task<Void, Never>?
    @ObservationIgnored private let http: DaemonHTTPClient

    public init(endpoint: DaemonEndpoint = DaemonEndpoint()) {
        self.endpoint = endpoint
        http = DaemonHTTPClient(endpoint: endpoint)
    }

    // MARK: Lecture

    /// Numéro de série de l'appareil courant.
    public var serial: String? {
        guard let mixers = status?.mixers, !mixers.isEmpty else { return nil }
        if let selectedSerial, mixers[selectedSerial] != nil { return selectedSerial }
        return mixers.keys.sorted().first
    }

    /// Appareil courant.
    public var mixer: MixerStatus? {
        guard let serial else { return nil }
        return status?.mixers[serial]
    }

    /// Capacités de l'appareil courant.
    public var capabilities: DeviceCapabilities? { mixer?.capabilities }

    public var availability: Availability {
        guard connection == .connected else { return .engineUnreachable }
        if stateIsUnreadable { return .stateUnreadable }
        return mixer == nil ? .noDevice : .ready
    }

    /// Noms des profils et des profils micro enregistrés.
    public var profiles: [String] { status?.files.profiles ?? [] }
    public var micProfiles: [String] { status?.files.micProfiles ?? [] }

    // MARK: Cycle de vie

    /// Démarre la connexion et la garde ouverte (sans effet si déjà démarré).
    public func start() {
        guard runTask == nil else { return }
        runTask = Task { [weak self] in
            await self?.run()
        }
    }

    /// Coupe la connexion et arrête les tentatives.
    public func stop() {
        runTask?.cancel()
        runTask = nil
        let socket = self.socket
        self.socket = nil
        Task { await socket?.close() }
        connection = .idle
    }

    private func run() async {
        while !Task.isCancelled {
            connection = .connecting
            let socket = DaemonSocket(endpoint: endpoint)
            var reason = L("connexion fermée", "connection closed")
            do {
                let initial = try await socket.connect()
                guard !Task.isCancelled else {
                    await socket.close()
                    break
                }
                self.socket = socket
                awaitingStatus = false
                ingest(status: initial)
                connection = .connected

                let heartbeat = Task { [weak self, heartbeatInterval] in
                    while !Task.isCancelled {
                        try? await Task.sleep(for: heartbeatInterval)
                        guard !Task.isCancelled else { return }
                        self?.requestStatus(on: socket)
                    }
                }
                // Un seul flux ordonné : les états complets y sont à leur place parmi les patchs.
                for await event in socket.events {
                    switch event {
                    case let .status(fresh):
                        receive(status: fresh)
                    case let .patch(operations):
                        if !receive(patch: operations) { requestStatus(on: socket) }
                    case let .closed(why):
                        reason = why
                    }
                }
                heartbeat.cancel()
            } catch {
                reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            await socket.close()
            if self.socket === socket { self.socket = nil }
            guard !Task.isCancelled else { break }
            connection = .disconnected(reason: reason)
            try? await Task.sleep(for: reconnectDelay)
        }
    }

    /// Redemande l'état complet. Il reviendra par le flux `events` ; si la demande échoue, la
    /// connexion est fermée pour déclencher la reconnexion.
    private func requestStatus(on socket: DaemonSocket) {
        socket.enqueue(.getStatus) { result in
            guard case let .failure(error) = result else { return }
            let why = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Task { await socket.close(reason: why) }
        }
    }

    // MARK: Entrée de l'état (interne, appelée aussi par les tests)

    /// État complet arrivé par le flux : il remplace tout, patchs précédents compris.
    func receive(status fresh: JSONValue) {
        awaitingStatus = false
        if fresh != raw {
            if raw != nil { resyncCount += 1 }
            ingest(status: fresh)
        }
    }

    /// Patch arrivé par le flux. Renvoie `false` s'il faut redemander l'état complet.
    func receive(patch operations: [JSONPatchOperation]) -> Bool {
        if awaitingStatus { return true }
        if ingest(patch: operations) { return true }
        awaitingStatus = true
        return false
    }

    func ingest(status value: JSONValue) {
        raw = value
        decodeRaw()
    }

    /// Applique un patch. Renvoie `false` s'il ne s'applique pas (une relecture complète s'impose).
    @discardableResult
    func ingest(patch operations: [JSONPatchOperation]) -> Bool {
        guard var value = raw else { return false }
        do {
            try value.apply(operations)
        } catch {
            return false
        }
        raw = value
        patchCount += 1
        decodeRaw()
        return true
    }

    private func decodeRaw() {
        guard let raw else { return }
        do {
            let (decoded, unknown) = try DaemonStatus.decode(reportingUnknownsFrom: raw)
            if decoded != status { status = decoded }
            let notes = unknown.map(\.description)
            if notes != unknownValues { unknownValues = notes }
            if stateIsUnreadable {
                stateIsUnreadable = false
                lastError = nil
            }
        } catch {
            if !stateIsUnreadable { stateIsUnreadable = true }
            lastError = L("État du moteur illisible : \(error)", "Engine state unreadable: \(error)")
        }
    }

    // MARK: Actions

    /// Contrôle local d'une commande (appareil présent, capacité), puis la requête à envoyer.
    private func checkedRequest(for command: GoXLRCommand) throws -> DaemonRequest {
        guard let serial, let capabilities else { throw GoXLRError.noDevice }
        if let reason = capabilities.unavailabilityReason(for: command) {
            throw GoXLRError.unavailable(reason)
        }
        return .command(serial: serial, command)
    }

    /// Envoie une commande à l'appareil courant et attend la réponse du moteur.
    /// Le nouvel état revient ensuite par patch : rien n'est modifié localement ici.
    public func send(_ command: GoXLRCommand) async throws {
        let request = try checkedRequest(for: command)
        if let socket {
            try await socket.request(request)
        } else {
            try await http.send(request)
        }
    }

    /// Variante pour les boutons et curseurs SwiftUI : envoie sans attendre et range l'erreur
    /// éventuelle dans `lastError`. Les commandes partent dans l'ordre des appels.
    public func perform(_ command: GoXLRCommand) {
        dispatch(command) { [weak self] error in self?.note(error) }
    }

    /// Dépose la commande dans la file d'envoi tout de suite (l'ordre des appels est l'ordre
    /// d'envoi), puis appelle `completion` avec l'erreur éventuelle.
    private func dispatch(_ command: GoXLRCommand, completion: @escaping @MainActor (Error?) -> Void) {
        let request: DaemonRequest
        do {
            request = try checkedRequest(for: command)
        } catch {
            completion(error)
            return
        }
        if let socket {
            socket.enqueue(request) { result in
                let message: Error? = if case let .failure(error) = result { error } else { nil }
                Task { @MainActor in completion(message) }
            }
        } else {
            // Secours sans WebSocket : pas de file, donc pas d'ordre garanti entre deux envois.
            Task { [http] in
                do {
                    try await http.send(request)
                    completion(nil)
                } catch {
                    completion(error)
                }
            }
        }
    }

    private func note(_ error: Error?) {
        if let error {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        } else if !stateIsUnreadable {
            // Une commande réussie n'efface pas l'alerte « état illisible » : elle reste vraie.
            lastError = nil
        }
    }

    /// Niveau instantané du micro (pour un vumètre ; à appeler à la cadence voulue).
    /// Une seule mesure est en route à la fois : un appel fait pendant qu'une mesure attend sa
    /// réponse reçoit cette même mesure, sans rien envoyer de plus. Rien ne s'accumule donc si le
    /// moteur répond moins vite que la cadence d'appel.
    public func micLevel() async throws -> Double {
        guard let serial else { throw GoXLRError.noDevice }
        guard let socket else { throw GoXLRError.notConnected }
        if let micLevelRequest { return try await micLevelRequest.value }
        let measure = Task {
            guard case let .micLevel(level) = try await socket.request(.getMicLevel(serial: serial)) else {
                throw GoXLRError.unexpectedResponse("GetMicLevel")
            }
            return level
        }
        micLevelRequest = measure
        defer { micLevelRequest = nil }
        return try await measure.value
    }

    // MARK: Curseurs

    private struct Slide {
        /// Dernière commande demandée, pas encore partie (la plus récente remplace la précédente).
        var queued: GoXLRCommand?
        var lastSent: ContinuousClock.Instant?
        /// Commandes de ce curseur parties, sans réponse encore.
        var inFlight = 0
        var released = false
        var sendTimer: Task<Void, Never>?
        var releaseTimer: Task<Void, Never>?
    }

    /// Valeur locale d'un curseur pendant son glissement ; `nil` quand il faut montrer l'état du moteur.
    public func slidingValue(_ id: SliderID) -> Double? { slidingValues[id] }

    /// À appeler à chaque mouvement d'un curseur. `value` devient tout de suite la valeur à
    /// afficher (`slidingValue`), et `command` part vers le moteur à cadence limitée : au plus une
    /// commande toutes les `sliderSendInterval`, jamais deux en route à la fois pour ce curseur,
    /// et seule la plus récente compte (les valeurs intermédiaires sont abandonnées).
    public func slide(_ id: SliderID, to value: Double, sending command: GoXLRCommand) {
        var slide = slides[id] ?? Slide()
        slide.queued = command
        slide.released = false
        slide.releaseTimer?.cancel()
        slide.releaseTimer = nil
        slides[id] = slide
        if slidingValues[id] != value { slidingValues[id] = value }
        pump(id)
    }

    /// À appeler au relâchement du curseur : la dernière valeur part tout de suite, puis la valeur
    /// locale s'efface (après la réponse du moteur et `sliderReleaseHold`) et l'état du moteur reprend la main.
    public func endSlide(_ id: SliderID) {
        guard slides[id] != nil else {
            slidingValues[id] = nil
            return
        }
        slides[id]?.released = true
        pump(id, force: true)
        settle(id)
    }

    /// Volume à afficher pour un canal : la valeur locale pendant un glissement, sinon celle du moteur.
    public func displayedVolume(of channel: ChannelName) -> UInt8 {
        if let local = slidingValues[.volume(channel)] { return UInt8(max(0, min(255, local.rounded()))) }
        return mixer?.volume(of: channel) ?? 0
    }

    /// Glissement d'un curseur de volume (0 à 255). À finir par `endVolumeSlide`.
    public func slideVolume(_ channel: ChannelName, to volume: UInt8) {
        slide(.volume(channel), to: Double(volume), sending: .setVolume(channel, volume))
    }

    public func endVolumeSlide(_ channel: ChannelName) {
        endSlide(.volume(channel))
    }

    /// Envoie la commande en attente si la cadence le permet ; sinon s'en remet à la réponse
    /// attendue ou arme le minuteur de ce curseur. `force` : envoi immédiat (relâchement).
    private func pump(_ id: SliderID, force: Bool = false) {
        guard var slide = slides[id], let command = slide.queued else { return }
        let now = ContinuousClock.now
        if !force {
            if slide.inFlight > 0 { return } // la réponse relancera
            if let last = slide.lastSent, now < last + sliderSendInterval {
                if slide.sendTimer == nil {
                    let due = last + sliderSendInterval
                    slide.sendTimer = Task { [weak self] in
                        try? await Task.sleep(until: due, clock: .continuous)
                        guard !Task.isCancelled else { return }
                        self?.slides[id]?.sendTimer = nil
                        self?.pump(id)
                    }
                    slides[id] = slide
                }
                return
            }
        }
        slide.sendTimer?.cancel()
        slide.sendTimer = nil
        slide.queued = nil
        slide.lastSent = now
        slide.inFlight += 1
        slides[id] = slide
        dispatch(command) { [weak self] error in
            guard let self else { return }
            note(error)
            slides[id]?.inFlight -= 1
            pump(id)
            settle(id)
        }
    }

    /// Après le relâchement, quand tout est parti et répondu : rend la main à l'état du moteur.
    private func settle(_ id: SliderID) {
        guard let slide = slides[id], slide.released, slide.inFlight == 0, slide.queued == nil,
              slide.releaseTimer == nil else { return }
        slides[id]?.releaseTimer = Task { [weak self, sliderReleaseHold] in
            try? await Task.sleep(for: sliderReleaseHold)
            guard !Task.isCancelled, let self else { return }
            slides[id] = nil
            slidingValues[id] = nil
        }
    }

    // Raccourcis pour les gestes les plus courants.

    /// Volume d'un canal, de 0 à 255.
    public func setVolume(_ channel: ChannelName, to volume: UInt8) {
        perform(.setVolume(channel, volume))
    }

    /// Mute ou démute un fader. « Muet » = vers la cible de sa fonction de mute, comme un appui court.
    public func setMuted(_ muted: Bool, fader: FaderName) {
        perform(.setFaderMuteState(fader, muted ? .mutedToX : .unmuted))
    }

    public func toggleMute(fader: FaderName) {
        let muted = mixer?.faderStatus[fader]?.muteState.isMuted ?? false
        setMuted(!muted, fader: fader)
    }

    public func assign(_ channel: ChannelName, to fader: FaderName) {
        perform(.setFader(fader, channel))
    }

    public func setRoute(from input: InputDevice, to output: OutputDevice, enabled: Bool) {
        perform(.setRouter(input, output, enabled))
    }

    public func setMicrophoneType(_ type: MicrophoneType) {
        perform(.setMicrophoneType(type))
    }

    /// Charge un profil sans le mémoriser comme profil de démarrage, sauf si `persist`.
    public func loadProfile(_ name: String, persist: Bool = false) {
        perform(.loadProfile(name, persist))
    }

    public func loadMicProfile(_ name: String, persist: Bool = false) {
        perform(.loadMicProfile(name, persist))
    }
}
