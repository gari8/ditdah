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
# Env:
#   VERSION         (default: the one in scripts/bundle.sh)
#   SIGN_IDENTITY   (default: first "Developer ID Application" identity in the keychain search list)
#   NOTARY_PROFILE  (default: ditdah-notary), or for CI without a saved profile:
#   APPLE_ID, APPLE_APP_PASSWORD, APPLE_TEAM_ID
set -euo pipefail
cd "$(dirname "$0")/.."

export VERSION="${VERSION:-$(sed -n 's/^VERSION="\${VERSION:-\([^}]*\)}".*/\1/p' scripts/bundle.sh)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-ditdah-notary}"
APP="build/Ditdah.app"
DMG="build/Ditdah-${VERSION}.dmg"

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi

scripts/bundle.sh release >/dev/null

if [[ -n "$SIGN_IDENTITY" ]]; then
  if [[ -n "${CI:-}" ]]; then echo "Signing with Developer ID Application"; else echo "Signing with: $SIGN_IDENTITY"; fi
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
  if [[ -n "${APPLE_ID:-}" ]]; then
    echo "Submitting to Apple notary service (Apple ID)…"
    NOTARY_AUTH=(--apple-id "$APPLE_ID" --password "$APPLE_APP_PASSWORD" --team-id "$APPLE_TEAM_ID")
  else
    echo "Submitting to Apple notary service (profile: $NOTARY_PROFILE)…"
    NOTARY_AUTH=(--keychain-profile "$NOTARY_PROFILE")
  fi
  xcrun notarytool submit "$DMG" "${NOTARY_AUTH[@]}" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi

shasum -a 256 "$DMG"
echo "$DMG"
