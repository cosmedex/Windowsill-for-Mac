# Contributing

Windowsill is a small, craft-focused project. Changes that make it calmer, more beautiful, lighter
on the battery, or more accessible are the most welcome. For anything bigger than a fix, open an
issue first so we can agree on the approach.

## Set up

```sh
scripts/bootstrap.sh                       # XcodeGen + generate + open the project
cd Packages/WindowsillCore && swift test   # logic tests, no Xcode needed
```

The Xcode project is generated from `project.yml` and isn't committed: change `project.yml` or
`Config/`, then run `xcodegen generate`.

To try someone's build without Xcode, download its DMG (or a CI run's **Windowsill-test-dmg**) and
run `bash scripts/install.sh path/to/file.zip`.

## Guidelines

- Read [CLAUDE.md](CLAUDE.md): architecture, conventions and the decisions log.
- Swift 6, strict concurrency, no new warnings. Logic that doesn't need AppKit or Metal goes in
  `WindowsillCore`, with tests.
- No new dependencies or network calls without discussion. No analytics, ever.
- Motion: eased, physical, never looping visibly, nothing pops in. Respect Reduce Motion.
- Rendering changes: include debug overlay numbers (Settings › Advanced) before and after.
- Format with `swift format --in-place --recursive App Packages`. CI checks it.

## Pull requests

One change per PR, the template filled in, and a short screen recording for anything visual.
CI must pass. Contributions are MIT licensed and follow the [Code of Conduct](CODE_OF_CONDUCT.md).
