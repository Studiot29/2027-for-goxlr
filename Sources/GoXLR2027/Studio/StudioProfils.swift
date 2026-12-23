import GoXLRKit
import SwiftUI

/// Écran Profils : profils d'appareil, profils micro, et l'import des profils de Windows.
struct StudioProfiles: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                list(
                    L("Profils d’appareil", "Device profiles"), session.profiles, current: session.mixer?.profileName ?? "", dot: p.accent,
                    save: {
                        session.perform(.saveProfile)
                        if session.isLive { state.say(L("Profil enregistré : \(session.mixer?.profileName ?? "")", "Profile saved: \(session.mixer?.profileName ?? "")")) }
                    },
                    load: { name in
                        session.perform(.loadProfile(name, true))
                        if session.isLive { state.say(L("Profil chargé : \(name)", "Profile loaded: \(name)")) }
                    },
                    duplicate: { state.say(session.duplicateProfile()) })
                list(
                    L("Profils micro", "Mic profiles"), session.micProfiles, current: session.mixer?.micProfileName ?? "", dot: ChannelName.mic.studioColour,
                    save: {
                        session.perform(.saveMicProfile)
                        if session.isLive { state.say(L("Profil micro enregistré : \(session.mixer?.micProfileName ?? "")", "Mic profile saved: \(session.mixer?.micProfileName ?? "")")) }
                    },
                    load: { name in
                        session.perform(.loadMicProfile(name, true))
                        if session.isLive { state.say(L("Profil micro chargé : \(name)", "Mic profile loaded: \(name)")) }
                    },
                    duplicate: { state.say(session.duplicateMicProfile()) })
            }
            .frame(maxHeight: .infinity)
            dropZone
        }
        .frame(width: 1032, height: 728, alignment: .topLeading)
    }

    private func importFiles(_ urls: [URL]) {
        for url in urls { state.say(session.importProfile(url)) }
    }

    private func list(
        _ title: String, _ names: [String], current: String, dot: Color, save: @escaping () -> Void, load: @escaping (String) -> Void,
        duplicate: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                STitle(title, size: 15)
                SCaption("\(names.count)")
                Spacer(minLength: 0)
                SoftButton(title: L("Enregistrer", "Save"), glyph: SGlyph.save, action: save)
                    .help(L("Enregistre les réglages en cours dans « \(current) »", "Saves the current settings to “\(current)”"))
                SoftButton(title: L("Importer", "Import"), glyph: SGlyph.importFile) { importFiles(ProfileImport.chooseFiles()) }
            }
            .padding(.horizontal, 4)
            ScrollingList {
                ForEach(names, id: \.self) { name in
                    row(name, on: name == current, dot: dot, load: { load(name) }, duplicate: duplicate)
                        .padding(.bottom, 2)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func row(_ name: String, on: Bool, dot: Color, load: @escaping () -> Void, duplicate: @escaping () -> Void) -> some View {
        let duplicateReason = on ? nil : L("Le moteur ne duplique que le profil chargé : chargez-le d’abord.", "The engine can only duplicate the loaded profile: load it first.")
        return HStack(spacing: 10) {
            Circle().fill(on ? dot : p.lineStrong).frame(width: 8, height: 8)
            Text(name).sFont(13, on ? .semibold : .regular).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if on {
                Text(L("Chargé", "Loaded")).sFont(11, .semibold).foregroundStyle(p.ink2).padding(.horizontal, 6)
            } else {
                SoftButton(title: L("Charger", "Load"), height: 32, radius: 8, action: load)
                    .accessibilityLabel(L("Charger \(name)", "Load \(name)"))
            }
            Button(action: duplicate) {
                SIcon(SGlyph.copy, 14).frame(width: 32, height: 32).soft(p, radius: 8)
            }
            .buttonStyle(PressStyle())
            .disabled(duplicateReason != nil)
            .opacity(duplicateReason == nil ? 1 : 0.4)
            .help(duplicateReason ?? L("Dupliquer", "Duplicate"))
            .accessibilityLabel(L("Dupliquer \(name)", "Duplicate \(name)"))
            .accessibilityHint(duplicateReason ?? "")
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(height: 46)
        .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? p.raised : .clear) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(on ? L("\(name), chargé", "\(name), loaded") : name)
    }

    private var dropZone: some View {
        HStack(spacing: 16) {
            SIcon(SGlyph.importFile, 28).foregroundStyle(p.ink2)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Vous venez de Windows ? Déposez vos profils ici", "Coming from Windows? Drop your profiles here")).sFont(14, .semibold)
                Text(L("Fichiers .goxlr et .goxlrMicProfile de l’application d’origine", ".goxlr and .goxlrMicProfile files from the original app")).sFont(12).foregroundStyle(p.ink2)
            }
            PrimaryButton(title: L("Choisir un fichier", "Choose a file"), height: 40) { importFiles(ProfileImport.chooseFiles()) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 104)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(dropTargeted ? p.tint : .clear) }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(dropTargeted ? p.accent : p.lineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .contentShape(Rectangle())
        .modifier(FileDrop(targeted: $dropTargeted, onDrop: importFiles))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Importer des profils de Windows", "Import profiles from Windows"))
    }
}
