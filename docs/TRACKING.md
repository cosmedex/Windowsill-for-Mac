# Tracking adoption

Windowsill never phones home. To see whether people use it, we count only numbers that already
exist outside the app.

## What's counted

- **Release downloads:** GitHub's public download count for each release asset. Each install,
  whether by the one-line installer or a browser, downloads the DMG once, so DMG downloads are the
  closest thing to installs. The installer also fetches `SHA256SUMS`, so "all assets" roughly
  doubles the DMG figure.
- **Stars, forks and watchers:** the repository's public counts.
- **GitHub traffic** (only with a token, see below): daily repository views and clones, top
  referrers and popular pages. These are GitHub's aggregate numbers; GitHub keeps them for 14 days,
  so the workflow archives them weekly.
- **Landing page visits** (only if you turn it on): [GoatCounter](https://www.goatcounter.com)
  counts page views without cookies and without storing personal data. The page says so when it's on.

## What's never counted

Anything from the app. No analytics, no pings, no crash reports, no IDs, and no counting of update
checks. Sparkle's optional system profiling stays off. If that ever changes, it will be opt-in and
announced here first.

## Reading the numbers

The [Stats workflow](../.github/workflows/stats.yml) runs every Monday (or by hand from the Actions
tab) and commits to the **`stats` branch**, which has no shared history with `main`:

| File | What it holds |
|---|---|
| `STATS.md` | Totals and week-over-week change, downloads by release, top referrers |
| `repo.csv` | One row per run: stars, forks, watchers, open issues, DMG and all downloads |
| `downloads.csv` | One row per release asset per run |
| `traffic.csv` | Daily views and clones, each day recorded once |
| `referrers.csv`, `paths.csv` | The 14-day top lists as of each run |
| `snapshots.jsonl` | The full snapshot of every run, one JSON object per line |

The files are append-only, so they open straight in Numbers or a spreadsheet. To read them locally:

```sh
git fetch origin stats && git show origin/stats:STATS.md
```

## Turning on the optional parts

**Traffic.** GitHub's traffic API needs push access, which the workflow's own token usually
lacks; without it the workflow skips traffic and says so. To enable it, create a
[fine-grained personal access token](https://github.com/settings/personal-access-tokens/new)
limited to this repository with **Administration: read** (nothing else), and save it as the
repository secret `STATS_TOKEN` (Settings › Secrets and variables › Actions). It's used only to
read traffic; pushing to `stats` still uses the workflow's own token.

**Page visits.** Sign up at [goatcounter.com](https://www.goatcounter.com) (free for
non-commercial sites) and pick a code, for example `windowsill` for `windowsill.goatcounter.com`.
Save that code as the repository variable `GOATCOUNTER_CODE` (Settings › Secrets and variables ›
Actions › Variables), then re-run the Pages workflow. It adds the counter script, allows exactly
GoatCounter in the page's Content Security Policy, and swaps the privacy note to say visits are
counted. Delete the variable and re-run to remove it; with no variable, the page makes no
third-party requests at all.
