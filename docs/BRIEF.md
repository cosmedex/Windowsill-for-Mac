# Windowsill: original brief

The founding brief, kept verbatim as the source of truth for intent. Where later decisions differ,
[CLAUDE.md](../CLAUDE.md)'s decisions log wins.

---

You are building Windowsill, a free, open source macOS menu bar app that shows the real local weather on the user's desktop as ambient animation. When it snows outside, it snows on the screen and drifts pile up behind the Dock. When it rains, rain falls. On a bright clear day, warm light glows from a corner of the screen. Its whole job is atmosphere: it should feel calm and well made, and never get in the way.

I'm a UX/UI designer and UI developer. I care a lot about motion quality and restraint. Treat this as a craft project, not a demo.

## How to work

1. Plan before you write code. Read this whole brief, then give me a short technical plan: architecture, the rendering approach you chose and why, the folder structure, and any risks. Wait for my OK before building.
2. Create a CLAUDE.md at the repo root that records the architecture, conventions, build commands and the decisions we make, and keep it current.
3. Work in the milestones below, in order. Commit at the end of each milestone with a clear message. Don't start the next milestone until the current one builds cleanly and I've confirmed it looks right.
4. You can't see the screen, so after each visual milestone tell me exactly what to look at and what "correct" looks like. Put a debug overlay behind a menu toggle (FPS, particle count, current condition, Dock rect, CPU estimate) so I can report back accurate numbers.
5. Prefer a small number of well understood Apple frameworks over dependencies. Justify every third party package.
6. If something in this brief is technically wrong or a bad idea, say so and propose something better instead of following it blindly.

## Tech stack

- Swift 6 with strict concurrency, targeting macOS 14 Sonoma and later.
- XcodeGen (project.yml) so the Xcode project is generated from text and stays diff friendly. Commit project.yml, not the .xcodeproj.
- SwiftUI for the menu bar UI (MenuBarExtra) and the Settings window. AppKit for the overlay windows.
- LSUIElement = YES so there's no Dock icon. Launch at login through SMAppService.
- Rendering: aim for one Metal view (MTKView) per display, with particles simulated on the GPU and drawn as instanced quads. SpriteKit or CAEmitterLayer is fine for a first prototype if it gets us to something visible faster, but the renderer must sit behind a protocol so it can be swapped out. Recommend one in your plan.
- No analytics, no accounts, no network calls besides weather and geocoding. No data collection of any kind in v1.
- Mac App Store ready from day one: the app must run fully inside the App Sandbox (entitlements: network client, location). Never rely on anything the sandbox blocks in core features. Anything that needs to live outside the sandbox (for example reading com.apple.dock preferences, or Sparkle) goes behind a DIRECT build flag with a sandbox safe fallback.
- Two build configurations from the same code: Direct (notarized DMG with Sparkle updates, launched first) and App Store (sandboxed, no Sparkle, submitted later).

## Architecture (suggested, push back if you'd do it differently)

- WeatherService: fetches and caches current conditions.
- LocationService: CoreLocation, with a manual city fallback.
- SceneDirector: maps the weather to a SceneConfig (effect types, intensity, wind vector, temperature, day or night, sun position) and handles smooth transitions between configs.
- OverlayController: owns one transparent overlay window per NSScreen and reacts to display, Space and Dock changes.
- Renderer protocol with a Metal implementation: particles, the accumulation heightfield and light effects.
- EnvironmentMonitor: battery, Low Power Mode, fullscreen and occlusion, Reduce Motion and thermal state, which together decide whether to throttle or pause.
- Settings: @Observable and persisted with UserDefaults.

## Overlay windows

- Borderless, transparent (isOpaque = false, backgroundColor = .clear), ignoresMouseEvents = true, no shadow.
- collectionBehavior: .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone.
- Two layer modes, chosen in Settings and the menu:
  - Desktop mode (the default and the priority): weather lives only on the desktop. The window sits just above the desktop icon level and behind every app window, so app windows cover the weather the way they cover the wallpaper. Build this mode completely first, including snow piling behind the Dock, and make it excellent before touching Overlay mode.
  - Overlay mode (opt in): the window sits above normal app windows but just below the Dock's window level, so the Dock still sits in front of any snow piled behind it. Particles fall over windows and never take clicks. Snow settling on window tops only happens in this mode.
- One window per display. Rebuild on NSApplication.didChangeScreenParametersNotification. Handle the notch, Stage Manager and displays with different scale factors.

## Weather data

- Use Open-Meteo (api.open-meteo.com/v1/forecast). It's free and needs no API key, which is ideal for an open source project. Request current= fields: weather_code, temperature_2m, precipitation, rain, snowfall, cloud_cover, wind_speed_10m, wind_direction_10m, is_day, visibility, plus daily=sunrise,sunset.
- Use the Open-Meteo geocoding API for manual city search.
- Poll every 15 minutes, with backoff on failure. Cache the last result to disk so the scene restores instantly on launch. When offline, keep the last scene and fade toward calm.
- Round coordinates to 2 decimal places before sending them anywhere. Write this down in the README's privacy section.
- Map WMO weather codes to conditions: clear, partly cloudy, overcast, fog, drizzle, rain, heavy rain, freezing rain, snow, heavy snow, thunderstorm. Precipitation amount and wind speed drive intensity and angle, so drizzle and a downpour must look clearly different.

## Effects

Ship v1 with snow and rain done really well. Everything else comes later.

### Snow (v1, the hero feature)

