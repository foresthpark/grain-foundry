#!/bin/zsh
# Builds a signed, notarized, stapled dist/GrainFoundry-<version>.dmg ready to publish.
# Needs the Developer ID certificate in the keychain and notary credentials saved once with:
#   xcrun notarytool store-credentials grain-foundry --apple-id <email> --team-id BZMSX27ZQ6
set -euo pipefail
cd "${0:A:h}/.."

export VERSION="${VERSION:?set VERSION, e.g. VERSION=1.0.0}"
IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Double Tree Studio INC. (BZMSX27ZQ6)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-grain-foundry}"
APP="dist/Grain Foundry.app"
DMG="dist/GrainFoundry-$VERSION.dmg"

./scripts/build-app.sh

# Notarization requires the hardened runtime and a secure timestamp.
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

# The app beside an Applications shortcut: installing is one drag.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Grain Foundry.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Grain Foundry" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
echo "Ready: $DMG"
