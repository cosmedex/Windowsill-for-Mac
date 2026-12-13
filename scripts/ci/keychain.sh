#!/usr/bin/env bash
# Temporary signing keychain for the release workflow.
#   keychain.sh import   (needs P12_BASE64 and P12_PASSWORD in the environment)
#   keychain.sh delete
# The key is usable only by codesign and security (-T), never by any other program, and the
# keychain is deleted as soon as signing is done, before any step that installs tools.
set -euo pipefail
KEYCHAIN="$RUNNER_TEMP/release.keychain-db"
case "${1:-}" in
  import)
    PASSWORD="$(uuidgen)"
    CERT="$RUNNER_TEMP/cert.p12"
    echo "$P12_BASE64" | base64 --decode > "$CERT"
    security create-keychain -p "$PASSWORD" "$KEYCHAIN"
    security set-keychain-settings -lut 900 "$KEYCHAIN"
    security unlock-keychain -p "$PASSWORD" "$KEYCHAIN"
    security import "$CERT" -P "$P12_PASSWORD" -f pkcs12 -k "$KEYCHAIN" -T /usr/bin/codesign -T /usr/bin/security
    security set-key-partition-list -S apple-tool:,apple: -s -k "$PASSWORD" "$KEYCHAIN" > /dev/null
    security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
    rm -f "$CERT"
    ;;
  delete)
    security delete-keychain "$KEYCHAIN" 2>/dev/null || true
    ;;
  *)
    echo "usage: keychain.sh import|delete" >&2
    exit 2
    ;;
esac
