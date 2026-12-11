# Windowsill

The weather outside, quietly on your Mac's desktop. When it snows outside, it snows on your
screen and drifts pile up behind the Dock. When it rains, rain falls.

> Work in progress. The full README (features, install, privacy, FAQ) lands in milestone 8.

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
