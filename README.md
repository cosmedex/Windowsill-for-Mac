<p align="center"><img src="docs/icon.png" width="128" alt="Windowsill icon"></p>

<h1 align="center">Windowsill</h1>

<p align="center">The weather outside, quietly on your Mac's desktop.</p>

When it snows outside, it snows on your screen and a soft drift piles up behind the Dock. When it
rains, rain falls. On a clear night, faint stars come out. Windowsill is atmosphere, not a weather
app: calm, and never in the way.

![Snow falling on a Mac desktop and settling in a drift behind the Dock](docs/screenshots/snow.jpg)

| | |
|---|---|
| ![Storm: rain under dark cloud](docs/screenshots/storm.jpg) | ![Fog drifting over the desktop](docs/screenshots/fog.jpg) |
| **Storm** | **Fog** |
| ![A clear night with stars and the moon](docs/screenshots/clear-night.jpg) | ![Warm sunlight from the sun's position](docs/screenshots/sun.jpg) |
| **Clear night** | **Sun** |

<sub>Real captures of the app, made by the [Screenshots workflow](.github/workflows/screenshots.yml)
on a GitHub Mac at Full intensity.</sub>

## Features

- **Real local weather** from [Open-Meteo](https://open-meteo.com), every 15 minutes.
- **Snow** that drifts with the wind and piles up behind the Dock, then melts when it warms up.
- **Rain** from fine drizzle to a downpour, with a faint band of cloud along the top.
- **Sun, fog, storms and night:** a glow that follows the sun from sunrise to sunset, drifting fog,
  rare gentle lightning, and stars and the moon on clear nights.
- **Choose the weather yourself** from the menu bar, or leave it on Live.
- **Two layers:** on the desktop behind your windows (default), or over them, settling on window tops.
- **Courteous:** stops when your desktop is covered, an app is full screen, or the Mac is locked or
  asleep; slows down on battery; respects Low Power Mode and Reduce Motion; hidden from screen sharing.

## Install

Requires macOS 14 Sonoma or later.

**One line in Terminal (recommended).** Downloads the latest release, verifies its checksum,
installs it to Applications and starts it:

```sh
curl -fsSL https://raw.githubusercontent.com/cosmedex/Windowsill-for-Mac/main/scripts/install.sh | bash
```

Run it again any time to update.

**Or download the DMG** from [Releases](https://github.com/cosmedex/Windowsill-for-Mac/releases) and
drag Windowsill to Applications. Until Windowsill is notarized by Apple, macOS blocks the first
open: open it once, then go to **System Settings › Privacy & Security** and click **Open Anyway**.

<details>
<summary>Why the warning, and is it safe?</summary>

Apple only lets apps open without a warning if the developer pays for a Developer ID and Apple
notarizes each release. Windowsill is free and open source, and its releases are built in public by
[GitHub Actions](.github/workflows/release.yml) from the code in this repository. Files downloaded
with `curl` aren't marked as quarantined, which is why the one-line installer doesn't trigger the
warning. It only downloads from this repository's releases, refuses to install without a matching
`SHA256SUMS`, and checks the app's signature and identity. See [SECURITY.md](SECURITY.md).
</details>

Windowsill lives in the menu bar; it has no Dock icon. If you can't see its icon (a crowded menu bar
hides icons behind the notch), open Windowsill again from Applications to get Settings.

## Privacy

Windowsill collects nothing: no analytics, no accounts, no tracking.

- It only talks to Open-Meteo: your location's forecast every 15 minutes, and city search.
- Automatic location is optional and asks first. Coordinates are **rounded to about 1 km** before
  they leave your Mac. With a city, only the name you type is sent.
- Open-Meteo sees your IP address, as any website would.

## FAQ

**Will it drain my battery?** No. It draws nothing when no one can see it, sleeps when there's no
weather to show, caps itself at 30 fps on battery, and pauses in Low Power Mode. Settings › Advanced
› Show debug overlay shows the live numbers.

**I don't see anything.** In Desktop mode the weather is behind your windows, like the wallpaper.
Look at an uncovered part of the desktop, or try **Weather › Heavy Snow** in the menu.

**Can people on a video call see it?** No, it's hidden from screenshots and screen sharing by
default (Settings › Advanced).

**Is the lightning safe for photosensitivity?** It's rare (at most once every 20 seconds), brightens
the screen by under 8%, ramps up gently, and never happens with Reduce Motion on.

## Build from source

Needs Xcode 16 or later. Apps you build yourself open without any warning.

```sh
git clone https://github.com/cosmedex/Windowsill-for-Mac && cd Windowsill-for-Mac
scripts/bootstrap.sh      # installs XcodeGen, generates and opens the project
```

Pick the **Windowsill** scheme and press ⌘R. Accept if Xcode offers to install the Metal Toolchain.

More: [CONTRIBUTING.md](CONTRIBUTING.md) · [RELEASING.md](RELEASING.md) · [CLAUDE.md](CLAUDE.md)
(architecture and decisions)

## Support

Windowsill is free. If you enjoy it, you can support it through GitHub Sponsors or Ko-fi (links
coming soon). No nag screens, ever.

Weather data by [Open-Meteo.com](https://open-meteo.com) (CC BY 4.0). Updates by
[Sparkle](https://sparkle-project.org). [MIT License](LICENSE).
