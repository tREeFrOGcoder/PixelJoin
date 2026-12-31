#!/bin/bash
# Build locally with Xcode automatic signing. No saved device, signing or account credentials.
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:-install}"
case "$mode" in
    install|--build-only) ;;
    *) echo "Usage: ./install.sh [--build-only]" >&2; exit 2 ;;
esac
fail() { printf '%s\n' "$*" >&2; exit 1; }

team="${DEVELOPMENT_TEAM:-}"
if [[ -z "$team" ]]; then
    count=$(security find-identity -v -p codesigning | grep -c '"Apple Development:' || true)
    [[ "$count" = 1 ]] || fail 'Choose a team in Xcode first, or pass DEVELOPMENT_TEAM explicitly.'
    team=$(security find-certificate -c 'Apple Development' -p |
        openssl x509 -noout -subject -nameopt multiline |
        awk -F ' = ' '/organizationalUnitName/{print $NF}')
fi
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || fail 'Cannot identify the signing team. Select it in Xcode.'

phone="${DEVICE_ID:-}"
if [[ "$mode" = install && -z "$phone" ]]; then
    phones=$(xcrun devicectl list devices \
        --filter "Platform = 'iOS' AND Fidelity = 'physical' AND NOT State CONTAINS 'unavailable'" \
        --columns Identifier --hide-default-columns --hide-headers |
        awk 'length($1) >= 20 && $1 ~ /^[0-9A-Fa-f-]+$/ {print $1}')
    [[ -n "$phones" && "$phones" != *$'\n'* ]] ||
        fail 'Connect one paired and unlocked iPhone, or specify DEVICE_ID.'
    phone=$phones
fi

bundle="${PIXELJOIN_BUNDLE_ID:-io.github.treefrogcoder.PixelJoin}"
[[ "$bundle" =~ ^[a-zA-Z0-9.-]+$ ]] || fail 'Invalid bundle identifier.'
work="$HOME/Library/Caches/PixelJoin-Xcode"
mkdir -p "$work"
echo 'Building PixelJoin with Xcode automatic signing…'
xcodebuild -project PixelJoin.xcodeproj -scheme PixelJoin -configuration Release \
    -destination generic/platform=iOS -derivedDataPath "$work/DerivedData" \
    -allowProvisioningUpdates DEVELOPMENT_TEAM="$team" PRODUCT_BUNDLE_IDENTIFIER="$bundle" \
    build > "$work/build.log" 2>&1 || {
        tail -n 18 "$work/build.log" >&2
        fail "Build failed. See $work/build.log"
    }
app="$work/DerivedData/Build/Products/Release-iphoneos/PixelJoin.app"
codesign --verify --strict --deep "$app"
expires=$(security cms -D -i "$app/embedded.mobileprovision" | plutil -extract ExpirationDate raw -o - -)
printf 'Signed. Profile expires %s\n' "$expires"
if [[ "$mode" = install ]]; then
    xcrun devicectl device install app --device "$phone" "$app" --timeout 120 >"$work/install.log" 2>&1 ||
        fail "Installation failed. Unlock the phone and check $work/install.log"
    xcrun devicectl device info apps --device "$phone" --bundle-id "$bundle" --timeout 35 | grep -F "$bundle"
fi