- Flakes in several depth layers with parallax, varied in size, softness and opacity. They sway, and wind pushes them sideways.
- Accumulation behind the Dock: keep a 1D heightfield along the bottom of each screen. Flakes landing near the Dock add to it, piling up taller just behind the Dock and tapering off naturally on either side. The pile should look soft, with a slightly bumpy silhouette and subtle shading, not a flat rectangle.
- Work out the Dock's edge, position and size from the gap between NSScreen.frame and visibleFrame. This must work inside the sandbox and is the primary method. In the Direct build only, reading the com.apple.dock defaults may refine orientation and autohide. When the Dock is on the left or right, the pile collects along that edge. When the Dock auto-hides, the pile falls back to the bottom edge of the screen.
- How deep the pile gets should follow how much it's really snowing, capped at a tasteful maximum height. When snow stops and the temperature is above freezing, it slowly melts and sinks away over minutes, not seconds.

### Rain (v1)

- Thin, motion blurred streaks with angle set by the wind, in a few depth layers. Small splash particles along the bottom edge, used sparingly. Heavy rain is denser and faster, drizzle is sparse and fine.

### Later milestones

- Sun: a soft warm radial glow in the corner nearest the real sun direction (from the time and latitude), strongest at midday on clear days, with a warm tint near sunrise and sunset.
- Fog: slow drifting translucent noise layers.
- Thunderstorm: rain plus a rare, subtle screen brightening flash. Include a strict photosensitivity safe limit and turn it off completely when Reduce Motion is on.
- Snow on windows (Overlay mode only): read window bounds with CGWindowListCopyWindowInfo (bounds don't need Screen Recording permission) and let thin snow caps collect along the top edges of visible windows.
- Night: dimmer, cooler palettes after sunset.

Transitions: changing conditions crossfade over 30 to 60 seconds. Snow starts with a few flakes and builds up. Nothing ever pops in.

## Performance and courtesy (hard requirements)

- Budget: under about 3% CPU and "Low" Energy Impact in Activity Monitor on an M1 at medium intensity. Measure it and report the numbers.
- Pause rendering completely when the overlay is fully covered (NSWindow.occlusionState), when the frontmost app is fullscreen, when the display sleeps, and when the screen is locked.
- On battery power: cap at 30 fps by default (with a setting to change it). In Low Power Mode or a serious thermal state: pause, or drop to a minimal static scene.
- Respect accessibilityDisplayShouldReduceMotion: show a still, gently shaded version, with no falling particles and no flashes.
- Particle counts are fixed in advance per intensity tier. No unbounded allocation.

## Menu bar and Settings

- Menu bar icon: an SF Symbol that matches the current condition, plus the temperature (temperature can be turned off).
- Menu items: current condition and location, Pause for 1 hour, Pause until tomorrow, Intensity (Subtle / Medium / Full), Mode (Desktop / Overlay), Preview Weather (force snow, heavy snow, rain, drizzle, storm, sun, fog, clear; essential for testing and demos), Settings, Support Windowsill (opens the donation page), Quit.
- Settings window: location (automatic or manual city search), units, intensity, per effect toggles, layer mode, battery behavior, which displays to show on, launch at login, debug overlay, and an About pane with a link to the GitHub repo and the donation page.
- Location permission is asked for only when the user picks automatic location, with a clear explanation. If they say no, fall back to manual city gracefully.

## Open source setup

- MIT license, README.md with a hero GIF placeholder, feature list, install steps, privacy section, build from source instructions and an FAQ (for example, "will this drain my battery?").
- CONTRIBUTING.md, issue and PR templates, .gitignore for Xcode, and SwiftLint (or swift-format) config.
- GitHub Actions: build and test on macos-latest for every push and PR.
- Distribution plan: launch as a notarized DMG on GitHub Releases plus a Homebrew cask (brew install --cask windowsill), with Sparkle updates in the Direct build. Submit the sandboxed App Store build later, once people like it. Both need an Apple Developer ID; document the signing and notarization steps (notarytool, stapling) in RELEASING.md, and write a GitHub Actions release workflow that I can turn on once I have the certificates.
- Support: add a .github/FUNDING.yml for GitHub Sponsors and Ko-fi (placeholders I'll fill in), a short "Support the project" section in the README, and the menu item above. No nag screens, ever.

## Testing

- Unit tests for WMO code mapping, SceneDirector transitions, Dock geometry calculation (every edge, with and without autohide, several screen sizes) and heightfield accumulation and melt logic.
- A fake weather provider so the whole app can run offline with scripted weather sequences.

## Milestones

1. Skeleton: XcodeGen project, menu bar app, launch at login, Settings shell, CLAUDE.md, CI building successfully.
2. Desktop overlay: transparent click-through windows on every display in Desktop mode, Dock geometry detection, and a debug overlay that draws the Dock rect. (Overlay mode comes later.)
3. Renderer and snow: Metal (or prototype) particle system with snow falling under Preview Weather. Performance numbers reported.
4. Accumulation: heightfield piling behind the Dock for every Dock position and autohide, plus melting.
5. Real weather: Open-Meteo, location, caching, WMO mapping, live intensity and wind.
6. Rain and transitions.
7. Courtesy: occlusion and fullscreen pausing, battery and Low Power Mode, Reduce Motion, thermal state.
8. Open source polish: README, license, templates, release docs.
9. Overlay mode: the opt in layer above app windows, then snow settling on window tops.
10. Stretch goals: sun, fog, storm, night palettes, and App Store submission prep.

## Design principles

- Ambient, never attention seeking. If someone notices Windowsill while they're working, it's too much.
- Default to Subtle. Users can turn it up.
- Motion should feel physical: easing, inertia and natural variation. No synchronized or obviously looping patterns.
- It's always better to show less, beautifully, than more, cheaply.
