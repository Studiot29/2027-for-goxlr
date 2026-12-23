import AppKit

// Point d'entrée. Deux modes sans fenêtre servent aux vérifications :
// - `GOXLR2027_CAPTURE=/dossier` : rend les écrans de Miroir et de Studio en PNG puis quitte
//   (en français ; `GOXLR2027_LANGUE=en` les rend en anglais) ;
// - `GOXLR2027_AUTOTEST=1` : vérifie les gestes de l'interface sur un état figé, sans moteur.

@MainActor
private func headless(_ body: @escaping @MainActor () async -> Int32) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    Task { @MainActor in
        exit(await body())
    }
    app.run()
    exit(0)
}

let environment = ProcessInfo.processInfo.environment
// Langue : `GOXLR2027_LANGUE=fr|en|auto` l'impose ; sans elle, captures et autotest restent en français.
LanguageSetting.start(headless: environment["GOXLR2027_CAPTURE"] != nil || environment["GOXLR2027_AUTOTEST"] != nil)
if let directory = environment["GOXLR2027_CAPTURE"] {
    headless { await Capture.run(directory: directory) }
} else if environment["GOXLR2027_AUTOTEST"] != nil {
    headless { await Autotest.run() }
} else {
    GoXLR2027App.main()
}
