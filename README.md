# Harbor

A native macOS app for your Android device, built with SwiftUI and Liquid Glass. It does everything adb does, through a clean interface.

- **Overview**: battery, storage, memory, display, network and build info, plus screenshots, screen mirroring (via scrcpy), opening links, typing text and reboot modes.
- **Files**: browse the device, view as a list or as icons with photo thumbnails, upload by dropping files from Finder, download, preview on the Mac, rename, delete and create folders. A transfer queue shows live progress and speed.
- **Apps**: install `.apk`, split APKs, `.apks`, `.xapk` and `.apkm` by dropping them in (or opening them with Harbor from Finder). Open, force-stop, clear data, extract APKs, open the Play Store page and uninstall.
- **Shell**: an `adb shell` console that streams output, remembers the working folder and keeps command history. Lines starting with `adb …` run host commands against the device.
- **Wi-Fi**: pair with a QR code or a pairing code, connect by IP, or switch a USB device to wireless in one click.
- Light, dark or system appearance.

## Requirements

- macOS 26 or later
- adb: `brew install --cask android-platform-tools`, or Android Studio's SDK. Harbor finds it automatically.
- Optional, for live mirroring: `brew install scrcpy`

## Build

Command Line Tools are enough; Xcode isn't needed.

```bash
./build-app.sh            # builds Harbor.app
swift test                # parser tests
```

## Layout

- `Sources/DroidKit`: the adb process runner, output parsers and device operations. No UI.
- `Sources/Harbor/Models`: observable state for the app, each device session and each section.
- `Sources/Harbor/Views`: SwiftUI screens; shared glass components live in `Views/Components`.
