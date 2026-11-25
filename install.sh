#!/usr/bin/env bash
# Installs build/PeteShot.app into /Applications (no sudo) and launches it.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/PeteShot.app
DEST=/Applications/PeteShot.app
BUNDLE_ID=com.peteshot.app

if [ ! -d "$APP" ]; then
    echo "==> $APP not found; building first"
    ./build.sh
fi

if [ ! -w /Applications ]; then
    echo "error: /Applications is not writable by this user; cannot install without sudo." >&2
    echo "       Use an admin account, or copy $APP somewhere you can write." >&2
    exit 1
fi

echo "==> Quitting any running PeteShot"
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
pkill -x PeteShot 2>/dev/null || true
for _ in $(seq 1 30); do
    pgrep -x PeteShot >/dev/null 2>&1 || break
    sleep 0.1
done
if pgrep -x PeteShot >/dev/null 2>&1; then
    echo "    PeteShot is still running; forcing it to quit"
    pkill -9 -x PeteShot 2>/dev/null || true
    sleep 0.3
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

echo "==> Launching PeteShot"
open "$DEST"

cat <<'EOF'

PeteShot is installed and running (look for the camera icon in the menu bar).

Next steps:
  * Press Cmd+Shift+2 or F13, then drag a box over the area to capture.
  * The first capture asks for Screen Recording permission. Enable PeteShot in
    System Settings > Privacy & Security > Screen Recording, then quit and reopen PeteShot.
  * Launch at login is enabled automatically on first run (toggle it in Settings).
EOF
