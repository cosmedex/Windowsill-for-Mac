# Releasing

Releases are built by the **Release** workflow (Actions › Release › Run workflow). It publishes a
GitHub release with a universal DMG and `SHA256SUMS`.

## Every release

1. Set `MARKETING_VERSION` (and bump `CURRENT_PROJECT_VERSION`) in `Config/Base.xcconfig`. Commit.
2. Run the Release workflow with that version, e.g. `1.0.0`.
3. Update the Homebrew cask if you publish one (see below).

The repository must be **public** for people to download releases and use the one-line installer.

## Unsigned (free)

With no signing secrets set, the workflow publishes an ad-hoc signed build. People install it with
[`scripts/install.sh`](scripts/install.sh), which downloads with `curl` (no quarantine, so no
Gatekeeper prompt) and verifies `SHA256SUMS`. Downloading the DMG in a browser works too, after
**Open Anyway** in System Settings › Privacy & Security. Sparkle updates stay off; users update by
running the installer again.

## Signed and notarized

Needs the [Apple Developer Program](https://developer.apple.com/programs/) ($99 a year). Once the
secrets below exist, the workflow signs with Developer ID, notarizes, staples and writes a Sparkle
appcast, and the DMG opens with a double-click.

1. **Certificate.** Xcode › Settings › Accounts › Manage Certificates › **Developer ID Application**.
   Export it with its private key as a `.p12` (Keychain Access › right-click › Export).
2. **Notary key.** App Store Connect › Users and Access › Integrations › App Store Connect API ›
   new key with the **Developer** role. Download the `.p8` and note its Key ID and Issuer ID.
3. **Sparkle key.** From the Sparkle release, run `bin/generate_keys` (stores the private key in your
   keychain and prints the public key), then `bin/generate_keys -x sparkle_private_key` to export
   it. Put the public key in `Config/Direct.xcconfig` as `WS_SPARKLE_PUBLIC_KEY`. Until it's set,
   the app never starts Sparkle.
4. **Secrets.** Repository Settings › Environments › new environment `release`, with yourself as a
   required reviewer. Add:

   | Secret | Value |
   |---|---|
   | `DEVELOPER_ID_P12_BASE64` | `base64 -i DeveloperID.p12` |
   | `DEVELOPER_ID_P12_PASSWORD` | the `.p12` password |
   | `DEVELOPER_ID_NAME` | e.g. `Developer ID Application: Your Name (TEAMID)` |
   | `TEAM_ID` | your 10-character team ID |
   | `NOTARY_KEY_P8_BASE64` | `base64 -i AuthKey_XXXX.p8` |
   | `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` | from App Store Connect |
   | `SPARKLE_PRIVATE_KEY` | contents of `sparkle_private_key` |

The Sparkle private key can push code to every user: keep it in your keychain and a password
manager, never in the repo.

### By hand, on your Mac

```sh
xcodegen generate
xcodebuild archive -project Windowsill.xcodeproj -scheme Windowsill -configuration Release \
  -destination 'generic/platform=macOS' -archivePath build/Windowsill.xcarchive ENABLE_HARDENED_RUNTIME=YES
xcodebuild -exportArchive -archivePath build/Windowsill.xcarchive \
  -exportOptionsPlist packaging/ExportOptions-DeveloperID.plist -exportPath build/export
scripts/make-dmg.sh build/export/Windowsill.app build/Windowsill-1.0.0.dmg
codesign --sign "Developer ID Application: Your Name (TEAMID)" --timestamp build/Windowsill-1.0.0.dmg
xcrun notarytool submit build/Windowsill-1.0.0.dmg --keychain-profile windowsill-notary --wait
xcrun stapler staple build/Windowsill-1.0.0.dmg
```

(`xcrun notarytool store-credentials windowsill-notary --key AuthKey_XXXX.p8 --key-id … --issuer …`
saves the notary key once.)

Hardened runtime is off in day-to-day builds and on for signed releases: with ad-hoc signing, its
library validation refuses to load Sparkle and the app quits at launch.

## Homebrew

Publish [`packaging/homebrew/windowsill.rb`](packaging/homebrew/windowsill.rb) as
`Casks/windowsill.rb` in a public `cosmedex/homebrew-tap` repo, updating `version` and `sha256` each
release. Users then run `brew install --cask cosmedex/tap/windowsill`. Homebrew expects casks to be
signed and notarized, so do this once releases are signed.

## Mac App Store

See [docs/APP_STORE.md](docs/APP_STORE.md).
