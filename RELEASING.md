# Releasing Windowsill

Windowsill ships two ways from the same code:

| | Direct | Mac App Store |
|---|---|---|
| Scheme | `Windowsill` | `Windowsill-AppStore` |
| Delivered as | Notarized DMG on GitHub Releases + Homebrew cask | App Store |
| Updates | Sparkle (EdDSA-signed appcast) | App Store |
| Signing | Developer ID Application | Apple Distribution |

Both need a paid Apple Developer Program membership.

## One-time setup

### 1. Certificates

In Xcode › Settings › Accounts, add your Apple ID, then **Manage Certificates** and create:

- **Developer ID Application** (Direct build)
- **Apple Distribution** and **Mac Installer Distribution** (App Store, later)

Set your team in `Config/Base.xcconfig`:

```
DEVELOPMENT_TEAM = ABCDE12345
CODE_SIGN_STYLE = Automatic
CODE_SIGN_IDENTITY = Apple Development
```

Local and CI test builds keep working with ad-hoc signing (`CODE_SIGN_IDENTITY=-` on the command line).
They build without hardened runtime: with ad-hoc signing its library validation refuses to load
Sparkle (signed by another team) and the app quits at launch. Releases pass
`ENABLE_HARDENED_RUNTIME=YES`, which notarization requires; with a Developer ID, Xcode re-signs
Sparkle with your team, so it loads.

### 2. Notarization credentials

Create an App Store Connect API key (Users and Access › Integrations › App Store Connect API, role
**Developer**). Note the Key ID and Issuer ID and download the `.p8` once. Store it in your keychain:

```sh
xcrun notarytool store-credentials windowsill-notary \
  --key ~/Downloads/AuthKey_XXXXXXXXXX.p8 --key-id XXXXXXXXXX --issuer xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
```

### 3. Sparkle keys

Sparkle verifies every update with an EdDSA signature. Generate the key pair once, with the
`generate_keys` tool from the Sparkle release (or `Sparkle/bin` in DerivedData's SourcePackages):

```sh
./bin/generate_keys            # stores the private key in your login keychain, prints the public key
./bin/generate_keys -x sparkle_private_key   # export a copy for CI; keep it secret, never commit it
```

Put the **public** key in `Config/Direct.xcconfig`:

```
WS_SPARKLE_PUBLIC_KEY = pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ=
```

Until this is set, the app never starts Sparkle and shows no "Check for Updates…" item.

**The private key can push code to every user. Treat it like a signing certificate:** keep it in
the keychain and a password manager. If it leaks, rotate it in a release signed with the old key.

## Releasing the Direct build by hand

1. Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/Base.xcconfig`. Commit.
2. Archive and export with Developer ID:

   ```sh
   xcodegen generate
   xcodebuild archive -project Windowsill.xcodeproj -scheme Windowsill -configuration Release \
     -destination 'generic/platform=macOS' -archivePath build/Windowsill.xcarchive ENABLE_HARDENED_RUNTIME=YES
   xcodebuild -exportArchive -archivePath build/Windowsill.xcarchive \
     -exportOptionsPlist packaging/ExportOptions-DeveloperID.plist -exportPath build/export
   ```

3. Make the DMG (with its styled "drag to Applications" window) and sign it:

   ```sh
   scripts/make-dmg.sh build/export/Windowsill.app build/Windowsill-1.0.0.dmg
   codesign --sign "Developer ID Application: Your Name (TEAMID)" --timestamp build/Windowsill-1.0.0.dmg
   ```

4. Notarize and staple:

   ```sh
   xcrun notarytool submit build/Windowsill-1.0.0.dmg --keychain-profile windowsill-notary --wait
   xcrun stapler staple build/Windowsill-1.0.0.dmg
   spctl -a -vv -t open --context context:primary-signature build/Windowsill-1.0.0.dmg   # should say "accepted"
   ```

5. Update the appcast (signs the DMG's EdDSA signature into it):

   ```sh
   mkdir -p build/updates && cp build/Windowsill-1.0.0.dmg build/updates/
   ./bin/generate_appcast build/updates \
     --download-url-prefix https://github.com/cosmedex/Windowsill-for-Mac/releases/download/v1.0.0/
   ```

6. Create a GitHub release `v1.0.0` and upload the DMG and `appcast.xml`. The app reads
   `releases/latest/download/appcast.xml`, so the newest release must always carry the appcast.
7. Update the Homebrew cask (below).

## The release workflow

`.github/workflows/release.yml` does steps 2–6 on GitHub Actions. It only runs when started by hand
(Actions › Release › Run workflow) and refuses to run until these repository secrets exist:

| Secret | What it is |
|---|---|
| `DEVELOPER_ID_P12_BASE64` | Developer ID Application certificate + private key, exported as .p12, base64-encoded |
| `DEVELOPER_ID_P12_PASSWORD` | The .p12's password |
| `DEVELOPER_ID_NAME` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `TEAM_ID` | Your 10-character team ID |
| `NOTARY_KEY_P8_BASE64` | The App Store Connect API key (.p8), base64-encoded |
| `NOTARY_KEY_ID` / `NOTARY_ISSUER_ID` | From App Store Connect |
| `SPARKLE_PRIVATE_KEY` | The exported Sparkle private key (contents of `sparkle_private_key`) |

Put them in a GitHub **environment** named `release` with yourself as a required reviewer, so no run
can use them without your approval, and never in a workflow that runs on pull requests.

```sh
base64 -i DeveloperID.p12 | pbcopy     # paste into DEVELOPER_ID_P12_BASE64
base64 -i AuthKey_XXXX.p8 | pbcopy     # paste into NOTARY_KEY_P8_BASE64
```

## Homebrew

At launch, publish the cask in your own tap (Homebrew's main cask repo requires the app to be
notable first):

1. Create a public repo `cosmedex/homebrew-tap` with `Casks/windowsill.rb` from
   `packaging/homebrew/windowsill.rb`.
2. For each release, update `version` and `sha256` (`shasum -a 256 Windowsill-1.0.0.dmg`).
3. People install with `brew install --cask cosmedex/tap/windowsill`.

Once the project meets Homebrew's notability bar, submit the same cask to `homebrew/homebrew-cask`
so `brew install --cask windowsill` works.

## The App Store build

See [docs/APP_STORE.md](docs/APP_STORE.md).
