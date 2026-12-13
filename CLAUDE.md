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
  Settings/                     AppSettings (@Observable + UserDefaults), Settings panes + window controller
  Services/                     Open-Meteo client, weather polling, location, cache (StateStore),
                                Dock preferences (Direct), Sparkle updater (Direct), CPU usage
  Overlay/                      OverlayController, OverlayWindow (one per display), SceneView
                                (CAMetalLayer + display link + simulation)
  Renderer/                     SceneRenderer protocol, MetalSceneRenderer, Shaders.metal
  Environment/                  EnvironmentMonitor (lock, sleep, power, thermal, Reduce Motion,
                                window coverage via CGWindowList bounds)
  Debug/                        DebugOverlayView
  Welcome/                      first-run panel, city search
App/Resources/                  Info.plist, asset catalog
Packages/WindowsillCore/        Foundation-only logic + Swift Testing tests
docs/                           BRIEF.md (original brief), CLAUDE_PROJECT.md (Claude Project setup)
```

## Architecture

- **WindowsillCore** (SPM package, Foundation only): conditions, preview weather, preferences enums,
  formatting, pause schedule, forced weather, temperature unit preference. Coming: WMO mapping, SceneDirector, Dock geometry, heightfield.
  Anything testable without AppKit/Metal goes here.
- **AppModel** (`@MainActor @Observable`): what the menu bar shows; preview weather; pause state.
- **AppSettings** (`@MainActor @Observable`): every preference, written through to UserDefaults
  in `didSet`. Keys are namespaced strings (`scene.intensity`, …).
- **Data flow:** `WeatherService` (every 15 min) → `AppModel.liveSnapshot` → `SceneDirector` target
  (or a forced weather) → each display's `SceneView` asks `sceneConfig(at:)` every frame → steps its
  `WeatherSimulation` → `MetalSceneRenderer` draws light, settled snow, then particles.
- **Courtesy:** `EnvironmentMonitor` + occlusion → `RenderPolicy.decide` per display → SceneView runs
  its display link at a capped rate, draws one still frame, or clears and stops. A scene with nothing
  to draw idles (no display link) until the target changes.
- Everything app-side is `@MainActor`; only `Sendable` values cross into async work.

## Build flavours

| | Direct (`Windowsill`) | App Store (`Windowsill-AppStore`) |
|---|---|---|
| Sandbox | yes | yes |
| Compilation condition | `DIRECT` | `APPSTORE` |
| Sparkle | yes (off until `WS_SPARKLE_PUBLIC_KEY` is set) | no |
| Extra entitlements | read-only `com.apple.dock` shared pref; Sparkle installer mach-lookup | none |
| Product name | Windowsill.app | Windowsill-AppStore.app (display name "Windowsill") |

Both targets compile the same sources. Gate differences with `#if DIRECT`, never by target membership.

## Conventions

- Swift 6, strict concurrency complete, macOS 14+. No `@unchecked Sendable` or
  `nonisolated(unsafe)` without a comment explaining why it's safe.
- UI copy: sentence case in Settings, title case in menu items (macOS HIG). Curly apostrophes.
  Temperatures use a true minus sign (U+2212).
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`).
- Formatting: `swift format` with `.swift-format` (120 columns, 4 spaces). CI enforces it (Linux job).
- Localization: UI strings live in `App/Resources/Localizable.xcstrings`. Display names that come from
  `WindowsillCore` are plain `String`s and not localized yet; move them to `LocalizedStringResource` before
  adding a second language.
- CI: Linux runs core tests and format (cheap); macOS (`macos-26`, Xcode pinned) only builds. Actions are
  pinned by commit SHA and XcodeGen by version + checksum. Bump them deliberately (Dependabot proposes).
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
3. **Pile baseline is the Dock's top edge** within the Dock span; beside it, snow lies on the screen's
   bottom edge and banks up against the Dock's ends like a drift against a wall. Slumping compares
   the real surface, so snow slides off the Dock's ends onto the bank. Max height on top of the Dock
   is about 20–28 pt.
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
    is the compiler of record, and the user runs builds on their Mac for visual checks.
14. **Weather is a menu feature, not a debug tool.** "Preview Weather" became **Weather ▸** (Live, or force
    Snow, Heavy Snow, Rain, Drizzle, Storm, Sun, Fog, Clear Night), second in the menu, persisted until the
    user picks Live. Forced transitions should be quick (3–5 s), unlike live ones (30–60 s).
15. **Settings window is ours** (`SettingsWindowController`, toolbar-style `NSTabViewController`), not
    SwiftUI's `Settings` scene, which opens behind other apps in menu bar apps.
16. **Temperature unit defaults to "Same as System Settings"**, read via `UnitTemperature(forLocale:usage:)`.
17. **App Store build has no Support link** (guideline 3.1.1 forbids external tips). `#if DIRECT` gates it.
18. **Debug overlay toggle is in the menu only in Debug builds**; release users find it in Settings › Advanced.
19. **Unshipped effects are hidden**, not shown as "coming later".
20. **First-run welcome panel: yes** ("Where's your window?": location or city, flakes start behind it,
    open-at-login checkbox off by default). Lands with real weather in M5.
