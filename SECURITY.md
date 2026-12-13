# Security

## Reporting

Please report security or privacy problems privately through
[GitHub's private vulnerability reporting](https://github.com/cosmedex/Windowsill-for-Mac/security/advisories/new),
not in a public issue. Only the latest release gets fixes.

## How Windowsill protects you

**The app**
- Runs in the **App Sandbox** with three entitlements: outgoing network, location, and (Direct
  build only) read-only access to the Dock's settings plus Sparkle's installer service.
- Talks only to Open-Meteo over HTTPS (TLS 1.2+, no cookies or cache, responses capped at 512 KB
  and every value range-checked).
- Location is rounded to ~1 km the moment it arrives; nothing logs or stores precise coordinates.
  Reads only window *bounds*, never window contents or titles.
- Hidden from screenshots and screen sharing by default.
- Release builds carry no `get-task-allow` (no debugger attachment); signed releases use the
  hardened runtime. Sparkle updates must be EdDSA-signed and are verified before extraction.

**Installing**
- `scripts/install.sh` downloads only from this repository's releases over HTTPS (redirects
  included), refuses to install without a matching `SHA256SUMS`, checks the app's code signature and
  bundle identity, swaps the app in atomically, and never asks for your password.
- Every release DMG has a **build-provenance attestation**. Check it yourself with
  `gh attestation verify Windowsill-<version>.dmg -R cosmedex/Windowsill-for-Mac`; the installer does
  this automatically when the GitHub CLI is installed and signed in. The checksum alone only proves the
  file matches what was uploaded; the attestation proves this repository's workflow built it.

**Building and releasing**
- CI runs with a read-only token that is never left on disk. Actions are pinned to commit SHAs;
  Sparkle to a commit; XcodeGen, the Sparkle tools and the DMG packaging tools by checksum or hash
  (prebuilt wheels only, so no package runs a build script).
- Releases run only from `main`, one at a time, and tag the exact commit that was built. Release
  secrets live in a protected GitHub environment. The signing keychain exists only while `codesign`
  runs, its key is usable only by `codesign`, and it's deleted before any step installs tools. Steps
  that install tools never have secrets; the Sparkle key only reaches checksum-verified Sparkle tools.
  Publishing happens in a separate job with no secrets.
- The screenshots workflow builds with a read-only token; a separate minimal job commits only JPEGs.
- Dependabot keeps the pinned actions and packaging tools current.

## Repository settings to turn on

These are GitHub settings, not code, so the maintainer enables them once:

- **Settings › Code security:** private vulnerability reporting, Dependabot alerts, secret scanning
  and push protection.
- **Settings › Branches:** protect `main` (require pull requests and passing CI, no force pushes).
- **Settings › Environments › `release`:** required reviewer = you; deployment branch = `main`.
- **Settings › Actions › General:** "Read repository contents" as the default workflow permission.
