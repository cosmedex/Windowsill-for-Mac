# Windowsill: icon, positioning and growth (December 2026)

Research note, 13 Dec 2026. Sources are linked inline. **Method caveat:** this session's network blocked direct page fetches of macosicons.com, cindori.com, brew.sh and apple.com. Those pages were read through search-engine extracts, and Homebrew's policy was read from its own source repositories (`Homebrew/brew` docs and `Homebrew/brew.sh` blog posts, cloned from GitHub). Claims that rest only on search extracts are marked *(extract)*.

---

## 1. Icon

### What macosicons.com is
A free community gallery of replacement macOS app icons, "100% free to download and created by users like you", with per-app pages (e.g. [Notes, 19 icons](https://macosicons.com/apps/notes), [Google, 22 icons](https://macosicons.com/apps/google)). It publishes no ranking formula. App pages list icons with a per-icon download count in descending order, and the API exposes a `downloads` field, so **popularity = downloads**. The homepage shows recently added icons with dates *(extract, [macosicons.com](https://macosicons.com/))*. Ranking by downloads rewards icons that read instantly in a thumbnail grid.

### What the best icons share
The top downloads on macosicons.com, Apple's own guidance, and [Rogue Amoeba's critique of Tahoe icons](https://weblog.rogueamoeba.com/2026/06/26/free-the-icons/) all point the same way:

| Trait | What works | Source |
|---|---|---|
| Template | Apple's rounded-square grid with the system shadow; no art outside the shape | [HIG app icons](https://developer.apple.com/design/human-interface-guidelines/app-icons) *(extract)* |
| Concept | "Embrace simplicity": one eye-catching graphic or shape built around the app's core idea | HIG *(extract)* |
| Layers | A background plus 1–3 foreground layers. The system adds specular highlights, refraction and translucency | HIG; [Icon Composer docs](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer.md) *(extract)* |
| Appearances | Six: default, dark, clear light/dark, tinted light/dark. Core features must survive all of them | HIG *(extract)* |
| Direction in 2026 | Sharper, bolder colour, *less* superfluous glass (macOS 27 corrects Tahoe's "blurry, dumbed-down" icons) | [TidBITS](https://tidbits.com/2026/06/22/macos-27-golden-gate-sharpens-tahoes-blurry-icons/), [Rogue Amoeba](https://weblog.rogueamoeba.com/2026/06/26/free-the-icons/) *(extract)* |
| Small sizes | A bold silhouette and strong value contrast. Fine detail becomes clutter, worst in dark mode | [liquidglassdesign.com](https://liquidglassdesign.com/blog/liquid-glass-app-icons-icon-composer) *(extract)* |

### C1-glass: honest critique
Reviewed `docs/icon-options/C1-glass.png`, `C1-glass-detail.png`, `small-sizes-c1.png`, `dock-c1-day.jpg` and `dock-c1-dusk.jpg`.

**What works:** the palette is calm and fits the brand (blue hour fading to a peach horizon). The low sun says "the real day". The shape sits on the correct grid (about 824 of 1024 px). It already looks more considered than most indie weather toys.

**What doesn't:**
1. **It's a picture, not an icon.** A horizon landscape with no single hero shape. At Dock size it reads as "a sky wallpaper" or "a weather app". Apple Weather and a dozen wallpaper apps occupy the same visual space. Nothing says *window* or *sill*, which is the name and the hook.
2. **The glass layer fights Liquid Glass.** Baked-in sheen, streaks and droplets duplicate what Tahoe renders itself, and they will look doubled or muddy under system glass. They also vanish in the tinted and clear appearances. In `C1-glass-detail.png` the droplets look like bubbles, not condensation, and the "corner condensation" can't be seen at all.
3. **The dots tell the wrong story.** Small white dots on a deep-blue sky read as **stars** (night), not snow (dawn). Below 128 px they are noise.
4. **The sun is too small.** About 7% of the width: 2 px at 32 px, gone at 16 px (see `small-sizes-c1.png`).
5. **The bottom third washes out.** The drift is white on pale lavender, with very low value contrast. On the light row in `small-sizes-c1.png` the lower edge dissolves into the background, and the drift (your signature) is the weakest element.
6. **No layered source.** A flat PNG works, but it gives up dark and tinted control.

**Will it hold up small?** At 128 px and above, yes. At 32 px it becomes a blue-to-peach gradient square with a dot. At 16 px (Finder list, Spotlight, notification badges) it is a gradient chip, and the glass layer adds nothing.

### Prioritised changes
1. **Rebuild in Icon Composer as layers:** background = sky gradient; foreground 1 = drift; foreground 2 = sun (plus glow). **Delete the baked glass** (sheen, droplets, condensation). Let the system supply the glass, and check all six appearances.
2. **Make the drift the hero:** one bold, crisp curve across the bottom 35–40%, with a cool blue-grey shaded underside for value contrast. It echoes the drift behind the Dock and gives the icon a silhouette.
3. **Make the sun about 2.5× bigger** (18–22% of the width), sitting on the drift's crest with a warm halo. That should give a readable focal point at 32 px.
4. **Remove the scattered dots.** If snow is wanted, use 2–3 large, soft flakes, or none.
5. **Darken the top of the sky one step and keep the edge defined,** so the squircle holds on light Docks and white Finder sidebars.
6. *(Test, optional)* A thin sill line under the drift as the "window" cue. Avoid a framed window with a snow cap: that is exactly [Snowsill's icon](https://github.com/LakshyaBadjatya/Snowsill).

---

## 2. Positioning

The [Cindori roundup](https://cindori.com/how-to/best-mac-customization-apps) picks Backdrop (Cindori's own product) for visuals, BetterTouchTool, Rectangle, Ice and Raycast *(extract)*. In other words, the "customization" category is utility-led, and visual apps there are wallpaper engines.

| App | Price | What it does | Real weather? | Battery courtesy | Privacy / OSS |
|---|---|---|---|---|---|
| **Windowsill** | Free | Real local weather as ambient animation; drift behind the Dock; sun path; moon phase | Yes (Open-Meteo) | Pauses when covered, full screen, locked or asleep; respects battery and Reduce Motion | No analytics; open source (planned); unsigned |
| [lo-rain](https://lo.cafe/lo-rain/) | $9.99 once or $2/mo | Rain, snow and fireflies over the wallpaper; "Live Sky" follows the sun; 280+ wallpapers | Weather-following wallpapers; sun by time zone | n/a | Closed |
| [Snowsill](https://github.com/LakshyaBadjatya/Snowsill) | Free | Snow piles on windows, Dock and widgets; plow, snowman, icicles; rain and fog | Optional, via city and Open-Meteo | Stops when idle; can pause on battery, in full screen or outside winter | No analytics; **source-available**, not OSS |
| [Aeolian](https://github.com/scott-g-robb/Atmos) | Free (noncommercial) | Interactive weather, puddles, wildlife, fireworks | Live Weather (Apple Weather + Open-Meteo) | Low Power Mode cap | PolyForm Noncommercial; asks for screen-capture permission |
| [Live Weather / weatherwall](https://github.com/matvaughn1/weatherwall) | Free | Photo wallpaper with live sky, rain on glass and snow; Qt; cross-platform | Yes (Open-Meteo) | n/a | GPL-3.0; unsigned |
| [Sky Wallpaper](https://apps.apple.com/us/app/sky-wallpaper/id6830748874?mt=12) | App Store | Sky painted to match local weather; rain alerts | Yes | n/a | Closed |
| Snowfall / Snowbank / It's Snowing ([snowfallmac.com](https://snowfallmac.com/), [getsnowbank.app](https://getsnowbank.app/)) | Paid ($4.99 Snowbank) / free | Seasonal snow that piles on windows and the Dock | No | Varies | Closed |
| [Backdrop](https://macplus.pro/backdrop-alternatives-mac.html) | $14.99/yr or $29.99 lifetime | Live and interactive wallpapers | No | n/a | Closed |
| [24 Hour Wallpaper](https://macplus.pro/mac-live-wallpaper-apps-price-no-subscription.html) | Free plus $29.99 lifetime | Photos that change with the time of day | Time only | n/a | Closed |
| Plash ([listing](https://macplus.pro/mac-live-wallpaper-apps-price-no-subscription.html)) | Free | Website as wallpaper; can turn off on battery | No | Yes | Free |
| [Mercury Weather](https://apps.apple.com/us/app/mercury-weather/id1621800675?platform=mac) | $14.99/yr or $59.99 lifetime | Weather app with a menu bar item | Yes (data UI) | n/a | Closed |
| [Stats](https://github.com/exelban/stats) / [Ice](https://github.com/jordanbaird/Ice) / [Bartender](https://brettterpstra.com/2026/05/13/bartender-pro-review/) | Free (MIT) / free (GPL-3) / ~$20 | System monitor / menu bar organisers | No | n/a | Stats and Ice are OSS |

Wallpaper Engine has no macOS version ([overview](https://engine.oprimo.dev/en/guides/wallpaper-engine-for-mac)).

**Distinctive position:** the only *open-source, calm-by-default* app that turns the **real local weather** into ambient desktop atmosphere, and whose courtesy (pause when unseen, battery and Reduce Motion aware) and privacy (no analytics, rounded coordinates) are part of the product rather than an afterthought. The competitors are either toys (piles, plows, snowmen), wallpaper stores, or data-first weather apps.

**One-liner:** *"Windowsill: the weather outside, quietly on your desktop. Free, open source, and it never tracks you."*

**Closest three competitors:** **lo-rain** (polished, paid, launched in December 2026, overlapping "live sky" and weather), **Snowsill** (free, Open-Meteo, Dock and window snow; near-identical name and concept), and **Aeolian** (free, live weather, Metal, menu bar).

**Risks**

| Risk | Mitigation |
|---|---|
| **Name and concept collision with Snowsill** (also a menu bar app, Open-Meteo, "the name comes from a window sill") | Lead with "real weather all year" and "calm", not snow. Show sun, fog and moon first. Point to OSS and a stricter privacy promise as the differences |
| "It's a toy" | Show restraint (Subtle default), real data and energy numbers. Frame it as ambience, not a gag |
| Seasonal snow appeal | Every launch asset should show sunrise, rain, fog and moon too. A December launch rides the snow wave; re-post the sun and moon story in spring |
| Battery fears | Publish measured CPU and energy (still a TODO in CLAUDE.md) before launch. Snowsill already claims "3–4% CPU" |
| Unsigned install friction | See §3 |

---

## 3. Growth without an Apple Developer account

### Homebrew policy (verified from Homebrew's own repos)
- **Homebrew 5.0.0 (12 Nov 2025):** "Casks without codesigning are deprecated. We will disable all Homebrew/homebrew-cask casks that fail Gatekeeper checks in **September 2026**." `--no-quarantine` was deprecated in the same release ([post](https://brew.sh/2025/11/12/homebrew-5.0.0)).
- **Homebrew 6.0.0 (11 Jun 2026):** "remain on track to be disabled in September 2026" ([post](https://brew.sh/2026/06/11/homebrew-6.0.0/)). Per-cask deprecation warnings reportedly gave a disable date of **2026-09-01** ([discussion](https://github.com/orgs/Homebrew/discussions/6482), [example issue](https://github.com/ahrm/sioyek/issues/1666); *extract, not verified first-hand*). Unofficial taps now host the disabled casks ([example](https://github.com/thedavidweng/homebrew-unsigned-tap)).
- **Current docs:** official casks "must pass Homebrew's Gatekeeper checks and must not require … Gatekeeper to be disabled or bypassed" ([Acceptable Casks](https://docs.brew.sh/Acceptable-Casks)). Homebrew quarantines cask downloads and removes failing casks ([Security model](https://docs.brew.sh/Homebrew-Security-and-Supply-Chain)). Self-submissions also need **225 stars, 90 forks or 90 watchers** ([notability](https://docs.brew.sh/Package-Acceptance-Policy#notability)).
- **For Windowsill:** `homebrew/cask` is closed to an unsigned build. A **personal tap** (`cosmedex/homebrew-tap`) still works, but Homebrew will quarantine the app, so users hit macOS's "Open Anyway" flow in System Settings. Control-click no longer bypasses Gatekeeper since Sequoia ([iDownloadBlog](https://www.idownloadblog.com/2024/08/07/apple-macos-sequoia-gatekeeper-change-install-unsigned-apps-mac/), [Apple](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac)). Keep the cask file unpublished until you sign.

### Distribution channels

| Channel | Unsigned OK? | Notes |
|---|---|---|
| GitHub Releases + `install.sh` | Yes | Primary. Download counts per asset in the API and, since June 2026, in the UI ([changelog](https://github.blog/changelog/2026-06-30-releases-sidebar-navigation-and-per-asset-download-counts)) |
| Homebrew personal tap | Works, with friction | Quarantined, so users need "Open Anyway" |
| homebrew/cask | **No** | Gatekeeper rule (above) |
| [MacUpdate](https://www.macupdate.com/help/submit-app) | No stated signing rule | Free, human-reviewed, slow; submit early |
| [AlternativeTo](https://alternativeto.net/) | n/a (directory) | Free, but review can take months; list it as an alternative to lo-rain, Snowsill and Backdrop |
| [Setapp](https://docs.setapp.com/docs/preparing-your-application-for-setapp) | **No** | Requires Developer ID, notarization and a universal binary; bans Sparkle; paid model. Not a fit |
| Mac App Store | **No** | Needs the $99 program |

### Launch channels

| Channel | Rules that matter |
|---|---|
| [Show HN](https://news.ycombinator.com/showhn.html) | Must be something people can try; plain title. HN readers will scrutinise `curl \| sh` for an unsigned binary, so lead with the checksums, attestations and source |
| [Product Hunt](https://www.producthunt.com/launch) | Free; Tue–Thu 12:01 am PT ([launch list](https://github.com/macnative/awesome-mac-launch-platforms)) |
| [r/macapps](https://www.reddit.com/r/macapps/) | One self-promo post per 30 days, disclose you made it, about 10 sub karma, monthly megathread otherwise ([summary](https://www.threadotter.com/subreddit-rules/macapps)) |
| [r/apple](https://www.reddit.com/r/apple/) | Developer self-promo on **Sundays only**, as a self-post |
| [r/MacOS](https://www.reddit.com/r/MacOS/) | No blanket self-promo allowance; post a genuine "how I built the Dock drift" piece |
| Awesome lists | [open-source-mac-os-apps](https://github.com/serhii-londar/open-source-mac-os-apps) (OSS only, so needs a **public repo**), [awesome-mac](https://github.com/jaywcjlove/awesome-mac), [awesome-swift-macos-apps](https://github.com/jaywcjlove/awesome-swift-macos-apps) |
| Newsletters | Pitch [MacStories](https://www.macstories.net/), [MacNative](https://macnative.io/submit) and [Daryl Baxter's App Picks](https://darylbaxter.com/), each with a short email and a GIF |
| Designer channels | Dribbble shot of the icon process; X, Bluesky and Threads with a 10 s screen recording per weather (sunrise, snow drift, fog, moon). Motion is the pitch |

### Tracking adoption without breaking "no data collection"

| Signal | Collects from users? | Verdict |
|---|---|---|
| GitHub release `download_count` ([API](https://docs.github.com/en/rest/releases/assets)) | No | **Use.** Snapshot it daily with a scheduled Action into a CSV in the repo (counts are point-in-time) |
| Stars, traffic views/clones, referrers ([API](https://docs.github.com/en/rest/metrics/traffic)) | No (GitHub's own data) | **Use.** Only 14 days are kept, so archive weekly |
| Homebrew analytics ([formulae.brew.sh](https://formulae.brew.sh/analytics/)) | Homebrew's opt-out telemetry | Public reports cover official taps only, so it's of little use for a personal tap ([docs](https://docs.brew.sh/Analytics)) |
| Sparkle appcast hits | Server logs of IPs | **Don't.** Appcast logs are user telemetry; keep Sparkle's system profiling off |
| Open-Meteo request volume | Third party's logs | **Don't.** You can't see it, and asking would be telemetry by proxy |
| Opt-in anonymous ping | Version + OS, opt-in | Possible in v2: off by default, no ID, once per version |
| [TelemetryDeck](https://telemetrydeck.com/docs/guides/privacy-faq/) | Double-hashed persistent user ID, signals | Breaks the promise |
| [Aptabase](https://aptabase.com/docs/apple-app-privacy) | Events, app version, short-lived session ID; country derived from IP | Lighter, but still collection |
| Landing page + [GoatCounter](https://www.goatcounter.com/) or [Plausible](https://plausible.io/) | Website visits, cookieless | OK: it's the website, not the app. Disclose it on the page |
| GitHub Discussions, feedback link, "show your desktop" thread | Voluntary | **Use.** Your richest signal |

**Recommended plan (v1):** (1) a scheduled Action that records release downloads, stars, traffic and referrers weekly into `stats/` in the repo; (2) a one-page site on GitHub Pages with GoatCounter (cookieless, disclosed) and the curl one-liner; (3) GitHub Discussions plus a "Send Feedback…" menu item that opens Discussions or a mailto; (4) qualitative tracking per channel (UTM-free: use referrers). No pings, no SDKs, no appcast counting. Revisit an opt-in ping only if users ask for one.

### Staying unsigned: honest trade-offs
- **Costs:** users must trust `curl | sh` (cautious users and HN commenters will balk). You lose homebrew/cask, Setapp and the App Store. Any non-curl download (a DMG from the browser) hits a Gatekeeper wall that needs System Settings → Open Anyway. There's no Apple revocation path if a build is ever tampered with. And you look "less legit" next to lo-rain and Snowsill.
- **Benefits:** $0, and no Apple account tied to a personal identity. Checksums plus GitHub attestations already give real integrity, and the release workflow switches to signed builds automatically once secrets exist.
- **When to pay the $99:** **before the big launch moment** (Show HN, Product Hunt, a newsletter feature). That traffic is one-shot, and every Gatekeeper warning loses users you won't get back. Also pay once you near 225 stars (homebrew/cask eligibility) or want the App Store target. The sensible sequence is a soft, unsigned launch now (GitHub, r/macapps, designer channels: the snow season is now) to gather feedback and stars, then sign and notarize for the broad launch.
