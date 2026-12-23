# GoXLRMac : le cœur de l'app

Paquet SwiftPM sans dépendance externe (Foundation, Observation, SwiftUI). Il parle au moteur
GoXLR Utility déjà lancé sur la machine (`http://localhost:14564`) ; il ne touche jamais l'USB.

## Architecture

```
Interfaces SwiftUI (Miroir, Studio, Apercu)
        │ lisent                    │ appellent
        ▼                           ▼
   GoXLRStore (@MainActor, @Observable)          état typé, connexion, actions
        │
        ├── DaemonSocket (actor)     WS /api/websocket : état initial, patchs, requêtes à id
        └── DaemonHTTPClient         GET /api/get-devices, POST /api/command (secours)
```

| Fichier (`Sources/GoXLRKit/`) | Rôle |
|---|---|
| `JSONValue.swift` | Valeur JSON générique : l'état brut sur lequel les patchs s'appliquent |
| `JSONPatch.swift` | JSON Pointer et JSON Patch (RFC 6902 : add, remove, replace, move, copy, test), atomique |
| `Types.swift` | Énumérations du moteur (valeur brute = nom de la variante Rust), `EnumMap` |
| `Model.swift` | `DaemonStatus`, `MixerStatus`… fidèles au JSON de `get-devices` |
| `Commands.swift` | `GoXLRCommand` (62 commandes de la Mini), `DaemonRequest`, `DaemonResponse`, `GoXLRError` |
| `Conversions.swift` | Positions de liste → vraies valeurs (compresseur, gate), bornes, égaliseur, couleurs |
| `Capabilities.swift` | `DeviceCapabilities` : ce que l'appareil et son firmware savent faire |
| `DaemonClient.swift` | `DaemonEndpoint`, `DaemonHTTPClient`, `DaemonSocket` |
| `GoXLRStore.swift` | Le magasin observable |

Circuit de l'état : le magasin garde l'état en JSON brut, y applique chaque patch reçu, puis le
redécode en `DaemonStatus`. Une commande ne modifie rien localement : le nouvel état revient par
patch. Si un patch ne s'applique pas, ou toutes les 10 s par contrôle, l'état complet est relu.
Si le moteur disparaît, le magasin passe en `.disconnected` et réessaie toutes les 2 s.

Aucune commande de firmware n'existe dans ce paquet (ni `RunFirmwareUpdate`, ni l'envoi de fichier).

## Compiler et tester

```sh
cd app
swift build
swift test                       # 78 tests, sans moteur ni appareil
swift run Apercu                 # fenêtre de preuve, lecture seule
```

Trois tests comparent le code à la source du moteur dans `../vendor/goxlr-utility` (noms, nombre et types
de champs des commandes, tables du compresseur et du gate).

Essais en direct sur le moteur (aucun n'affiche le numéro de série) :

```sh
swift run EssaiDirect lecture 10     # HTTP + WebSocket, attend un patch (bouger un fader)
swift run EssaiDirect formats        # fait décoder les 62 commandes au moteur en visant un
                                     # appareil qui n'existe pas : aucun réglage touché
swift run EssaiDirect reconnexion 14564 20   # suit l'état de connexion du magasin
swift run EssaiDirect ecriture       # ÉCRIT : couleur 1 du bouton Bleep décalée d'un cran,
                                     # retour par patch vérifié, valeur d'origine remise,
                                     # état complet comparé avant / après
APERCU_CAPTURE=/tmp/apercu.png swift run Apercu   # rend la fenêtre en PNG puis quitte
```

## Assembler l'app installable

```sh
outils/assembler.sh              # dist/2027 for GoXLR.app et dist/2027-for-GoXLR-1.0.0.dmg
```

Le script compile `GoXLR2027` en release, fabrique le bundle (`outils/Info.plist`, icône dessinée par
`outils/icone.swift`), y range le moteur déjà compilé de `../vendor/goxlr-utility/target/release`
(`Contents/Helpers/goxlr-daemon` et `goxlr-defaults`) et ses licences (`Contents/Resources/Licences`),
signe en ad hoc de l'intérieur vers l'extérieur, puis fabrique le DMG. Pas de notarisation.

Le moteur est géré par `Sources/GoXLR2027/Commun/Moteur.swift` (`EngineManager`) : si un moteur répond
déjà sur `localhost:14564`, l'app s'en sert et ne lance rien ; sinon elle lance celui du bundle
(`--http-port 14564 --disable-tray false`), le relance s'il tombe, et l'arrête à la fermeture
(SIGINT) seulement si c'est elle qui l'a lancé. `GOXLR2027_A_SEC=1` interdit aussi tout lancement.
Ses tests (`Tests/GoXLR2027Tests`) utilisent un faux moteur en script, sur un port libre.

## Brancher une interface

```swift
@State private var store = GoXLRStore()

var body: some View {
    Group {
        switch store.availability {
        case .engineUnreachable: Text("Le moteur ne répond pas")
        case .noDevice: Text("Aucune GoXLR branchée")
        case .ready: MixerView(mixer: store.mixer!, store: store)
        }
    }
    .task { store.start() }
}
```

- Lire : `store.mixer` (faders, volumes, routage, micro, éclairage, réglages), `store.profiles`,
  `store.micProfiles`, `store.capabilities`, `store.connection`, `store.lastError`.
- Agir : `store.perform(.setVolume(.music, 128))` depuis un bouton ou un curseur ;
  `try await store.send(...)` quand il faut attendre la réponse. Les commandes que l'appareil ne
  sait pas faire sont refusées avant l'envoi, avec la raison en français.
- Valeurs à table : `CompressorRatio(nearest: 3.2)`, `GateTimes.allValues`, `.milliseconds`, `.ratio`.
- Ne jamais afficher `hardware.serialNumber`.