21. **Calm, clear nights show a faint moon** in the real phase, crossing the upper screen from
    moonrise (left) to moonset (right) on its real path, hidden while it's below the horizon
    (computed locally, no network).
22. **The menu bar icon mirrors what's on screen.** Forced weather shows its condition symbol alone (no
    temperature, since the real one wouldn't match); live weather shows symbol + real temperature (toggle).

23. **Particles are simulated on the CPU, drawn on the GPU** (instanced quads). Deviation from the
    brief's "simulated on the GPU": at a few thousand particles the update costs microseconds;
    landing and accumulation stay simple and unit-testable; energy is dominated by frame rate and
    compositing, which the courtesy rules control.
24. **Side Docks:** snow can't settle on a vertical edge, so the drift banks into the bottom corner on
    the Dock's side.
25. **The pile sits on the Dock's top edge, not under the Dock:** the Dock is translucent, so snow
    drawn beneath it would tint the Dock white.
26. **Hide from screen capture is on by default** (`sharingType = .none`); Settings › Advanced turns it off.
27. **Idle when there's nothing to draw:** no particles, no pile, no light → the display link stops.
28. **Night doesn't darken the desktop**; it cools and dims the snow and rain palettes only.
29. **The pile is saved per display** (UUID + Dock edge + width) every 5 minutes and at quit.
30. **Accumulation rate:** steady heavy snow fills the drift in about 15–20 minutes; above freezing a
    full drift melts in roughly 6–30 minutes depending on temperature.
31. **Desktop coverage:** below 3 % of the desktop uncovered (sampled from window bounds every 2 s),
    Desktop mode stops drawing.
32. **User changes blend in over 4 s, weather changes over 45 s.** Picking a weather, going back to
    Live, or toggling an effect responds quickly; only the weather itself drifts slowly. Going back
    to Live also refetches if the data is over 10 minutes old.
33. **The sun follows the real day:** sunrise (left) → solar noon (top) → sunset (right), using
    Open-Meteo's sunrise/sunset or the local solar calculation; height is relative to today's noon
    elevation so it always peaks at the top. Warm tint in the first and last fifth of the day.
34. **Clear nights show faint twinkling stars and a deep-blue glow along the top**, plus the moon.
35. **Rain and snow bring a faint band of cloud along the top**, pale for snow, darker for rain,
    darkest for storms, drifting with the wind.
36. **Intensity scales light as well as particles:** sun, fog, clouds and the night sky are ×0.75 at
    Subtle, ×1 at Medium, ×1.6 at Full (capped so nothing turns opaque).
37. **App icon and DMG art are generated from code** (`scripts/make-icon.py`,
    `scripts/make-dmg-backdrop.py`, `packaging/dmg/make-background.swift`) so they're reproducible
    and editable. The DMG is a snowy dusk; its mid-tone sky keeps Finder's labels readable in both
    light and dark appearance.
38. **Free distribution:** without a Developer ID, releases are unsigned and installed with
    `scripts/install.sh` (curl → no quarantine, so no Gatekeeper prompt; verifies `SHA256SUMS`).
    The Release workflow switches to signed + notarized automatically once the secrets exist.
39. **README screenshots are real captures**, made by `.github/workflows/screenshots.yml` on a
    GitHub Mac over real Unsplash photographs, one per weather, fetched by the workflow (credits in
    the README). Launch options for that:
    `-demo.fullDrift YES`, `-demo.ignoreReduceMotion YES` (the runners have Reduce Motion on),
    `-privacy.hidesFromScreenCapture NO`, `-scene.forcedWeather …`, `-scene.intensity …`.
