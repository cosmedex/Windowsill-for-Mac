# Windowsill

The weather outside, quietly on your Mac's desktop. When it snows outside, it snows on your
screen and drifts pile up behind the Dock. When it rains, rain falls.

> Work in progress. The full README (features, install, privacy, FAQ) lands in milestone 8.

## Try a test build

Until the first signed release, every CI run on `main` produces an unsigned test DMG:

1. Open the repo's **Actions** tab, click the latest green **CI** run, and download
   **Windowsill-test-dmg** under Artifacts. It arrives as a .zip; double-click it to get the .dmg.
2. Open the DMG and drag Windowsill to Applications.
3. The build isn't notarized, so the first open is blocked. Try to open it once, then go to
   **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.
   (Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Windowsill.app`.)

## Build from source

Requires macOS 14+ and Xcode 16+.

```sh
brew install xcodegen
xcodegen generate
open Windowsill.xcodeproj
```

Choose the **Windowsill** scheme and press Run. Windowsill lives in the menu bar; it has no Dock icon.

## Privacy

No analytics, no accounts, no data collection. The only network calls are to Open-Meteo for weather
and city search. Your coordinates are rounded to 2 decimal places (about 1 km) before they leave
your Mac.

## Support the project

Windowsill is free. If you enjoy it, you can support it through GitHub Sponsors or Ko-fi
(links coming soon). There will never be nag screens.

Weather data by [Open-Meteo.com](https://open-meteo.com) (CC BY 4.0).

## License

MIT
