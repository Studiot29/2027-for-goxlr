# The engine

The app bundles two binaries built from [GoXLR Utility](https://github.com/GoXLR-on-Linux/goxlr-utility) v1.2.4: `goxlr-daemon` and `goxlr-defaults`. They are built from the unmodified v1.2.4 source plus the patch in this folder.

GoXLR Utility is MIT licensed, Copyright (c) 2022 - 2024 Craig McLure, Nathan Adams.

## The patch

`macos-init-without-root.patch` changes two files and only changes behaviour on macOS (`cfg!(target_os = "macos")`). Linux and Windows builds behave as before.

The problem: when a GoXLR is plugged in, it has to be initialised before it answers commands. The original code claims USB interface 0 to do that. On macOS the system audio driver already holds the interfaces, so the claim fails unless the program runs as root.

What the patch does, in `usb/src/device/libusb/device.rs` (used by the daemon) and `initialiser/src/main.rs`:

- A failed claim of interface 0 is no longer fatal on macOS. The initialisation requests go to endpoint 0 and do not need the claim.
- The kernel driver is not detached on macOS.
- A failed audio activation or USB reset is logged as a warning on macOS instead of stopping the start.
- The interface is only released if it was claimed.
- A few log lines are added.

Result on the test machine: the daemon starts as a normal user and the GoXLR Mini answers. This was tested on one GoXLR Mini (firmware 1.2.1.49) and one Mac. It may not hold for other devices.

## Not upstream

This patch was written with an AI model. GoXLR Utility does not accept AI-generated code, so it must not be submitted to their project. If you want this fixed upstream, describe the problem to them in your own words and let them write the fix.

## Build

```sh
git clone --branch v1.2.4 https://github.com/GoXLR-on-Linux/goxlr-utility.git
cd goxlr-utility
git apply ../engine/macos-init-without-root.patch
cargo build --release
```

Then build the bundle with `GOXLR_UTILITY_DIR=<that folder> bash outils/assembler.sh`.

## Third-party crates

See [THIRD-PARTY-RUST-CRATES.md](THIRD-PARTY-RUST-CRATES.md).
