# Windowsill: product one-pager

**Owner:** [@cosmedex](https://github.com/cosmedex) · **Status:** v0.1 shipped · **Platform:** macOS 14+, menu bar

## The idea

A weather app that never shows you a number. Windowsill turns your desktop into a window: when it
snows outside, snow falls behind your windows and drifts up against the Dock. When it rains, drops
bead on the glass. It's a small daily delight, not a tool.

## The problem

Weather apps answer "what's the forecast?" Nobody asks them "what does it feel like out there?"
People working indoors all day lose touch with the day outside: the first snow, a storm rolling in,
the light going golden. Live wallpapers fill that gap with loops that have nothing to do with the
real world, and they cost battery.

## Who it's for

People who sit at a Mac all day and care how it feels: designers, developers, writers. They curate
their desktop and notice craft, and they hate anything that nags or drains.

## Delight principles

1. **Noticed, never needed.** It rewards a glance and asks for nothing. If it pulls focus, it's too much.
2. **Real, not random.** Every flake comes from the actual weather outside: real wind, the real
   sunrise, tonight's moon phase.
3. **Physical, not looped.** Snow piles up lumpy and melts when it warms. Drops sit, then run. No
   two minutes look alike.
4. **Small surprises.** It spills snow onto the desktop when the welcome closes, frost appears on
   freezing mornings, and the drift is still there after a restart.
5. **Courteous by default.** It disappears when you're busy, in full screen, on battery, or not looking.

## What it does (v0.1)

- Live weather on the desktop: snow, rain, storm, sun, fog, cloud, clear night, frost.
- A snow drift behind the Dock that builds, settles and melts in real time.
- Pick any weather from the menu bar, or leave it on Live.
- Intensity of Subtle (the default), Medium or Full. It can sit behind your windows or over them.
- A frosted welcome panel that previews your weather before you commit.

## Not doing, on purpose

| Not doing | Because |
|---|---|
| Forecasts, numbers, charts | Weather apps already do that. Our job is feeling, not information |
| Analytics or accounts | Trust is the product. Nothing leaves the Mac but a weather request |
| Sounds | Delight that interrupts isn't delight |
| A paid tier (for now) | Grow love first. A $99 Developer ID comes before any price |

## Success

| Signal | How we know, with no telemetry | Target at 90 days |
|---|---|---|
| People install it | Release downloads (GitHub) | 2,000 |
| People keep it | Stars, return visits, low uninstall chatter | 300 stars |
| It delights | Unprompted shares: screenshots and "it snowed on my desktop" posts | 25 shares |
| It's courteous | CPU and energy measured per release, issue reports | <1% CPU at rest, 0 battery complaints |

**Guardrail:** if anyone reports it as distracting, that outranks every growth number.

## Risks

- **Seasonal novelty.** Snow sells in December. Sun, fog, frost and night carry it all year.
- **"Is it safe?"** It's unsigned for now. A verified one-line installer and build provenance cover
  that, and notarization follows once traction justifies the $99.
- **Look-alikes** (Snowsill, lo-rain). Our edge is real weather all year, privacy and craft.

## Next

A forecast that doesn't feel like a weather app: the light cools and the first flake drifts down
about 30 minutes before the snow arrives. Then a strip for the drift that stays visible above full
windows, and notarized releases.
