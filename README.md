# ShotHound

A small macOS menu bar app for taking a screenshot of part of the screen and marking it up right away. Press the shortcut, drag a box, and an editor opens where you can start drawing with a red pen immediately. Then save or copy the result.

## Requirements

- macOS 14 or later (Apple silicon).
- Command Line Tools only (`xcode-select --install`). Xcode is not needed.

## Build and install

```sh
./build.sh      # compiles, generates the icon, signs, and runs the self-test -> build/ShotHound.app
./install.sh    # quits any running copy, installs to /Applications, and launches it
```

## Usage

- Press **Cmd+Shift+2** or **F13**, then drag a box over the area you want. **Esc** cancels; **Space** toggles window-capture mode.
- The editor opens with the screenshot. Draw immediately with the red pen. Every click starts a new stroke, and existing strokes are never selected or moved.
- The toolbar has a color well, **Save**, **Copy**, and **Undo** buttons.
- **Cmd+S** saves a PNG to `~/Pictures/Screenshots` as `ShotHound YYYY-MM-DD at HH.MM.SS.png` (no dialog, full Retina resolution).
- **Cmd+C** copies the marked-up image, **Cmd+Z** undoes, **Cmd+Shift+Z** redoes, and **Esc** or **Cmd+W** closes the editor.

### Menu bar and Settings

The menu bar item offers Take Screenshot, Settings…, Open Screenshots Folder, and Quit ShotHound.

Settings lets you choose a different save folder and turn launch at login on or off (on by default). It also lists the shortcuts.

## Self-test

```sh
build/ShotHound.app/Contents/MacOS/ShotHound --selftest
```

This renders a synthetic image with strokes through the same flatten and save code used by the editor, checks the output, and prints `PASS` or `FAIL: <reason>`. `./build.sh` runs it automatically (set `SKIP_SELFTEST=1` to skip).

## Project layout

```
Sources/ShotHound/      App sources (AppKit, Swift 6)
Scripts/make_icon.swift  Generates the app icon iconset around Resources/Mascot.png
Scripts/mascot/        One-time pipeline that cut Mascot.png out of IconSource.png
Resources/IconSource.png  Stupid Dog Games banner (source of the mascot)
Resources/Mascot.png   Transparent cutout of the dog's head and bandana
Resources/Info.plist   Bundle Info.plist (LSUIElement, bundle id com.shothound.app)
build.sh               Build, icon, sign, self-test
install.sh             Install to /Applications and launch
build/                 Build output (ignored by git)
```

## Renamed from PeteShot

ShotHound was called PeteShot. On first launch it copies the save folder and pen width from the old settings. `./install.sh` removes `/Applications/PeteShot.app`, its LaunchAgent and its Screen Recording entry. ShotHound has a new bundle id, so macOS asks for Screen Recording permission once more.

## Regenerating the mascot cutout

Mascot.png is committed, so builds don't need this. To redo it from the banner (needs a Python venv with numpy, pillow and scipy):

```sh
swiftc -O Scripts/mascot/lift_subject.swift -o /tmp/lift
cd /tmp && /tmp/lift ~/Desktop/Dev/ShotHound/Resources/IconSource.png 30,175,420,420   # writes all.png
python ~/Desktop/Dev/ShotHound/Scripts/mascot/cut_mascot.py all.png ~/Desktop/Dev/ShotHound/Resources/Mascot.png
```

## Troubleshooting

- **Captures show only the wallpaper, or the permission alert keeps coming back.** build.sh signs with the local "PeteShot Local Signing" certificate from the login keychain when it exists, which keeps the app's identity stable across rebuilds. Without it the app is ad-hoc signed, every rebuild changes its code identity, and macOS treats the existing Screen Recording grant as stale. Toggle ShotHound off and on in System Settings > Privacy & Security > Screen Recording, or run `tccutil reset ScreenCapture com.shothound.app` and grant it again. Then quit and relaunch ShotHound.
- **A shortcut does nothing.** Another app may already own that shortcut. Quit the other app or change its shortcut. The other shortcut (F13 or Cmd+Shift+2) still works, and so does Take Screenshot in the menu bar.
- **Launch at login.** Manage it in System Settings > General > Login Items. If the fallback LaunchAgent was used, it is at `~/Library/LaunchAgents/com.shothound.app.plist`.

### Uninstall

1. Turn off launch at login in ShotHound Settings, then quit ShotHound from the menu bar.
2. Remove the app and its leftovers:

   ```sh
   rm -rf /Applications/ShotHound.app
   rm -f ~/Library/LaunchAgents/com.shothound.app.plist
   defaults delete com.shothound.app
   tccutil reset ScreenCapture com.shothound.app
   ```

Saved screenshots in your save folder are left untouched.

## License

The code is MIT licensed; see [LICENSE](LICENSE). The Stupid Dog Games banner, mascot and the app icon made from them are not covered by the MIT License and remain all rights reserved; see [ARTWORK-LICENSE.md](ARTWORK-LICENSE.md).
