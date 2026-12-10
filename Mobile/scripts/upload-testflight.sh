#!/usr/bin/env bash
# Upload only an artifact that passed verification. Never creates a new archive.
set -euo pipefail
cd "$(dirname "$0")/.."
build_number="${1:-$(cat build/release/latest-build.txt)}"
[[ "$build_number" =~ ^[0-9]{1,18}$ ]] || exit 2
release_dir="$PWD/build/release/$build_number"
python3 scripts/verify-distribution.py "$release_dir" "$build_number"
ipa="$(cat "$release_dir/verified-ipa.txt")"
key_path="${STUDIO_ASC_KEY_PATH:-/Users/TimNice/.codex/secrets/appstoreconnect/AuthKey_72QH5FFJ39.p8}"
export API_PRIVATE_KEYS_DIR="$(dirname "$key_path")"
xcrun altool --upload-app -f "$ipa" --type ios --api-key "${STUDIO_ASC_KEY_ID:-72QH5FFJ39}" \
  --api-issuer "${STUDIO_ASC_ISSUER_ID:-09174060-3a79-476e-8ffa-a7620901b1e9}" \
  --p8-file-path "$key_path" > "$release_dir/upload.log" 2>&1
printf 'Upload accepted. Verify processing and internal TestFlight assignment in App Store Connect.\n'
