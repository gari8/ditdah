#!/usr/bin/env bash
# Builds a distributable DMG: Developer ID signature (hardened runtime), notarized and stapled.
#
# One-time setup:
#   1. A "Developer ID Application" certificate in your login keychain
#      (Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application).
#   2. Notary credentials saved in the keychain under a profile name:
#        xcrun notarytool store-credentials ditdah-notary --apple-id <apple id> --team-id <team id>
#      (it asks for an app-specific password from account.apple.com)
#
# Usage:
#   scripts/release.sh                 # sign + notarize + staple
#   SKIP_NOTARIZE=1 scripts/release.sh # sign only (or ad-hoc if no Developer ID), for testing
#
# Env: SIGN_IDENTITY (default: first "Developer ID Application" identity), NOTARY_PROFILE (default: ditdah-notary)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(sed -n 's/^VERSION="\(.*\)"/\1/p' scripts/bundle.sh)"
NOTARY_PROFILE="${NOTARY_PROFILE:-ditdah-notary}"
APP="build/Ditdah.app"
DMG="build/Ditdah-${VERSION}.dmg"

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi

scripts/bundle.sh release >/dev/null

if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "Signing with: $SIGN_IDENTITY"
  codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP"
else
  echo "No Developer ID Application identity found: ad-hoc signing (not notarizable)." >&2
  [[ -n "${SKIP_NOTARIZE:-}" ]] || { echo "Set SKIP_NOTARIZE=1 to build an unsigned test DMG." >&2; exit 1; }
fi
codesign --verify --strict --verbose=2 "$APP"

# DMG with the app and a shortcut to /Applications.
STAGE="build/dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Ditdah" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
[[ -n "$SIGN_IDENTITY" ]] && codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"

if [[ -z "${SKIP_NOTARIZE:-}" ]]; then
  echo "Submitting to Apple notary service (profile: $NOTARY_PROFILE)…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi

shasum -a 256 "$DMG"
echo "$DMG"
