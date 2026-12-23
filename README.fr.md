# 2027 for GoXLR

Une app macOS native pour piloter une GoXLR Mini. La GoXLR n'a jamais eu d'app Mac officielle ; celle-ci lui donne une interface de 2027, posée sur le moteur libre [GoXLR Utility](https://github.com/GoXLR-on-Linux/goxlr-utility).

GoXLR Utility marche déjà seul sur macOS : le projet publie des paquets pour Mac, que son README dit encore expérimentaux. Si son interface web vous suffit, prenez le leur. Cette app ajoute une interface Mac native et n'installe rien avec des droits administrateur.

Projet indépendant, non affilié à TC-Helicon, à Music Tribe ni à l'équipe de GoXLR Utility. GoXLR est une marque de son propriétaire.

[English](README.md)

## Ce qu'elle fait

- Faders et volumes, boutons mute, Cough et Bleep
- Micro : type, gain, noise gate, compresseur, égaliseur, de-esser, retour casque, niveau en direct
- Table de routage
- Éclairage : faders, boutons, couleurs
- Profils et profils micro : charger, enregistrer, dupliquer
- Une icône dans la barre des menus pour couper le micro et rouvrir la fenêtre

Trois interfaces, sur le même cœur :

- **Miroir** dessine l'appareil lui-même. Ce que vous voyez à l'écran est ce qui est sur votre bureau.
- **Studio** est une table de mixage classique.
- **Classique** ouvre l'interface web de GoXLR Utility dans le navigateur.

L'app est en français et en anglais.

## État

Version 1.0.0. À lire avant d'installer.

| | |
|---|---|
| Testée sur | Une GoXLR Mini, firmware 1.2.1.49, un Mac à puce Apple, macOS 27 |
| Pas testée | La grande GoXLR, un autre Mac |
| Pas prise en charge | Mac Intel, macOS avant la version 27 |
| Signature | Ad hoc. L'app n'est pas notarisée par Apple, macOS bloque donc le premier lancement. Voir [INSTALL.fr.md](INSTALL.fr.md) |

Limites connues :

- L'app ne met jamais à jour le firmware. Aucune commande de firmware n'existe dans le code.
- L'app règle l'appareil. Elle n'ajoute pas les sorties audio séparées (System, Chat, Music, Game) que crée le pilote Windows. macOS voit la GoXLR comme une seule carte son.
- Le sampler et les effets de voix sont ceux de la grande GoXLR : ils ne sont pas dans cette version.

## Installer

Téléchargez le DMG depuis la page Releases et suivez [INSTALL.fr.md](INSTALL.fr.md).

## Comment ça marche

L'app contient le démon GoXLR Utility (v1.2.4, licence MIT) avec un petit patch pour macOS. Le démon parle à l'appareil en USB. L'app parle au démon par son API locale HTTP et WebSocket, port 14564. Si GoXLR Utility tourne déjà, l'app s'en sert et ne lance rien. Sinon elle lance le sien et l'arrête quand vous quittez.

Le patch permet à l'appareil de démarrer sur macOS sans droits root. Il est dans [`engine/`](engine/), avec la raison de chaque changement.

Notes techniques : [docs/ARCHITECTURE.fr.md](docs/ARCHITECTURE.fr.md). Compiler depuis la source : voir [README.md](README.md#build-from-source).

## L'IA

Cette app a été écrite avec Claude Fable 5.2 (Anthropic), dirigée et testée par un humain sur une vraie GoXLR Mini.

GoXLR Utility n'accepte ni code ni message générés par IA ([leur règle](https://github.com/GoXLR-on-Linux/goxlr-utility/blob/main/AI_POLICY.md)). Merci de la respecter : ne proposez pas de code de ce dépôt à leur projet, et ne leur demandez pas d'aide pour cette app. Ouvrez un ticket ici.

## Licence et remerciements

- Cette app : MIT, Copyright (c) 2026 Matthias, Studio T2.9. Voir [LICENSE](LICENSE).
- GoXLR Utility : MIT, Copyright (c) 2022 - 2024 Craig McLure, Nathan Adams. Le texte complet, et l'autorisation de Music Tribe qui l'accompagne, sont affichés dans l'app (Licences) et livrés dans le bundle.
- Crates Rust du moteur : [engine/THIRD-PARTY-RUST-CRATES.md](engine/THIRD-PARTY-RUST-CRATES.md).

Merci à l'équipe de GoXLR Utility. Sans son travail sur le protocole, cette app n'existerait pas.
