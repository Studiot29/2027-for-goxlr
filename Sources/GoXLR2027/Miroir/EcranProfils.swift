import AppKit
import GoXLRKit
import SwiftUI

/// Couleurs des profils livrés avec l'appareil (table `looks` de la maquette), pour leur pastille.
/// Un profil inconnu a une pastille neutre : ses couleurs ne se lisent qu'une fois chargé.
private enum KnownProfileLooks {
    static let table: [String: (String, String)] = [
        "Default": ("00FFFF", "00FFFF"), "New Profile": ("00FFFF", "00FFFF"), "Default - Red": ("FF0000", "FF0000"),
        "Default - Teal Blue": ("00FFFF", "00FFFF"), "Default - Vaporwave": ("FF00C8", "00FFFF"), "Sleep": ("000000", "000000"),
    ]
}

struct ProfilesScreen: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p
    @State private var dropTargeted = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            importCard
            deviceProfiles
            micProfiles
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    // MARK: Import

    private var importCard: some View {
        VStack(spacing: 12) {
            Button {
                chooseFile()
            } label: {
                VStack(spacing: 8) {
                    Icon(d: Glyph.upload, size: 32, lineWidth: 1.6)
                    Text(L("Importer depuis Windows", "Import from Windows")).mText(15, .bold)
                    Text(L(".goxlr ou .goxlrMicProfile", ".goxlr or .goxlrMicProfile")).mText(13).foregroundStyle(p.txt2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(dropTargeted ? p.accSoft : .clear) }
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(p.line2, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(L("Importer un profil", "Import a profile"))
            .modifier(FileDrop(targeted: $dropTargeted, onDrop: { $0.forEach(importFile) }))
            Text(state.note.isEmpty ? L("Les profils créés sous Windows s’ouvrent tels quels.", "Profiles made on Windows open as they are.") : state.note)
                .mText(12).foregroundStyle(p.txt2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
        .panel(16, 440, 360, 288, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Importer un profil Windows", "Import a Windows profile"))
    }

    private func chooseFile() {
        ProfileImport.chooseFiles().forEach(importFile)
    }

    private func importFile(_ url: URL) {
        state.note = session.importProfile(url)
    }

    // MARK: Listes

    private var deviceProfiles: some View {
        let current = session.mixer?.profileName ?? ""
        return VStack(alignment: .leading, spacing: 0) {
            Text(L("Profils d’appareil", "Device profiles")).mText(15, .semibold).padding(EdgeInsets(top: 4, leading: 8, bottom: 12, trailing: 8))
            ScrollingList {
                ForEach(session.profiles, id: \.self) { name in
                    profileRow(name, on: name == current, meta: nil, dot: dotColours(name, current: name == current)) {
                        session.perform(.loadProfile(name, true))
                        state.note = L("Profil « \(name) » chargé", "Profile “\(name)” loaded")
                    }
                }
            }
            HStack(spacing: 8) {
                WideButton(title: L("Enregistrer", "Save"), filled: true) {
                    session.perform(.saveProfile)
                    state.note = L("Profil « \(current) » enregistré", "Profile “\(current)” saved")
                }
                WideButton(title: L("Dupliquer", "Duplicate")) { state.note = session.duplicateProfile() }
            }
            .padding(.top, 12)
        }
        .panel(392, 16, 428, 712, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Profils d’appareil", "Device profiles"))
    }

    private var micProfiles: some View {
        let current = session.mixer?.micProfileName ?? ""
        let mic = session.mixer?.micStatus
        let currentMeta = mic.map { "\($0.micType.rawValue) · \($0.activeGain) dB" }
        return VStack(alignment: .leading, spacing: 0) {
            Text(L("Profils micro", "Mic profiles")).mText(15, .semibold).padding(EdgeInsets(top: 4, leading: 8, bottom: 12, trailing: 8))
            ScrollingList {
                ForEach(session.micProfiles, id: \.self) { name in
                    profileRow(name, on: name == current, meta: name == current ? currentMeta : "", dot: nil) {
                        session.perform(.loadMicProfile(name, true))
                        state.note = L("Profil micro « \(name) » chargé", "Mic profile “\(name)” loaded")
                    }
                }
            }
            HStack(spacing: 8) {
                WideButton(title: L("Enregistrer", "Save"), filled: true) {
                    session.perform(.saveMicProfile)
                    state.note = L("Profil micro « \(current) » enregistré", "Mic profile “\(current)” saved")
                }
                WideButton(title: L("Dupliquer", "Duplicate")) { state.note = session.duplicateMicProfile() }
            }
            .padding(.top, 12)
        }
        .panel(836, 16, 428, 712, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Profils micro", "Mic profiles"))
    }

    /// Les deux couleurs de la pastille d'un profil : les vraies pour le profil chargé.
    private func dotColours(_ name: String, current: Bool) -> (String, String) {
        if current, let lighting = session.mixer?.lighting {
            return (lighting.faders[.a]?.colours.colourTwo ?? "6B6875", lighting.buttons[.fader1Mute]?.colours.colourOne ?? "2B2A31")
        }
        return KnownProfileLooks.table[name.replacingOccurrences(of: " (copie)", with: "").replacingOccurrences(of: " (copy)", with: "")] ?? ("6B6875", "2B2A31")
    }

    /// Ligne d'un profil. `dot` : pastille de couleurs (profils d'appareil) ; sinon pictogramme micro.
    private func profileRow(_ name: String, on: Bool, meta: String?, dot: (String, String)?, load: @escaping () -> Void) -> some View {
        Button(action: load) {
            HStack(spacing: 14) {
                if let dot {
                    Canvas { ctx, size in
                        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: dot.1)))
                        var half = Path()
                        half.move(to: .zero)
                        half.addLine(to: CGPoint(x: size.width, y: 0))
                        half.addLine(to: CGPoint(x: 0, y: size.height))
                        half.closeSubpath()
                        ctx.fill(half, with: .color(Color(hex: dot.0)))
                    }
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line2, lineWidth: 1) }
                } else {
                    Icon(d: Glyph.mic, size: 20, lineWidth: 1.7)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).mText(14, .semibold).lineLimit(1)
                    if let meta, !meta.isEmpty { Text(meta).mText(12).foregroundStyle(p.txt2) }
                }
                Spacer(minLength: 8)
                Text(on ? L("Chargé", "Loaded") : L("Charger", "Load")).mText(12, .semibold).foregroundStyle(on ? p.accTxt : p.txt2)
            }
            .padding(.horizontal, 12)
            .frame(height: 55)
            .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? p.accSoft : .clear) }
            .overlay(alignment: .top) { Rectangle().fill(p.line).frame(height: 1).padding(.horizontal, 8) }
            .padding(.top, 1)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(on ? L("\(name), chargé", "\(name), loaded") : L("Charger \(name)", "Load \(name)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
