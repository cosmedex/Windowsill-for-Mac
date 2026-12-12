# Mac App Store preparation

The App Store build (`Windowsill-AppStore` scheme) is the same code as the Direct build, minus:

- **Sparkle** (the App Store updates it): not linked, `#if DIRECT` code compiled out.
- **The Dock preference exception**: the Dock's size is estimated from the screen's visible frame.
- **The Support link** in the menu and About: guideline 3.1.1 requires tips to go through in-app
  purchase, and external donation links get apps rejected.

It already runs fully sandboxed with only `network.client` and `personal-information.location`.

## Before submitting

1. **Product name.** The App Store target builds `Windowsill-AppStore.app` so both flavours can sit
   in one build folder. Before archiving for submission, set `PRODUCT_NAME = Windowsill` in
   `Config/AppStore.xcconfig` (and give CI's two builds separate `-derivedDataPath`s).
2. **Signing.** Apple Distribution certificate, `CODE_SIGN_STYLE = Automatic`, your team in
   `Config/Base.xcconfig`. Add a provisioning profile for `io.github.cosmedex.windowsill` with no
   extra capabilities.
3. **App Store Connect record.** Name: "Windowsill" if available, otherwise "Windowsill: Live
   Weather". Category: Weather. Price: free. Run a trademark search on the name first.
4. **Archive and upload:**

   ```sh
   xcodegen generate
   xcodebuild archive -project Windowsill.xcodeproj -scheme Windowsill-AppStore -configuration Release \
     -destination 'generic/platform=macOS' -archivePath build/Windowsill-AppStore.xcarchive
   ```

   Then Xcode › Organizer › Distribute App › App Store Connect.

## Privacy "nutrition label"

- **Data Not Collected.** Windowsill sends coarse location (rounded) to Open-Meteo to fetch weather,
  but it isn't linked to the user, isn't used for tracking, and isn't retained by the app beyond the
  local cache. Under Apple's definitions this is not "collected" by the developer. Answer honestly
  if App Review asks, and link the README's privacy section as the privacy policy.
- No tracking, no third-party SDKs.

## Review notes (paste into App Review Information)

> Windowsill is a menu bar app (no Dock icon). Click the cloud icon in the menu bar. To see the
> effect immediately without waiting for real weather, choose Weather › Snow from the menu; snow
> falls on the desktop (behind windows) and piles up behind the Dock. Location permission is
> requested only if the user chooses "Use My Location"; otherwise they can search for a city.
> The app makes network requests only to api.open-meteo.com and geocoding-api.open-meteo.com.

## Screenshots

Mac App Store screenshots must be 1280×800, 1440×900, 2560×1600 or 2880×1800. Suggested set:

1. A snowy desktop with the drift behind the Dock (Medium intensity).
2. Rain at dusk with the menu open, showing Weather ▸.
3. A clear night with the moon.
4. Settings › Weather (intensity, layer, effects).

Turn off Settings › Advanced › "Hide weather from screenshots and screen sharing" before capturing.

## Guideline checklist

| Guideline | How Windowsill meets it |
|---|---|
| 2.4.5(i) Sandbox | Fully sandboxed, minimal entitlements |
| 2.4.5(iii) Auto-launch | Login item only when the user turns it on (SMAppService) |
| 2.5.1 Public APIs | Window levels, CGWindowList bounds (no Screen Recording), CoreLocation |
| 3.1.1 Payments | No donation links in this build |
| 4.0 Design | Native menu, Settings and welcome panel; respects Reduce Motion |
| 5.1.1 Privacy | Location asked for only on explicit choice; purpose string explains rounding |
