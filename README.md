# Midnight Mobile.app — native macOS UI for the `mm` toolkit

A SwiftUI desktop app that wraps the `mm` midnight-mobile toolkit in a point-and-click
UI, so you don't have to memorise commands. It drives the same tools (adb, emulator,
eas, avdmanager) and shows live output.

## Install
Open **`MidnightMobile.dmg`** and drag **Midnight Mobile** to Applications.
First launch: right-click the app → **Open** (it's ad-hoc signed, so Gatekeeper asks once).

## What's inside
- **Dashboard** — live health check (device, Expo account, adb/eas/node/JDK/cmdline-tools).
- **Emulator** — start an AVD, factory-reset a wedged one, or add a new device model.
- **Develop** — Build & Run the dev client (hot reload), start Metro, install an apk, tail logs.
- **Ship** — Expo account status, EAS cloud build, publish an OTA update.
- **Setup** — dependency check and project-folder picker.

## Requires the `mm` shell toolkit
The app is a front-end: it calls a companion `mm` shell toolkit (a set of zsh/bash
functions for an Expo / React Native Android workflow) via an interactive-login shell,
so it inherits your environment (`ANDROID_HOME`, `eas`, `adb`, …). Install the toolkit
at `~/.midnight-mobile.zsh` and source it from your `~/.zshrc`, then run `mm setup` once
(or use the Setup tab) to install dependencies. Interactive steps that need a TTY (Expo
login, dependency installs) open in Terminal.

## Build from source
```sh
swift build -c release     # compile
./make-dmg.sh              # assemble Midnight Mobile.app + MidnightMobile.dmg
```
- `Package.swift` — SPM executable (SwiftUI, macOS 13+).
- `Sources/MidnightMobile/` — `App.swift` (entry + theme), `Model.swift` (command runner +
  state), `Views.swift` (panes + console).
- `geniconpng.swift` — regenerates the app icon PNG; `make-dmg.sh` rebuilds `.app` + `.dmg`.
