# Windowsill

The weather outside, quietly on your Mac's desktop.

When it snows outside, it snows on your screen and a soft drift piles up behind the Dock. When it
rains, rain falls. On a bright day, warm light glows from the side of the screen where the sun is.
Windowsill is atmosphere, not a weather app: calm, well made, and never in the way.

![Windowsill on a snowy desktop](docs/hero.gif)
<!-- Hero GIF placeholder: record with Settings › Advanced › "Hide weather from screenshots" turned off. -->

## Features

- **Real local weather** from [Open-Meteo](https://open-meteo.com), updated every 15 minutes.
- **Snow** in several depth layers that sways, drifts with the wind, and **piles up behind the Dock**,
  then melts away over minutes when it warms up. The drift is kept when you quit.
- **Rain** that looks like rain: fine drizzle, steady rain or a downpour, angled by the wind, with
  the odd splash.
- **Sunlight, fog, storms and night.** A warm glow that follows the sun across the day, drifting fog,
  rare and gentle lightning with a strict photosensitivity limit, cooler colours after dark, and a
  faint moon in its real phase on clear nights.
- **Choose the weather yourself** from the menu bar: snow on a summer afternoon, if you like.
- **Desktop mode** (default): the weather lives on your wallpaper, behind every window.
  **Overlay mode**: it falls over your windows, never takes a click, and settles on their tops.
- **Courteous**: stops drawing when your desktop is covered, a full-screen app is in front, or the
  screen is locked or asleep; slows down on battery; pauses in Low Power Mode or when the Mac is hot;
  shows a still scene with Reduce Motion on; hidden from screen sharing by default.
- Multiple displays, any Dock position, auto-hide, the notch, Stage Manager.

## Install

**Download:** grab the latest `Windowsill-x.y.z.dmg` from
[Releases](https://github.com/cosmedex/Windowsill-for-Mac/releases), open it and drag Windowsill to
Applications.

**Homebrew:** `brew install --cask cosmedex/tap/windowsill`

Requires macOS 14 Sonoma or later. Windowsill lives in the menu bar; it has no Dock icon. If you
can't see its icon (a crowded menu bar hides icons behind the notch), open Windowsill again from
Applications and its Settings window appears.

### Try a test build

Until the first signed release, every CI run on `main` produces an unsigned test DMG:

1. Open the repo's **Actions** tab, click the latest green **CI** run, and download
   **Windowsill-test-dmg** under Artifacts. It arrives as a .zip; double-click it to get the .dmg.
2. Open the DMG and drag Windowsill to Applications.
3. The build isn't notarized, so macOS blocks the first open. Run this once in Terminal, then open
   it normally: `xattr -dr com.apple.quarantine /Applications/Windowsill.app`

## Privacy

Windowsill collects nothing. No analytics, no accounts, no tracking, no crash reporting.

- The **only** network requests go to Open-Meteo: the forecast for your location every 15 minutes,
  and city search when you type a city name. The Direct build also checks GitHub for updates
  (Sparkle) if you allow it.
- If you choose **automatic location**, macOS asks for permission first. Your coordinates are
  **rounded to 2 decimal places (about 1 km)** the moment they arrive, and only the rounded values
  are ever sent. Your precise location never leaves your Mac.
- Like any website, Open-Meteo sees your IP address, which reveals your approximate area on its
  own. Rounding means Windowsill adds no precision to that.
- **Manual city**: only the city name you type is sent, to search.
- Weather and the settled snow are cached in the app's own sandbox folder. Nothing else is stored.
- Requests use an ephemeral session: no cookies, no disk cache.

## FAQ

**Will this drain my battery?**
It shouldn't. Windowsill draws nothing when nobody can see it (desktop covered, full-screen app,
locked, asleep), sleeps entirely when there's no weather to show, caps itself at 30 fps on battery,
and pauses in Low Power Mode. The target is under 3% CPU and "Low" Energy Impact in Activity Monitor
at Medium intensity. Settings › Advanced › Show debug overlay shows the live numbers.

**I don't see anything.**
In Desktop mode the weather is behind your windows, like the wallpaper: look at an uncovered part of
the desktop. Clear and overcast skies show little by design. Try the menu: Weather › Snow.

**Why doesn't the pile line up exactly with my Dock?**
macOS doesn't tell apps how long the Dock is, so Windowsill estimates it (closely in the Direct build,
which can read the Dock's settings). The drift's soft taper hides the difference.

**Can people on my video call see it snowing?**
Not by default: the weather is hidden from screenshots and screen sharing. Turn that off in
Settings › Advanced to record or share it.

**Does it work with the Dock on the left or right, or auto-hidden?**
Yes. Snow can't settle on a vertical edge, so with a side Dock it banks into the bottom corner on
the Dock's side. With auto-hide, a low drift forms along the bottom of the screen.

**Is it safe with photosensitivity?**
Lightning is rare (at most once every 20 seconds, usually much less), brightens the screen by under
8%, ramps over at least 150 ms, and never happens with Reduce Motion on. You can also turn it off.

## Build from source

Requires macOS 14+, Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/cosmedex/Windowsill-for-Mac && cd Windowsill-for-Mac
scripts/bootstrap.sh      # installs XcodeGen with Homebrew, generates and opens the project
```

Choose the **Windowsill** scheme and press Run. If Xcode asks to install the Metal Toolchain,
accept (Xcode 26 downloads it separately). Logic tests run without Xcode:
`cd Packages/WindowsillCore && swift test`.

See [CONTRIBUTING.md](CONTRIBUTING.md) and [CLAUDE.md](CLAUDE.md) for the architecture and
conventions, and [RELEASING.md](RELEASING.md) for signing, notarization and releases.

## Support the project

Windowsill is free and always will be. If it makes your day a little calmer, you can support it
through GitHub Sponsors or Ko-fi (links coming soon). There will never be nag screens.

## Credits

Weather data by [Open-Meteo.com](https://open-meteo.com), licensed
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Updates by
[Sparkle](https://sparkle-project.org).

## License

[MIT](LICENSE)
