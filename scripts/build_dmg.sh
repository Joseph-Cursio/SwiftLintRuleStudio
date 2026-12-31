#!/usr/bin/env bash
set -euo pipefail

# Builds SwiftLintRuleStudio.app and packs it into a disk image to download:
#
#   scripts/build_dmg.sh           for a release: signed, notarized by Apple and stapled
#   scripts/build_dmg.sh --test    to try the packaging: ad-hoc signed, so other Macs block it
#
# A release needs, once per Mac:
#   - a "Developer ID Application" certificate with its private key in the keychain
#     (Xcode > Settings > your Apple account > Manage Certificates)
#   - the notary service's sign-in, saved under a name. It asks for an app-specific password:
#       xcrun notarytool store-credentials RuleStudio --apple-id <Apple Account> --team-id <team>
#
# SIGNING_IDENTITY and NOTARY_PROFILE override the certificate and that name.

cd "$(dirname "${BASH_SOURCE[0]}")/.."

APP_NAME="SwiftLintRuleStudio"
VOLUME_NAME="SwiftLint Rule Studio"
NOTARY_PROFILE="${NOTARY_PROFILE:-RuleStudio}"
OUTPUT="build/dmg"

fail() { echo "error: $*" >&2; exit 1; }
step() { echo "==> $*"; }

TEST_ONLY=false
case "${1:-}" in
    "") ;;
    --test) TEST_ONLY=true ;;
    *) fail "unknown option $1 (only --test)" ;;
esac

# Everything that can stop a release is checked before the build, which takes minutes.
if $TEST_ONLY; then
    IDENTITY="-"
    SIGN_FLAGS=(--timestamp=none)
else
    IDENTITY="${SIGNING_IDENTITY:-}"
    if [[ -z "$IDENTITY" ]]; then
        # By hash, as two certificates can have the same name. A revoked one has more after its name.
        FOUND="$(security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \(.*"Developer ID Application: .*"\)$/\1/p')"
        [[ -n "$FOUND" ]] || fail "no Developer ID Application certificate in the keychain (or use --test)"
        [[ "$(wc -l <<< "$FOUND")" -eq 1 ]] || fail "several certificates, so set SIGNING_IDENTITY to the long code of one:
$FOUND"
        IDENTITY="${FOUND%% *}"
    fi
    SIGN_FLAGS=(--timestamp)
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" > /dev/null \
        || fail "no working notary sign-in named $NOTARY_PROFILE (see the top of this script)"
    [[ -z "$(git status --porcelain)" ]] || fail "uncommitted changes: a release is built from a commit"
fi

rm -rf "$OUTPUT"
mkdir -p "$OUTPUT/image"

step "Building"
# Without the base entitlements: they hold get-task-allow, which Apple won't notarize.
xcodebuild build -quiet -scheme "$APP_NAME" -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath "$OUTPUT/DerivedData" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

APP="$OUTPUT/image/$APP_NAME.app"
ditto "$OUTPUT/DerivedData/Build/Products/Release/$APP_NAME.app" "$APP"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="$OUTPUT/$APP_NAME-$VERSION.dmg"
# Not a name that could be uploaded by mistake.
if $TEST_ONLY; then DMG="$OUTPUT/$APP_NAME-$VERSION-test-only.dmg"; fi

step "Signing $VERSION"
codesign --force --options runtime "${SIGN_FLAGS[@]}" --sign "$IDENTITY" "$APP"
codesign --verify --strict --deep "$APP"
[[ "$(lipo -archs "$APP/Contents/MacOS/$APP_NAME")" == *x86_64*arm64* ]] || fail "not built for both Intel and Apple silicon"
if codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q get-task-allow; then
    fail "the app still has the get-task-allow entitlement"
fi

notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json \
        | tee "$OUTPUT/notary.json"
    echo
    # A refusal doesn't make notarytool fail.
    [[ "$(plutil -extract status raw "$OUTPUT/notary.json")" == "Accepted" ]] || fail \
        "Apple refused $1. For why: xcrun notarytool log $(plutil -extract id raw "$OUTPUT/notary.json") --keychain-profile $NOTARY_PROFILE"
}

# The app gets a ticket of its own, so that it opens without a network once it's out of the image.
if ! $TEST_ONLY; then
    step "Notarizing the app"
    ditto -c -k --keepParent "$APP" "$OUTPUT/app.zip"
    notarize "$OUTPUT/app.zip"
    xcrun stapler staple "$APP"
fi

step "Making the disk image"
ln -s /Applications "$OUTPUT/image/Applications"
hdiutil create -quiet -volname "$VOLUME_NAME" -srcfolder "$OUTPUT/image" -fs HFS+ -format UDZO -ov "$DMG"

if $TEST_ONLY; then
    step "Made $DMG for testing only: other Macs will block it"
else
    codesign "${SIGN_FLAGS[@]}" --sign "$IDENTITY" "$DMG"
    step "Notarizing the disk image"
    notarize "$DMG"
    xcrun stapler staple "$DMG"
    # What another Mac checks when someone opens the download.
    spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
    spctl --assess --type execute --verbose=2 "$APP"
    step "Ready to release: $DMG, from $(git rev-parse --short HEAD)"
fi
shasum -a 256 "$DMG"
