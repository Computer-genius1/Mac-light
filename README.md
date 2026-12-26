> [!CAUTION]
> ## IMPORTANT DISCLAIMER: READ THIS BEFORE USING MAC-LIGHT
>
> **By using this software, you are technically violating Apple's macOS user agreement, which states that you are
> required to run macOS only on a Mac.** An iPad is not a Mac.
>
> Read [Apple's software license agreements](https://www.apple.com/legal/sla/) before you continue. You use Mac-light
> at your own risk, and you are responsible for how you use it. If you do not accept this, do not use Mac-light.

# Mac-light

Run macOS Sequoia on an iPad. Mac-light emulates an Apple silicon Mac that presents itself as an M1 MacBook Air.

Mac-light is a modified version of [Henge](https://github.com/Leviidev/Henge) by Leviidev and contributors. The
emulator, the installer and the graphics are their work, and their commits are kept in this repository's history.
Mac-light isn't affiliated with Henge or Apple.

> **Status: early.** No one has reported running Mac-light on an iPad yet. Don't keep anything important in the Mac.

## What you need

- An iPad with an M1 or A14 chip or newer, on iPadOS 17 or later
- About 43 GB free: 17 GB for the macOS download, which you can delete afterwards, and 26 GB for the Mac
- A way to sideload: SideStore, AltStore or TrollStore
- JIT turned on: StikDebug, the built-in helper (iPadOS 26 or later), TrollStore or a jailbreak

## Install

1. Open the [Actions tab](https://github.com/Computer-genius1/Mac-light/actions), choose the newest successful
   **Build Mac-light** run and download **Mac-light-ipa**. You need to be signed in to GitHub.
2. Unzip it and install `Mac-light.ipa` with SideStore or AltStore. For TrollStore, use **Mac-light-tipa**.
3. Open Mac-light, turn on JIT and go to **Install**.
4. Choose macOS Sequoia, then keep Mac-light open and the iPad plugged in until it finishes.

## macOS versions

| Version | Status |
| --- | --- |
| Sequoia 15.6.1 | Installed by Mac-light |
| Sequoia 15.8.5 | The goal. Try it with Software Update inside the Mac: not tested yet |
| Tahoe and later | Planned. See [adding a macOS version](docs/macos-versions.md) |

Mac-light installs 15.6.1 because it's the newest Sequoia restore image we've found on Apple's servers.

## The MacBook Air

New Macs report themselves as a MacBook Air (`MacBookAir10,1`) with an Apple M1. That changes what macOS says it
is running on. Underneath, the hardware is Apple's virtual Mac, not a copy of every MacBook Air part. You can pick
another model in the Mac's settings. If Software Update misbehaves, choose **Virtual** there, restart the Mac and
try again.

## Known limits

- It's emulation, so it's slower than a real Mac.
- Signing in to an Apple Account inside macOS isn't expected to work. The setting for it is experimental, off by
  default, and may break Apple's terms.
- Only one Mac can start each time you open the app.

## Building

Every push to `main` builds the app on GitHub. To build on a Mac, see [ios/README.md](ios/README.md). The source
folders and internal names still say Henge, which makes it easier to bring in Henge's updates.

## License

[GPL-2.0-or-later](LICENSE), like Henge. If you share a build, share its source too. It can't go on the App Store.
See [docs/licensing.md](docs/licensing.md).

macOS and the Mac's boot ROM belong to Apple and aren't included. Mac-light downloads them from Apple when you
install. Apple's macOS license applies to how you use it.
