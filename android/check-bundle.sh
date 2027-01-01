#!/bin/bash
# Checks that a bundle for Google Play is signed, and with the same key as the APK of the release.
#
#   bash check-bundle.sh <apk> <aab>
#
# Needs ANDROID_HOME, and the Java tools on the PATH.

set -euo pipefail

fail() {
    echo "::error::check-bundle.sh: $*" >&2
    exit 1
}

[ $# -eq 2 ] || fail "give the APK and the bundle"
APK=$1 BUNDLE=$2
for file in "$APK" "$BUNDLE"; do [ -f "$file" ] || fail "no file $file"; done

apksigner=$(printf '%s\n' "${ANDROID_HOME:?}"/build-tools/*/apksigner | sort -V | tail -n 1)
apk_certificates=$("$apksigner" verify --print-certs "$APK") || fail "the APK has no valid signature"
# Older tools print "Signer #1 certificate", newer ones also the version of the signature.
apk_key=$(sed -n 's/.*certificate SHA-256 digest: //p' <<< "$apk_certificates" | sort -u)

# jarsigner also succeeds for a file without a signature, so its words count.
result=$(LC_ALL=C jarsigner -J-Duser.language=en -verify "$BUNDLE" 2>&1) || fail "the bundle's signature is broken"
grep -q '^jar verified' <<< "$result" || fail "the bundle is not signed"
bundle_certificates=$(LC_ALL=C keytool -J-Duser.language=en -printcert -jarfile "$BUNDLE")
bundle_key=$(sed -n 's/.*SHA256: //p' <<< "$bundle_certificates" | tr -d ':' | tr 'A-F' 'a-f' | sort -u)

[[ $apk_key =~ ^[0-9a-f]{64}$ ]] || fail "the APK must have one key"
[ "$apk_key" = "$bundle_key" ] || fail "the bundle has the key ${bundle_key:-(none)}, and the APK has $apk_key"
if grep -q 'CN=Android Debug' <<< "$bundle_certificates"; then fail "the bundle is signed with a debug key"; fi
echo "The bundle has the key of the APK: $apk_key"
