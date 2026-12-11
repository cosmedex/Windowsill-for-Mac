# Windowsill: notes for Claude and contributors

Windowsill is a free, open source macOS menu bar app that shows the real local weather on the
desktop as ambient animation. Its whole job is atmosphere: calm, well made, never in the way.

## Design principles (these override convenience)

- Ambient, never attention seeking. If someone notices it while working, it's too much.
- Default to Subtle. Users turn it up.
- Motion feels physical: easing, inertia, natural variation. No synchronized or visibly looping patterns.
- Show less, beautifully, rather than more, cheaply. Nothing ever pops in.

## Build commands

```sh
brew install xcodegen          # once
xcodegen generate              # after any change to project.yml or adding/removing files
open Windowsill.xcodeproj      # scheme "Windowsill" (Direct) or "Windowsill-AppStore"
scripts/bootstrap.sh           # does the three steps above

cd Packages/WindowsillCore && swift test        # fast logic tests, no Xcode project needed

xcodebuild build -project Windowsill.xcodeproj -scheme Windowsill \
  -destination 'platform=macOS' CODE_SIGN_IDENTITY=-
```

The `.xcodeproj` is generated and git-ignored. Never edit it by hand; change `project.yml`.

## Layout

```
project.yml                     XcodeGen spec (two app targets sharing one source tree)
Config/                         xcconfigs and entitlements per build flavour
App/Sources/
  App/                          @main, AppModel, links
  MenuBar/                      MenuBarExtra label and menu
  Settings/                     AppSettings (@Observable + UserDefaults) and Settings window
  Services/                     LaunchAtLogin, DisplayIdentity; later Weather, Location
  Overlay/        (M2)          OverlayController + one transparent window per NSScreen
  Environment/    (M7)          EnvironmentMonitor -> RenderPolicy
  Debug/          (M2)          debug overlay
App/Renderer/     (M3)          SceneRenderer protocol, Metal implementation, .metal shaders
App/Resources/                  Info.plist, asset catalog
Packages/WindowsillCore/        Foundation-only logic + Swift Testing tests
```

## Architecture

- **WindowsillCore** (SPM package, Foundation only): conditions, preview weather, preferences enums,
  formatting, pause schedule. Coming: WMO mapping, SceneDirector, Dock geometry, heightfield.
  Anything testable without AppKit/Metal goes here.
- **AppModel** (`@MainActor @Observable`): what the menu bar shows; preview weather; pause state.
- **AppSettings** (`@MainActor @Observable`): every preference, written through to UserDefaults
  in `didSet`. Keys are namespaced strings (`scene.intensity`, …).
- Coming: WeatherService (actor, `WeatherProvider` protocol: Open-Meteo + scripted fake),
  LocationService, SceneDirector (pure value type, time-based transitions), OverlayController,
  SceneRenderer (Metal), EnvironmentMonitor (produces `.full(fps)` / `.still` / `.paused`).
- Only `Sendable` value types (`SceneConfig`, snapshots) cross concurrency domains.

## Build flavours

| | Direct (`Windowsill`) | App Store (`Windowsill-AppStore`) |
|---|---|---|
| Sandbox | yes | yes |
| Compilation condition | `DIRECT` | `APPSTORE` |
| Sparkle | yes (added in M8) | no |
| Extra entitlement | read-only `com.apple.dock` shared pref (M2) | none |
| Product name | Windowsill.app | Windowsill-AppStore.app (display name "Windowsill") |

Both targets compile the same sources. Gate differences with `#if DIRECT`, never by target membership.

## Conventions

- Swift 6, strict concurrency complete, macOS 14+. No `@unchecked Sendable` or
  `nonisolated(unsafe)` without a comment explaining why it's safe.
- UI copy: sentence case in Settings, title case in menu items (macOS HIG). Curly apostrophes.
  Temperatures use a true minus sign (U+2212).
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`).
- Formatting: `swift format` with `.swift-format` (120 columns, 4 spaces). CI lint is advisory for now.
- Dependencies: Apple frameworks only. Sole planned exception: Sparkle (Direct target only).
- No analytics, accounts or network calls other than Open-Meteo weather + geocoding.
  Coordinates are rounded to 2 decimal places before leaving the Mac.
- Commit at the end of each milestone; a milestone isn't done until CI is green and the user has
  confirmed it looks right.

## Decisions log

1. **Metal from the start, no SpriteKit/CAEmitterLayer prototype.** Accumulation needs to know where
   particles land; CAEmitterLayer can't report that, and a SpriteKit prototype would be thrown away.
2. **Dock length is estimated.** `frame` vs `visibleFrame` gives edge and thickness only. Sandbox:
   assume a centred Dock of estimated length, with a soft taper that hides error. Direct: refine from
   `com.apple.dock` tile size and item counts. Accessibility API rejected (permission prompt, App Store risk).
3. **Pile baseline is the Dock's top edge** within the Dock span (a drift banked behind the Dock),
   tapering to the screen edge either side. Max height refers to the visible part (about 20–28 pt).
4. **Sun corner uses a convention, not compass direction:** morning bottom-left, noon top-centre,
   evening bottom-right; height follows real solar elevation.
5. **Desktop mode window sits behind desktop icons** (`desktopWindow + 1`), like weather in the
   wallpaper. Debug toggle to compare with above-icons.
6. **One sandboxed code path for both flavours.** Sparkle 2 supports sandboxed apps.
7. **swift-format instead of SwiftLint** (ships with the toolchain).
8. **Lightning limit:** at most one flash per 20 s, < 8 % luminance increase, ≥ 150 ms ramps,
   never with Reduce Motion.
9. **Open-Meteo attribution** (CC BY 4.0) shown in About and README.
10. **"Pause until tomorrow" resumes at 07:00 the next day**, not midnight.
11. **Default location mode is manual** until the user opts into Automatic, so the location prompt
    only ever appears after an explicit choice.
12. **Two app targets instead of per-configuration package linking:** XcodeGen can't cleanly link
    Sparkle in only some configurations of one target.
13. **Workflow:** code is written in a Linux cloud session without Xcode; GitHub Actions
    (macos-latest) is the compiler of record, and the user runs builds on their Mac for visual checks.

## Particle budgets (planned, tune by eye)

| | Subtle | Medium | Full |
|---|---|---|---|
| Snow flakes | 350 | 1 000 | 2 500 |
| Rain streaks | 250 | 800 | 1 800 |
| Splashes (pool) | 64 | 64 | 64 |

## Milestones

1. Skeleton (in progress): XcodeGen, menu bar, launch at login, Settings shell, CLAUDE.md, CI
2. Desktop overlay windows, Dock geometry, debug overlay
3. Metal renderer + snow, performance numbers
4. Accumulation heightfield + melt
5. Open-Meteo, location, caching, WMO mapping
6. Rain + transitions
7. Courtesy: occlusion, fullscreen, battery, Low Power, Reduce Motion, thermal
8. Open source polish, release docs, Sparkle
9. Overlay mode + snow on window tops
10. Sun, fog, storm, night palettes, App Store prep
