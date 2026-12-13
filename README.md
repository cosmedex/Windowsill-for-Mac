<p align="center"><img src="docs/icon.png" width="128" alt="Windowsill icon"></p>

<h1 align="center">Windowsill</h1>

<p align="center">The weather outside, quietly on your desktop.</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#see-it">See it</a> · <a href="#privacy">Privacy</a> ·
  <a href="https://cosmedex.github.io/Windowsill-for-Mac/">Website</a>
</p>
<p align="center">macOS 14+ · Apple silicon &amp; Intel · Free and open source</p>

![Snow falling over a mountain wallpaper and settling in a drift behind the Dock](docs/screenshots/snow.gif)

Windowsill lives in your menu bar and shows the real weather outside on your desktop. Snow falls and
drifts up behind the Dock. Rain streaks past and beads on the glass. The sun crosses from sunrise to
sunset, fog rolls in, and clear nights bring out the stars and the moon. It's calm, and it stays out
of your way.

## See it

| | |
|---|---|
| ![Snow falling onto the drift behind the Dock](docs/screenshots/snow-drift.gif) | ![Rain over a dark forest, drops beaded on the glass](docs/screenshots/rain.gif) |
| **Snow** | **Rain** |
| ![A storm over open fields](docs/screenshots/storm.gif) | ![Warm sunlight over fields](docs/screenshots/sun.gif) |
| **Storm** | **Sun** |
| ![Fog drifting through a forest](docs/screenshots/fog.gif) | ![Stars and the moon over a lake at night](docs/screenshots/clear-night.gif) |
| **Fog** | **Clear night** |

<p align="center"><img src="docs/screenshots/welcome.jpg" width="640" alt="The frosted welcome panel"><br><b>First launch</b></p>

<sub>Real recordings of the app over real photographs. Wallpapers from Unsplash, see Credits.</sub>

## What it does

- **Live weather** from [Open-Meteo](https://open-meteo.com) for your location, every 15 minutes.
- **Snow** of every size that drifts with the real wind and piles up, lumpy, behind the Dock.
- **Rain** from drizzle to downpour, with drops that bead and run down the glass.
- **Sun** that rises on the left at your real sunrise, crosses the top at noon and sets on the
  right, warm and golden near the horizon, with soft sunbeams when it's low.
- **Moon** in tonight's real phase, rising and setting on its real path, with faint stars on clear nights.
- **Fog**, **storms** with gentle lightning, and **frost** in the corners below freezing.
- **Your choice:** pick any weather from the menu, or leave it on Live.
- **Subtle, Medium or Full**, behind your windows or over them.

## Courteous by design

It stops drawing when your desktop is covered, an app is full screen, or the Mac is locked or
asleep. It idles when nothing moves, runs at 30 fps on battery, pauses in Low Power Mode, respects
Reduce Motion, and is hidden from screen sharing.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/cosmedex/Windowsill-for-Mac/main/scripts/install.sh | bash
```

This one line downloads the latest release, checks its checksum and build provenance, installs
it in Applications and starts it, with no security prompt. Run it again to update.
[Read the script](scripts/install.sh).

Or download the DMG from [Releases](https://github.com/cosmedex/Windowsill-for-Mac/releases). The
first time, macOS blocks it: go to **System Settings › Privacy & Security** and click **Open Anyway**.
That's because Windowsill isn't notarized by Apple yet.

To uninstall, quit Windowsill and move it to the Trash.

## Privacy

No analytics, no accounts, no tracking. Windowsill only asks Open-Meteo for your weather. Your
location is optional and rounded to about 1 km first. It reads window positions, never their
contents, and needs no screen recording permission. Details are in [SECURITY.md](SECURITY.md).

## FAQ

**Will it drain my battery?** No. It draws only what's visible and idles when nothing moves.

**I don't see anything.** The weather sits behind your windows. Look at the desktop, or choose
**Weather › Heavy Snow** from the menu.

**Is the lightning photosensitivity-safe?** Yes. It flashes at most once every 20 seconds, brightens
the screen by under 8%, and never happens with Reduce Motion on.

## Build from source

```sh
git clone https://github.com/cosmedex/Windowsill-for-Mac && cd Windowsill-for-Mac
scripts/bootstrap.sh      # installs XcodeGen, generates and opens the project
```

Then press ⌘R in Xcode. The architecture and decisions are in [CLAUDE.md](CLAUDE.md). See also
[CONTRIBUTING.md](CONTRIBUTING.md) and [RELEASING.md](RELEASING.md).

## Credits

Weather by [Open-Meteo.com](https://open-meteo.com) (CC BY 4.0). Screenshot wallpapers from
[Unsplash](https://unsplash.com):
[Marek Piwnicki](https://unsplash.com/photos/CqCvgf-_dFE) (snow),
[pine watt](https://unsplash.com/photos/2Hzmz15wGik) (rain),
[Veronica White](https://unsplash.com/photos/lKILWySmEHs) (storm),
[Phil Hearing](https://unsplash.com/photos/7rn4a-H--Ao) (sun),
[Fredrik Solli Wandem](https://unsplash.com/photos/SvhIF0Q8gO4) (fog),
[Kevin Derksen](https://unsplash.com/photos/gXU8JFqRHms) (night).
[MIT License](LICENSE).
