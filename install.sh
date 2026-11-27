#!/usr/bin/env bash
# Installs build/ShotHound.app into /Applications (no sudo) and launches it.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/ShotHound.app
DEST=/Applications/ShotHound.app
BUNDLE_ID=com.shothound.app

if [ ! -d "$APP" ]; then
    echo "==> $APP not found; building first"
    ./build.sh
fi

if [ ! -w /Applications ]; then
    echo "error: /Applications is not writable by this user; cannot install without sudo." >&2
    echo "       Use an admin account, or copy $APP somewhere you can write." >&2
    exit 1
fi

echo "==> Quitting any running ShotHound"
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
pkill -x ShotHound 2>/dev/null || true
for _ in $(seq 1 30); do
    pgrep -x ShotHound >/dev/null 2>&1 || break
    sleep 0.1
done
if pgrep -x ShotHound >/dev/null 2>&1; then
    echo "    ShotHound is still running; forcing it to quit"
    pkill -9 -x ShotHound 2>/dev/null || true
    sleep 0.3
fi

# One-time cleanup of the app's previous name, PeteShot. Its settings (save folder,
# pen width) are copied over by ShotHound itself on first launch.
LEGACY_APP=/Applications/PeteShot.app
LEGACY_ID=com.peteshot.app
if [ -e "$LEGACY_APP" ] || [ -e "$HOME/Library/LaunchAgents/$LEGACY_ID.plist" ]; then
    echo "==> Removing the old PeteShot app"
    osascript -e "tell application id \"$LEGACY_ID\" to quit" >/dev/null 2>&1 || true
    pkill -x PeteShot 2>/dev/null || true
    sleep 0.3
    # Reset the permission while the old bundle still exists: tccutil resolves the id via LaunchServices.
    tccutil reset ScreenCapture "$LEGACY_ID" >/dev/null 2>&1 \
        || echo "    Remove PeteShot from System Settings > Privacy & Security > Screen Recording if it is still listed."
    rm -rf "$LEGACY_APP"
    rm -f "$HOME/Library/LaunchAgents/$LEGACY_ID.plist"
    echo "    If PeteShot still shows in System Settings > General > Login Items, remove it there."
fi

echo "==> Installing to $DEST"
if [ -e "$DEST" ]; then
    if ! rm -rf "$DEST" 2>/dev/null || [ -e "$DEST" ]; then
        echo "error: cannot remove existing $DEST (check its owner/permissions)." >&2
        exit 1
    fi
fi
ditto "$APP" "$DEST"
codesign --verify "$DEST"

echo "==> Launching ShotHound"
open "$DEST"

cat <<'EOF'

ShotHound is installed and running (look for the camera icon in the menu bar).

Next steps:
  * Press Cmd+Shift+2 or F13, then drag a box over the area to capture.
  * The first capture asks for Screen Recording permission. Enable ShotHound in
    System Settings > Privacy & Security > Screen Recording, then quit and reopen ShotHound.
  * Launch at login is enabled automatically on first run (toggle it in Settings).
EOF
