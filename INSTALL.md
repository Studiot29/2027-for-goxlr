# 2027 for GoXLR 1.0.0: installation

For Apple silicon Macs (M1 and later), macOS 27 or newer. The app does not run on Intel Macs.

[Français](INSTALL.fr.md)

## Install

1. Open `2027-for-GoXLR-1.0.0.dmg`.
2. Drag "2027 for GoXLR" onto the Applications folder.
3. Eject the "2027 for GoXLR" disk, then open the app from Applications (not from the disk).

## First launch

The app is not notarised by Apple (no developer account for now). On the first launch, macOS refuses to open it:

1. Double-click the app, then close the warning (the "Done" button, not "Move to Trash").
2. Open System Settings > Privacy & Security.
3. At the bottom of the page, on the line saying "2027 for GoXLR" was blocked, click "Open Anyway", then confirm with your password or Touch ID.

You only do this once. If macOS asks for microphone access, accept: the engine reads the audio inputs of the GoXLR.

If the app opens but shows "The engine is not responding", open Terminal, type this line, then open the app again:

    xattr -dr com.apple.quarantine "/Applications/2027 for GoXLR.app"

## What the app does

It controls a GoXLR Mini plugged in over USB: volumes and faders, microphone mute, routing, microphone settings, lighting, profiles. Two interfaces to choose from, Miroir and Studio. The full-size GoXLR should work but has not been tested.

It contains its engine, GoXLR Utility (free software, MIT licence), which talks to the device. When the app opens, if GoXLR Utility is already running on the Mac, the app uses it and starts nothing. Otherwise it starts its own and stops it when you quit the app.

An icon stays in the menu bar: device status, mute or unmute the microphone, reopen the window, quit. Closing the window does not quit the app.

The app does not open by itself at login and never updates the device firmware. Its only Internet access: the engine reads the list of firmware versions from the GoXLR Utility website.

Independent app, not affiliated with TC-Helicon or Music Tribe. GoXLR is a trademark of its owner.

## Remove the app

1. Quit the app (menu bar > Quit 2027 for GoXLR).
2. Move "2027 for GoXLR" from the Applications folder to the Trash.

Your profiles and the engine settings stay in `~/Library/Application Support/org.GoXLR-on-Linux.GoXLR-Utility/`: keep this folder if you still use GoXLR Utility, delete it otherwise. The app preferences are removed with:

    defaults delete fr.studio.2027-for-goxlr
