#!/bin/bash
# Builds the release app for the iPhone and the iPad, and makes an .ipa file without a signature in dist/.
#
#   bash package-ios.sh <version>
#
# <version>   X.Y.Z or X.Y.Z-rc.N, which is the release's tag without the "v".
#
# iOS installs the file only after somebody signed it for their own device. It needs no Apple account here.

set -euo pipefail
cd "$(dirname "$0")"

fail() {
    echo "package-ios.sh: $*" >&2
    exit 1
}

# The same versions and build numbers as in package.sh.
VERSION=${1-}
[[ $VERSION =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)(-rc\.[0-9]+)?$ ]] ||
    fail "the version must be X.Y.Z or X.Y.Z-rc.N, not \"$VERSION\""
MAJOR=$((10#${BASH_REMATCH[1]})) MINOR=$((10#${BASH_REMATCH[2]})) PATCH=$((10#${BASH_REMATCH[3]}))
[ "$MINOR" -lt 100 ] && [ "$PATCH" -lt 100 ] || fail "the second and third number must be below 100"
BUILD=$((MAJOR * 10000 + MINOR * 100 + PATCH))
[ "$BUILD" -gt 0 ] || BUILD=1

NAME=$(sed -n 's/^APP_NAME = //p' Config/Project.xcconfig)
[ -n "$NAME" ] || fail "Config/Project.xcconfig has no APP_NAME"
OLDEST=$(sed -n 's/^IPHONEOS_DEPLOYMENT_TARGET = //p' Config/iOS.xcconfig)
APP="DerivedData/PackageiOS/Build/Products/Release-iphoneos/$NAME.app"
RESULT="dist/ClassAppTriage-$VERSION-ios.ipa"

WORK=$(mktemp -d)
trap 'rm -rf "${WORK:?}"' EXIT
rm -f "$RESULT"

echo "== Build $VERSION ($BUILD)"
rm -rf "$APP"
xcodebuild build -quiet -project ClassAppTriage.xcodeproj -scheme ClassAppTriageiOS -configuration Release \
    -derivedDataPath DerivedData/PackageiOS -destination 'generic/platform=iOS' \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM=

echo "== Make the .ipa file"
mkdir "$WORK/Payload"
ditto "$APP" "$WORK/Payload/$NAME.app"
ditto -c -k --norsrc --noextattr --keepParent "$WORK/Payload" "$WORK/app.ipa"

echo "== Check the app in the file"
ditto -x -k "$WORK/app.ipa" "$WORK/unpacked"
PACKED="$WORK/unpacked/Payload/$NAME.app"
is() { # <what> <is> <should be>
    [ "$2" = "$3" ] || fail "$1 is \"$2\", not \"$3\""
    echo "ok  $1: $2"
}
info() { plutil -extract "$1" raw "$PACKED/Info.plist"; }
is "version" "$(info CFBundleShortVersionString)" "$VERSION"
is "build" "$(info CFBundleVersion)" "$BUILD"
is "bundle ID" "$(info CFBundleIdentifier)" com.rrgmc.classapptriage
is "oldest iOS" "$(info MinimumOSVersion)" "$OLDEST"
is "architectures" "$(lipo -archs "$PACKED/$NAME" | xargs)" arm64
[ -f "$PACKED/PrivacyInfo.xcprivacy" ] || fail "the privacy manifest is missing"
echo "ok  privacy manifest"
# Nothing of whoever built it, such as the team or the devices in a profile.
[ ! -e "$PACKED/embedded.mobileprovision" ] && [ ! -e "$PACKED/_CodeSignature" ] || fail "the app is signed"
echo "ok  no signature and no profile"

mkdir -p dist
mv "$WORK/app.ipa" "$RESULT"
echo
echo "Made apple/$RESULT"
echo "It has no signature. Sign it for your own device to install it."
