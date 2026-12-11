# Contributing to Windowsill

Thanks for wanting to help. Windowsill is a small, craft-focused project: the goal is weather that
feels calm and physical, and never gets in the way. Contributions that make it calmer, more
beautiful, more courteous with battery, or more accessible are the most welcome.

## Before you start

- For anything bigger than a small fix, open an issue (or a discussion) first so we can agree on
  the approach. It saves you rework.
- Read [CLAUDE.md](CLAUDE.md). Despite the name, it's the project's architecture notes,
  conventions and decisions log, and it applies to humans too.

## Building

You need macOS 14 or later, Xcode 16 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
scripts/bootstrap.sh          # generates Windowsill.xcodeproj and opens it
```

The Xcode project is generated from `project.yml` and isn't committed. If you add or remove files,
run `xcodegen generate` again. Don't commit changes made through Xcode's project editor; put them in
`project.yml` or the files in `Config/`.

Run the fast logic tests without Xcode:

```sh
cd Packages/WindowsillCore && swift test
```

## Guidelines

- **Swift 6 with strict concurrency.** No new warnings.
- **Logic goes in `WindowsillCore`** when it doesn't need AppKit or Metal, with tests.
- **No new dependencies** without discussion. Apple frameworks first.
- **No network calls** other than Open-Meteo, and no analytics or data collection of any kind.
- **Performance is a feature.** Check the debug overlay before and after any rendering change and
  include the numbers in your pull request.
- **Motion:** easing, inertia, natural variation. Nothing pops in, nothing loops visibly, nothing
  flashes beyond the limits in CLAUDE.md. Respect Reduce Motion.
- **Formatting:** `swift format --in-place --recursive App Packages` (config in `.swift-format`).
- **Copy:** sentence case in Settings, title case in menus, curly apostrophes.

## Pull requests

Keep them focused on one change. Fill in the template, and for anything visual include a short
screen recording. CI must pass.

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE)
and that you'll follow the [Code of Conduct](CODE_OF_CONDUCT.md).
