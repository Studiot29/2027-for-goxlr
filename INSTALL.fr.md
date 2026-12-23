# 2027 for GoXLR 1.0.0 : installation

Pour Mac à puce Apple (M1 et suivants), macOS 27 ou plus récent. L'app ne tourne pas sur un Mac Intel.

## Installer

1. Ouvrez `2027-for-GoXLR-1.0.0.dmg`.
2. Glissez « 2027 for GoXLR » sur le dossier Applications.
3. Éjectez le disque « 2027 for GoXLR », puis lancez l'app depuis Applications (pas depuis le disque).

## Premier lancement

L'app n'est pas notarisée par Apple (pas de compte développeur pour l'instant). Au premier lancement, macOS refuse de l'ouvrir :

1. Double-cliquez sur l'app, puis fermez le message d'avertissement (bouton « Terminé », pas « Placer dans la corbeille »).
2. Ouvrez Réglages Système > Confidentialité et sécurité.
3. En bas de la page, à la ligne « 2027 for GoXLR a été bloquée », cliquez sur « Ouvrir quand même », puis confirmez avec votre mot de passe ou Touch ID.

C'est à faire une seule fois. Si macOS demande l'accès au micro, acceptez : le moteur lit les entrées audio de la GoXLR.

Si l'app s'ouvre mais affiche « Le moteur ne répond pas », ouvrez le Terminal et tapez cette ligne, puis relancez l'app :

    xattr -dr com.apple.quarantine "/Applications/2027 for GoXLR.app"

## Ce que fait l'app

Elle règle une GoXLR ou une GoXLR Mini branchée en USB : volumes et faders, coupure du micro, routage, réglages du micro, éclairage, profils. Deux interfaces au choix, Miroir et Studio.

Elle contient son moteur, GoXLR Utility (logiciel libre, licence MIT), qui parle à l'appareil. À l'ouverture, si GoXLR Utility tourne déjà sur le Mac, l'app s'en sert et ne lance rien. Sinon elle lance le sien et l'arrête quand vous quittez l'app.

Une icône reste dans la barre des menus : état de l'appareil, couper ou rouvrir le micro, rouvrir la fenêtre, quitter. Fermer la fenêtre ne quitte pas l'app.

L'app ne s'ouvre pas toute seule à l'ouverture de session et ne met jamais à jour le micrologiciel de l'appareil. Seul accès à Internet : le moteur consulte la liste des versions de micrologiciel sur le site de GoXLR Utility.

Application indépendante, non affiliée à TC-Helicon ni à Music Tribe. GoXLR est une marque de son propriétaire.

## Retirer l'app

1. Quittez l'app (barre des menus > Quitter 2027 for GoXLR).
2. Mettez « 2027 for GoXLR » du dossier Applications à la corbeille.

Vos profils et les réglages du moteur restent dans `~/Library/Application Support/org.GoXLR-on-Linux.GoXLR-Utility/` : gardez ce dossier si vous utilisez encore GoXLR Utility, supprimez-le sinon. Les préférences de l'app se retirent avec :

    defaults delete fr.studio.2027-for-goxlr
