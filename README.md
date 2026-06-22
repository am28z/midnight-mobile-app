# Mobile Toolkit — native macOS app for an Android / Expo dev workflow

A SwiftUI desktop app that drives an Android/Expo mobile dev workflow (emulator,
dev/build/install, EAS builds, OTA) from a point-and-click UI — no commands to memorise.

**Self-contained:** the companion `mm` shell toolkit is bundled inside the app, so the
prebuilt DMG works on any Mac with no separate install. The **Setup → Install everything**
button opens a guided installer that sets up the rest of the dependencies (Homebrew,
JDK 17, Android SDK + emulator, node, eas-cli) and can prompt for your password.

## Install
Download **`MobileToolkit.dmg`** from [Releases](../../releases), open it, and drag
**Mobile Toolkit** to Applications. First launch: right-click the app → **Open** (it's
ad-hoc signed, so Gatekeeper asks once). Then open **Setup → Install everything** to
finish wiring up the toolchain.

## What's inside
- **Dashboard** — live health check (device, Expo account, adb/eas/node/JDK/cmdline-tools).
- **Emulator** — start an AVD, factory-reset a wedged one, or add a new device model.
- **Develop** — Build & Run the dev client (hot reload), Metro, install, logs, stop app.
- **Builds** — build locally per profile, and download + install EAS cloud builds.
- **Ship** — Expo login, EAS cloud build, publish an OTA update.
- **Setup** — install all dependencies, project folder & worktree picker.

## How it works
The app is a native front-end over a companion `mm` shell toolkit (zsh functions for an
Expo / React Native Android workflow). The toolkit is **bundled inside the app**
(`Contents/Resources/midnight-mobile.zsh`) and sourced through an interactive-login shell,
so the app inherits your environment (`ANDROID_HOME`, `eas`, `adb`, …) and needs no
separate install. Interactive steps that need a TTY or password (dependency installs,
Expo login) open in Terminal via **Install everything** / **Log in to Expo**.

## Build from source
```sh
swift build -c release     # compile
./make-dmg.sh              # assemble Midnight Mobile.app + MidnightMobile.dmg
```
- `Package.swift` — SPM executable (SwiftUI, macOS 13+).
- `Sources/MidnightMobile/` — `App.swift` (entry + theme), `Model.swift` (command runner +
  state), `Views.swift` (panes + console).
- `geniconpng.swift` — regenerates the app icon PNG; `make-dmg.sh` rebuilds `.app` + `.dmg`.
