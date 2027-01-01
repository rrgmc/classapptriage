#!/bin/bash
# Builds the release app for Apple silicon and Intel, signs it, checks it, and makes a disk image in dist/.
#
#   bash package.sh <version> [<identity>]
#
# <version>   X.Y.Z or X.Y.Z-rc.N, which is the release's tag without the "v".
# <identity>  The certificate to sign with, such as "Developer ID Application". Without it, or with "-",
#             the app is signed ad hoc: good for a test, and other Macs block it.
#
# With an identity, Apple also notarizes the disk image when these variables hold an App Store Connect API
# key: NOTARY_KEY (the path of the .p8 file), NOTARY_KEY_ID and NOTARY_ISSUER.

set -euo pipefail
cd "$(dirname "$0")"

fail() {
    echo "package.sh: $*" >&2
    exit 1
}

VERSION=${1-}
IDENTITY=${2:--}
[[ $VERSION =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)(-rc\.[0-9]+)?$ ]] ||
    fail "the version must be X.Y.Z or X.Y.Z-rc.N, not \"$VERSION\""
MAJOR=$((10#${BASH_REMATCH[1]})) MINOR=$((10#${BASH_REMATCH[2]})) PATCH=$((10#${BASH_REMATCH[3]}))
# The same number as the versionCode of the Android app. It must grow with each version.
[ "$MINOR" -lt 100 ] && [ "$PATCH" -lt 100 ] || fail "the second and third number must be below 100"
BUILD=$((MAJOR * 10000 + MINOR * 100 + PATCH))
[ "$BUILD" -gt 0 ] || BUILD=1

NOTARIZE=no
if [ -n "${NOTARY_KEY-}${NOTARY_KEY_ID-}${NOTARY_ISSUER-}" ]; then
    [ -n "${NOTARY_KEY-}" ] && [ -n "${NOTARY_KEY_ID-}" ] && [ -n "${NOTARY_ISSUER-}" ] ||
        fail "set all of NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER, or none"
    [ -f "$NOTARY_KEY" ] || fail "NOTARY_KEY names no file"
    [ "$IDENTITY" != - ] || fail "Apple notarizes no app that is signed ad hoc: give an identity"
    NOTARIZE=yes
fi

NAME=$(sed -n 's/^APP_NAME = //p' Config/Project.xcconfig)
[ -n "$NAME" ] || fail "Config/Project.xcconfig has no APP_NAME"
ENTITLEMENTS=Config/Mac.entitlements
APP="DerivedData/Package/Build/Products/Release/$NAME.app"
RESULT="dist/ClassAppTriage-$VERSION-mac.dmg"

WORK=$(mktemp -d)
IMAGE="$WORK/$(basename "$RESULT")" # it goes to dist/ when all checks passed
rm -f "$RESULT"
cleanup() {
    if [ -d "$WORK/mounted/$NAME.app" ]; then hdiutil detach "$WORK/mounted" -force -quiet || true; fi
    rm -rf "${WORK:?}"
}
trap cleanup EXIT

echo "== Build $VERSION ($BUILD)"
# Signs ad hoc here, whatever Local.xcconfig says, and without the entitlement for debuggers.
rm -rf "$APP"
xcodebuild build -quiet -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -configuration Release \
    -derivedDataPath DerivedData/Package -destination 'generic/platform=macOS' \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

echo "== Sign"
# Apple's time stamp is needed to notarize. An ad hoc signature cannot have one.
SIGN=(codesign --force --sign "$IDENTITY")
[ "$IDENTITY" = - ] || SIGN+=(--timestamp)
"${SIGN[@]}" --options runtime --entitlements "$ENTITLEMENTS" "$APP"

echo "== Make the disk image"
mkdir -p "$WORK/content" "$WORK/mounted"
ditto "$APP" "$WORK/content/$NAME.app"
ln -s /Applications "$WORK/content/Applications"
attempt=1
until hdiutil create -quiet -ov -volname "$NAME" -srcfolder "$WORK/content" -fs HFS+ -format UDZO "$IMAGE"; do
    [ "$attempt" -lt 4 ] || fail "hdiutil made no disk image"
    attempt=$((attempt + 1)) # it can fail with "Resource busy"
    sleep 5
done
[ "$IDENTITY" = - ] || "${SIGN[@]}" "$IMAGE"

echo "== Check the app in the disk image"
hdiutil attach "$IMAGE" -quiet -readonly -nobrowse -noautoopen -mountpoint "$WORK/mounted"
PACKED="$WORK/mounted/$NAME.app"
is() { # <what> <is> <should be>
    [ "$2" = "$3" ] || fail "$1 is \"$2\", not \"$3\""
    echo "ok  $1: $2"
}
info() { plutil -extract "$1" raw "$PACKED/Contents/Info.plist"; }
sorted() { plutil -convert json -o - "$1" | python3 -c 'import json, sys; print(json.dumps(json.load(sys.stdin), sort_keys=True))'; }
is "version" "$(info CFBundleShortVersionString)" "$VERSION"
is "build" "$(info CFBundleVersion)" "$BUILD"
is "bundle ID" "$(info CFBundleIdentifier)" com.rrgmc.classapptriage
is "architectures" "$(lipo -archs "$PACKED/Contents/MacOS/$NAME" | tr ' ' '\n' | sort | xargs)" "arm64 x86_64"
is "link" "$(readlink "$WORK/mounted/Applications")" /Applications
codesign --verify --deep --strict "$PACKED"
echo "ok  signature"
for arch in arm64 x86_64; do
    codesign --display --verbose=2 --arch "$arch" "$PACKED" > "$WORK/signature" 2>&1
    grep -q '^CodeDirectory .*flags=0x[0-9a-f]*(.*runtime.*)' "$WORK/signature" ||
        fail "the hardened runtime is off for $arch"
    codesign --display --entitlements - --xml --arch "$arch" "$PACKED" > "$WORK/entitlements" 2> /dev/null
    is "hardened runtime on, entitlements for $arch" "$(sorted "$WORK/entitlements")" "$(sorted "$ENTITLEMENTS")"
done
hdiutil detach "$WORK/mounted" -quiet || { sleep 5; hdiutil detach "$WORK/mounted" -force -quiet; }

if [ "$NOTARIZE" = yes ]; then
    echo "== Notarize"
    notary() {
        xcrun notarytool "$@" --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"
    }
    # notarytool can end without an error for an app that Apple rejected, so read its answer.
    notary submit "$IMAGE" --wait --timeout 45m --output-format json > "$WORK/answer" || true
    status=$(plutil -extract status raw "$WORK/answer" 2> /dev/null) || status="no answer"
    if [ "$status" != Accepted ]; then
        if id=$(plutil -extract id raw "$WORK/answer" 2> /dev/null); then notary log "$id" >&2 || true; fi
        fail "Apple did not notarize the disk image: $status"
    fi
    attempt=1
    until xcrun stapler staple "$IMAGE"; do # Apple's server can have the ticket a moment later
        [ "$attempt" -lt 5 ] || fail "the ticket could not be attached"
        attempt=$((attempt + 1))
        sleep 20
    done
    xcrun stapler validate "$IMAGE"
    spctl --assess --type open --context context:primary-signature --verbose "$IMAGE"
fi

mkdir -p dist
mv "$IMAGE" "$RESULT"
echo
echo "Made apple/$RESULT"
if [ "$IDENTITY" = - ]; then
    echo "NOT FOR A RELEASE: it is signed ad hoc and not notarized. Other Macs block the app."
elif [ "$NOTARIZE" = no ]; then
    echo "NOT FOR A RELEASE: it is signed, but not notarized. Other Macs block the app."
else
    echo "It is signed and notarized."
fi
