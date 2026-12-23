#!/bin/bash
# Assemble « 2027 for GoXLR.app » et son DMG dans app/dist/.
#   outils/assembler.sh          build release, bundle, signature ad hoc, DMG
# Rien n'est installé ni téléchargé ; outils du système seulement (swift, sips, iconutil,
# codesign, hdiutil). Signature ad hoc : pas de compte Apple Developer, pas de notarisation.
set -euo pipefail

NOM="2027 for GoXLR"
VERSION="1.0.0"
IDENTIFIANT="fr.studio.2027-for-goxlr"

APP_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MOTEUR="${GOXLR_UTILITY_DIR:-$APP_DIR/../vendor/goxlr-utility}"
DIST="$APP_DIR/dist"
APP="$DIST/$NOM.app"
DMG="$DIST/2027-for-GoXLR-$VERSION.dmg"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cd "$APP_DIR"

# Le moteur (GoXLR Utility patché, déjà compilé) : le démon, et goxlr-defaults qu'il lance depuis
# son propre dossier pour poser les profils par défaut. goxlr-initialiser n'est pas embarqué : le
# démon ne l'appelle pas, et il demande les droits root.
for binaire in goxlr-daemon goxlr-defaults; do
    [ -x "$MOTEUR/target/release/$binaire" ] || { echo "Moteur manquant : $MOTEUR/target/release/$binaire (cargo build --release)" >&2; exit 1; }
done
# Une bibliothèque hors système ne suivrait pas l'app sur un autre Mac.
if otool -L "$MOTEUR/target/release/goxlr-daemon" "$MOTEUR/target/release/goxlr-defaults" | grep -E '^\s' | grep -vE '^\s+(/System/Library/|/usr/lib/)'; then
    echo "Le moteur dépend d'une bibliothèque hors système (ci-dessus) : à embarquer avant d'assembler." >&2
    exit 1
fi

echo "== Build release"
swift build -c release --product GoXLR2027
BIN="$(swift build -c release --show-bin-path)/GoXLR2027"
[ -x "$BIN" ] || { echo "Binaire introuvable : $BIN" >&2; exit 1; }

echo "== Bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources/Licences"
cp "$BIN" "$APP/Contents/MacOS/GoXLR2027"
cp "$MOTEUR/target/release/goxlr-daemon" "$MOTEUR/target/release/goxlr-defaults" "$APP/Contents/Helpers/"
cp outils/Info.plist "$APP/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$IDENTIFIANT" "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$MOTEUR/LICENSE" "$APP/Contents/Resources/Licences/GoXLR-Utility-LICENSE.txt"
cp "$MOTEUR/LICENSE-3RD-PARTY" "$APP/Contents/Resources/Licences/GoXLR-Utility-LICENSE-3RD-PARTY.txt"

echo "== Icône"
swift outils/icone.swift "$TMP/icone.png"
mkdir "$TMP/AppIcon.iconset"
for taille in 16 32 128 256 512; do
    sips -z "$taille" "$taille" "$TMP/icone.png" --out "$TMP/AppIcon.iconset/icon_${taille}x${taille}.png" >/dev/null
    sips -z "$((taille * 2))" "$((taille * 2))" "$TMP/icone.png" --out "$TMP/AppIcon.iconset/icon_${taille}x${taille}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

echo "== Signature ad hoc (de l'intérieur vers l'extérieur)"
xattr -cr "$APP"
codesign --force --sign - --identifier "$IDENTIFIANT.goxlr-defaults" "$APP/Contents/Helpers/goxlr-defaults"
codesign --force --sign - --identifier "$IDENTIFIANT.goxlr-daemon" "$APP/Contents/Helpers/goxlr-daemon"
codesign --force --sign - --identifier "$IDENTIFIANT" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "== DMG"
mkdir "$TMP/dmg"
cp -R "$APP" "$TMP/dmg/"
ln -s /Applications "$TMP/dmg/Applications"
rm -f "$DMG"
hdiutil create -volname "$NOM" -srcfolder "$TMP/dmg" -fs HFS+ -format ULMO -ov "$DMG" >/dev/null
hdiutil verify "$DMG"

echo "== Fait"
du -sh "$APP" "$DMG"
