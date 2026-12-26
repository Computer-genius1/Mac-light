# Adding a macOS version

The versions in the Install tab are the list `MacOSRelease.all` in
[`ios/Henge/Installer.swift`](../ios/Henge/Installer.swift). Each needs:

- `id`: the build number, such as `24G90`
- `name`: such as `macOS Sequoia 15.6.1`. The app reads the version number from it.
- `url`: the `UniversalMac_…_Restore.ipsw` on `updates.cdn-apple.com`. Use Apple's own server only.
- `bytes`: the download size, rounded down to a megabyte
- `macBytes`: room for the installed Mac, if it needs more than 24 GB

Before offering a version, install it on an iPad, finish Setup Assistant, open Safari and restart the Mac.

## Candidates

Henge offered these when Mac-light was made. Its authors ran them on an iPhone 17 Pro. None has been tried in Mac-light.

| Version | Build | Restore image | Henge's notes |
| --- | --- | --- | --- |
| Tahoe 26.6.2 | 25G83 | [18.9 GB](https://updates.cdn-apple.com/2026SummerFCS/fullrestores/140-75212/A2A24B94-1FC1-45A3-93F7-C51B02AF1F4D/UniversalMac_26.6.2_25G83_Restore.ipsw) | Slow first setup |
| macOS 27.2 | 26B123 | [24.4 GB](https://updates.cdn-apple.com/2026FallFCS/c9671975-52db-4fb5-9af2-00217169ba8d/UniversalMac_27.2_26B123_Restore.ipsw) | The slowest. Safari's pages may stay blank |

## Sequoia 15.8.5

We haven't found a restore image for any Sequoia after 15.6.1. If one turns up, replace the 15.6.1 entry with it.
Until then it has to come from Software Update inside the Mac, which still needs testing.