40. **Light is additive** (colour with little alpha), so sun and glows brighten rather than tint
    toward grey. Any pixel that adds colour keeps alpha ≥ 1/255: macOS drops alpha-0 pixels, which
    otherwise left a hard edge where the glow faded out. The light pass is dithered against banding.
41. **Security posture** (see SECURITY.md): no unverified download ever runs near a secret
    (packaging deps hash-pinned, Sparkle tools checksum-verified, packaging steps have no secrets);
    Release builds drop `get-task-allow` (CI enforces it); network responses capped at 512 KB, TLS
    1.2+; Sparkle verifies before extracting; the installer requires checksums, a GitHub-release
    origin, a valid signature and the expected bundle ID; workflows default to read-only tokens.
42. **Frame cadence follows change, not the display.** Full rate only while something moves
    (particles, a blend, lightning); 12 fps for slow light (sun drift, twinkle, fog); otherwise one
    still frame and the display link stops. Displays wake only when the scene target actually changes.
43. **Settings changes are scoped:** each key re-applies only what it affects, and unchanged values
    aren't written back. The window-coverage poll runs only when Desktop mode or window caps need it.
44. **Stale work is dropped, not raced:** weather responses carry a generation number, location
    requests a batch id; a saved drift older than 24 h isn't restored.
45. **Releases carry build provenance** (GitHub attestations) and the installer verifies it when `gh`
    is available. Signing keychains are created per step and deleted immediately.
46. **Snow looks like snow:** the drift's shape varies by a fixed per-position catchment (hummocks over
    minutes), and the pile shader carves lumps, crumbs, blue shade, lit faces and glints on top of
    the heightfield, fixed to the screen so nothing shimmers. Flakes have irregular outlines, flutter,
    and rare big out-of-focus clumps.
47. **The screen is a pane of glass:** raindrops bead, sit, run and dry (CPU particles, kind 2);
    frost feathers in from the corners below freezing (polar noise, never grid-aligned; a still frame).
    Both have their own toggles. Sunbeams appear only when the sun is low; dry days show real cloud
    cover. No screen capture is used for any of it.
48. **Welcome is a frosted pane with a live preview**, two steps (place, then intensity on the real
    desktop), dissolves on Done (spilling snow when it's snowing), then points at the menu bar icon.
49. **App icon "First light"** (`scripts/make-icon.py`, Pillow + numpy): dawn sky, big low sun, lumpy
    drifts, a whisper of glass (one sheen, corner frost) so macOS 26's own glass doesn't double it.
    The mounted DMG uses it as its volume icon.
50. **Adoption is counted without the app:** weekly public GitHub numbers on a `stats` branch and an
    optional cookieless GoatCounter on the landing page (`docs/TRACKING.md`). The app never phones home.

## Open product questions

Tracked on the user flow whiteboard: https://claude.ai/artifact/4zZ6UDQy3Uj6TnJnb4AaVf

- A separate always-visible strip for the Dock drift, so maximized windows don't hide it?
- Forecast that feels nothing like a weather app: the scene foreshadows (light cools, a first drop or flake
  ~30 min ahead) plus one sentence in the menu?
- Mode names: "Behind Windows" / "Over Windows" instead of Desktop / Overlay?

## Particle budgets (planned, tune by eye)

| | Subtle | Medium | Full |
|---|---|---|---|
| Snow flakes | 350 | 1 000 | 2 500 |
| Rain streaks | 250 | 800 | 1 800 |
| Splashes (pool) | 64 | 64 | 64 |

## Milestones

All ten are implemented and build in CI. Visual tuning and the CPU/energy measurements need a
person at the Mac (see the checklist in the last hand-over).

1. Skeleton ✅ 2. Desktop overlay, Dock geometry, debug overlay ✅ 3. Metal renderer + snow ✅
4. Accumulation + melt ✅ 5. Open-Meteo, location, cache, WMO, welcome panel ✅ 6. Rain + transitions ✅
7. Courtesy ✅ 8. README, RELEASING, release workflow, Sparkle, Homebrew cask ✅
9. Overlay mode + window caps ✅ 10. Sun, fog, storm, night + moon, App Store prep ✅

Not yet done: performance measured on real hardware; hero GIF; signing secrets.
