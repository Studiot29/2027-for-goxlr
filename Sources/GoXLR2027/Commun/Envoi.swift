import Foundation
import GoXLRKit

/// Limite la cadence d'envoi pendant un glissement : au plus une commande par `interval` et par
/// clé, et c'est toujours la dernière valeur demandée qui part (« dernier gagnant »).
///
/// Petite aide locale à cette cible ; à unifier avec celle de GoXLRKit quand elle existera.
@MainActor
final class ThrottledSender {
    /// ~30 envois par seconde.
    var interval: Duration = .milliseconds(33)
    var sink: (GoXLRCommand) -> Void = { _ in }

    private var pending: [String: GoXLRCommand] = [:]
    private var busy: Set<String> = []

    /// Envoie tout de suite si la clé est libre, sinon garde la valeur pour la fin de la fenêtre.
    func submit(_ key: String, _ command: GoXLRCommand) {
        if busy.contains(key) {
            pending[key] = command
            return
        }
        busy.insert(key)
        sink(command)
        Task { [weak self] in
            while let self {
                try? await Task.sleep(for: self.interval)
                if let next = self.pending.removeValue(forKey: key) {
                    self.sink(next)
                } else {
                    self.busy.remove(key)
                    return
                }
            }
        }
    }
}
