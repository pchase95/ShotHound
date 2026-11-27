#!/usr/bin/env bash
# Builds build/ShotHound.app with the Command Line Tools only (no Xcode).
#
# Environment overrides:
#   SDKROOT           SDK path (default: CommandLineTools MacOSX.sdk, else `xcrun --show-sdk-path`)
#   SHOTHOUND_SOURCES  space-separated Swift files to compile instead of Sources/ShotHound/*.swift
#   SKIP_SELFTEST=1   skip the headless --selftest run at the end
set -euo pipefail
cd "$(dirname "$0")"

APP=build/ShotHound.app
TARGET=arm64-apple-macos14.0
BUNDLE_ID=com.shothound.app

SDK="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk}"
if [ ! -d "$SDK" ]; then
    SDK="$(xcrun --show-sdk-path 2>/dev/null || true)"
fi
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    echo "error: macOS SDK not found. Install the Command Line Tools: xcode-select --install" >&2
    exit 1
fi

if [ -n "${SHOTHOUND_SOURCES:-}" ]; then
    # shellcheck disable=SC2206
    SOURCES=( $SHOTHOUND_SOURCES )
else
    shopt -s nullglob
    SOURCES=( Sources/ShotHound/*.swift )
    shopt -u nullglob
fi
if [ "${#SOURCES[@]}" -eq 0 ]; then
    echo "error: no Swift sources found in Sources/ShotHound/" >&2
    exit 1
fi

step() { printf '\n==> %s\n' "$*"; }

step "Preparing bundle at $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

step "Compiling ShotHound (${#SOURCES[@]} files, SDK: $SDK)"
swiftc -swift-version 6 -O \
    -target "$TARGET" \
    -sdk "$SDK" \
    -module-name ShotHound \
    -framework AppKit -framework Carbon -framework ServiceManagement \
    "${SOURCES[@]}" \
    -o "$APP/Contents/MacOS/ShotHound"

step "Generating app icon"
rm -rf build/AppIcon.iconset
swiftc -swift-version 6 -O -sdk "$SDK" Scripts/make_icon.swift -o build/make_icon
build/make_icon build/AppIcon.iconset Resources/IconSource.png
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

step "Writing Info.plist and PkgInfo"
cp Resources/Info.plist "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# A stable local identity keeps the designated requirement the same across
# rebuilds, so macOS privacy permissions (Screen Recording) survive updates.
# Falls back to ad-hoc signing if the certificate is not in the keychain.
# The certificate keeps its original "PeteShot Local Signing" name from before the
# app was renamed; only its name differs, the app identity comes from BUNDLE_ID.
SIGN_IDENTITY="${SHOTHOUND_SIGN_IDENTITY:-PeteShot Local Signing}"
if security find-identity -p codesigning 2>/dev/null | grep -q "\"$SIGN_IDENTITY\""; then
    step "Code signing ($SIGN_IDENTITY)"
    codesign --force --deep -s "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP"
else
    step "Code signing (ad-hoc; '$SIGN_IDENTITY' not found, permissions reset on each rebuild)"
    codesign --force --deep -s - --identifier "$BUNDLE_ID" "$APP"
fi
codesign --verify --verbose "$APP"

if [ "${SKIP_SELFTEST:-0}" = "1" ]; then
    step "Self-test skipped (SKIP_SELFTEST=1)"
else
    step "Running self-test"
    if ! "$APP/Contents/MacOS/ShotHound" --selftest; then
        echo "error: self-test failed" >&2
        exit 1
    fi
fi

step "Done"
echo "Built: $(pwd)/$APP"
echo "Next:  ./install.sh   (copies it to /Applications and launches it)"
