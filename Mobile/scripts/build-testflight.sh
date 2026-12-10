#!/usr/bin/env bash
# Prepare a fresh, verified App Store distribution artifact. Upload is separate.
set -euo pipefail
cd "$(dirname "$0")/.."
key_path="${STUDIO_ASC_KEY_PATH:-/Users/TimNice/.codex/secrets/appstoreconnect/AuthKey_72QH5FFJ39.p8}"
key_id="${STUDIO_ASC_KEY_ID:-72QH5FFJ39}"
issuer="${STUDIO_ASC_ISSUER_ID:-09174060-3a79-476e-8ffa-a7620901b1e9}"
build_number="${STUDIO_BUILD_NUMBER:-$(TZ=America/Denver date +%Y%m%d%H%M%S)}"
[[ "$build_number" =~ ^[0-9]{1,18}$ && -r "$key_path" ]] || { echo 'Invalid build number or missing ASC key.' >&2; exit 2; }
release_dir="$PWD/build/release/$build_number"
[[ ! -e "$release_dir" ]] || { echo 'This build already has a release directory. Choose a new build number.' >&2; exit 2; }
mkdir -p "$release_dir"
git rev-parse HEAD > "$release_dir/source-revision.txt"
printf '%s\n' "$build_number" > build/release/latest-build.txt
xcodegen generate --quiet --spec project.yml
xcodebuild -project Studi0Gen.xcodeproj -scheme Studi0Gen -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$release_dir/Studi0Gen.xcarchive" \
  -derivedDataPath "$PWD/build/Release" -allowProvisioningUpdates \
  -authenticationKeyPath "$key_path" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer" \
  STUDIO_SOURCE_REVISION="$(cat "$release_dir/source-revision.txt")" CURRENT_PROJECT_VERSION="$build_number" archive > "$release_dir/archive.log" 2>&1
cat > "$release_dir/ExportOptions.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>teamID</key><string>B7VLZJMQAL</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$release_dir/Studi0Gen.xcarchive" \
  -exportPath "$release_dir/export" -exportOptionsPlist "$release_dir/ExportOptions.plist" \
  -allowProvisioningUpdates -authenticationKeyPath "$key_path" -authenticationKeyID "$key_id" \
  -authenticationKeyIssuerID "$issuer" > "$release_dir/export.log" 2>&1
python3 scripts/verify-distribution.py "$release_dir" "$build_number" | tee "$release_dir/verification.log"
