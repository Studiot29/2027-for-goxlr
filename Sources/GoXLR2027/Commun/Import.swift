import AppKit
import Foundation
import GoXLRKit
import ServiceManagement
import UniformTypeIdentifiers

/// Import des profils créés sous Windows (.goxlr, .goxlrMicProfile).
@MainActor
enum ProfileImport {
    /// Ouvre le sélecteur de fichiers ; rend les fichiers choisis (aucun si annulé).
    static func chooseFiles() -> [URL] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = ["goxlr", "goxlrMicProfile"].compactMap { UTType(filenameExtension: $0, conformingTo: .data) }
        panel.message = L("Choisissez un profil .goxlr ou .goxlrMicProfile", "Choose a .goxlr or .goxlrMicProfile profile")
        guard panel.runModal() == .OK else { return [] }
        return panel.urls
    }
}

extension AppSession {
    /// Copie le fichier dans le dossier des profils du moteur, qui le voit apparaître tout seul.
    /// Rien n'est écrasé. Rend le message à montrer.
    func importProfile(_ url: URL) -> String {
        guard let paths = status?.paths else { return "" }
        let kind = url.pathExtension.lowercased()
        let name = url.deletingPathExtension().lastPathComponent
        let folder: String
        switch kind {
        case "goxlr": folder = paths.profileDirectory
        case "goxlrmicprofile": folder = paths.micProfileDirectory
        default:
            return L("Choisissez un fichier .goxlr ou .goxlrMicProfile", "Choose a .goxlr or .goxlrMicProfile file")
        }
        let target = URL(fileURLWithPath: folder).appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) {
            return L("« \(name) » existe déjà", "“\(name)” already exists")
        }
        do {
            try FileManager.default.copyItem(at: url, to: target)
            return kind == "goxlr" ? L("« \(name) » ajouté aux profils d’appareil", "“\(name)” added to device profiles") : L("« \(name) » ajouté aux profils micro", "“\(name)” added to mic profiles")
        } catch {
            return L("Import impossible : \(error.localizedDescription)", "Import failed: \(error.localizedDescription)")
        }
    }
}

/// Lancement à l'ouverture de session. L'inscription demande une vraie app (un bundle `.app`).
@MainActor
enum LoginItem {
    static var unavailableReason: String? {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
            ? nil : L("Disponible quand l’app sera installée dans Applications.", "Available once the app is installed in Applications.")
    }

    static var isEnabled: Bool {
        unavailableReason == nil && SMAppService.mainApp.status == .enabled
    }

    /// Bascule l'inscription. Rend le message d'erreur à montrer, ou `nil`.
    static func toggle() -> String? {
        do {
            if isEnabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            return nil
        } catch {
            return L("Ouverture de session : \(error.localizedDescription)", "Login item: \(error.localizedDescription)")
        }
    }
}
