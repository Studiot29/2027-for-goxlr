# 2027 for GoXLR

A native macOS app to control a GoXLR Mini. The GoXLR never got an official Mac app; this one gives it a 2027-style interface on top of the open-source [GoXLR Utility](https://github.com/GoXLR-on-Linux/goxlr-utility) engine.

GoXLR Utility already runs on macOS on its own: the project publishes Mac packages, which its README describes as "still somewhat experimental". If you only need its web interface, use theirs. This app adds a native Mac interface and does not install anything with administrator rights.

Independent project, not affiliated with TC-Helicon, Music Tribe or the GoXLR Utility team. GoXLR is a trademark of its owner.

[Français](README.fr.md)

![Miroir interface](docs/screenshots/miroir-mixer-dark.png)

![Studio interface](docs/screenshots/studio-mixer-dark.png)

## What it does

- Faders and volumes, mute buttons, Cough and Bleep
- Microphone: type, gain, noise gate, compressor, equalizer, de-esser, monitoring, live level
- Routing table
- Lighting: faders, buttons, colours
- Profiles and microphone profiles: load, save, duplicate
- A menu bar item to mute the microphone and reopen the window

Three interfaces share the same core:

- **Miroir** draws the device itself. What you see on screen is what is on your desk.
- **Studio** is a classic mixer layout.
- **Classic** opens the web interface of GoXLR Utility in your browser.

The app is in English and French.

## Status

Version 1.0.0. Please read this before you install.

| | |
|---|---|
| Tested on | One GoXLR Mini, firmware 1.2.1.49, one Apple silicon Mac, macOS 27 |
| Not tested | The full-size GoXLR, any other Mac |
| Not supported | Intel Macs, macOS older than 27 |
| Signing | Ad hoc. The app is not notarised by Apple, so macOS blocks the first launch. See [INSTALL.md](INSTALL.md) |

Known limits:

- The app never updates the device firmware. No firmware command exists in the code.
- The app controls the device. It does not add the separate audio outputs (System, Chat, Music, Game) that the Windows driver creates. macOS sees the GoXLR as one sound card.
- Sampler and voice effects are for the full-size GoXLR and are not in this version.

## Install

Download the DMG from the Releases page and follow [INSTALL.md](INSTALL.md) ([français](INSTALL.fr.md)).

## How it works

The app bundles the GoXLR Utility daemon (v1.2.4, MIT licence) with one small macOS patch. The daemon talks to the device over USB. The app talks to the daemon over its local HTTP and WebSocket API on port 14564. If GoXLR Utility is already running, the app uses it and starts nothing. Otherwise it starts its own copy and stops it when you quit.

The patch lets the device start on macOS without root. It is in [`engine/`](engine/), with the reason for each change.

Technical notes, in French: [docs/ARCHITECTURE.fr.md](docs/ARCHITECTURE.fr.md). Code comments and folder names are in French too.

## Build from source

You need Xcode 27 and a Rust toolchain.

```sh
# 1. The engine
git clone --branch v1.2.4 https://github.com/GoXLR-on-Linux/goxlr-utility.git
cd goxlr-utility
git apply ../engine/macos-init-without-root.patch
cargo build --release
cd ..

# 2. The app
swift build
swift test

# 3. The bundle and the DMG, in dist/
GOXLR_UTILITY_DIR="$PWD/goxlr-utility" bash outils/assembler.sh
```

To run without building a bundle, start a GoXLR Utility daemon yourself, then `swift run GoXLR2027`.

## About AI

This app was written with Claude Fable 5.2 (Anthropic), directed and tested by a human on a real GoXLR Mini.

GoXLR Utility does not accept AI-generated code or messages ([their AI policy](https://github.com/GoXLR-on-Linux/goxlr-utility/blob/main/AI_POLICY.md)). Please respect it: do not submit code from this repository to their project, and do not ask them for support about this app. Open an issue here instead.

## Licence and credits

- This app: MIT, Copyright (c) 2026 Matthias, Studio T2.9. See [LICENSE](LICENSE).
- GoXLR Utility: MIT, Copyright (c) 2022 - 2024 Craig McLure, Nathan Adams. The full text, and the permission from Music Tribe that comes with it, are shown in the app (Licences) and shipped inside the bundle.
- Rust crates used by the engine: [engine/THIRD-PARTY-RUST-CRATES.md](engine/THIRD-PARTY-RUST-CRATES.md).

Thank you to the GoXLR Utility team. Without their work on the protocol, this app would not exist.
