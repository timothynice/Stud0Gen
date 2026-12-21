#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Previous environment names remain compatibility aliases; prefer STUD0GEN_*.
RUNTIME_ROOT="${STUD0GEN_RUNTIME_ROOT:-${H3LOCAL_RUNTIME_ROOT:-$PWD/vendor/h3-ncnn-vulkan}}"
swift build -c release --arch arm64
APP="${STUD0GEN_APP_OUTPUT:-${H3LOCAL_APP_OUTPUT:-release/Stud0Gen.app}}"
mkdir -p "$APP/Contents/"{MacOS,Resources/bin,Resources/Licenses,Frameworks}
chmod -R u+w "$APP"
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"
cp "$BIN_DIR/Stud0Gen" "$APP/Contents/MacOS/Stud0Gen"
cp "$BIN_DIR/Stud0GenControl" "$APP/Contents/MacOS/Stud0GenControl"
cp -R Resources/. "$APP/Contents/Resources/"
rm -rf "$APP/Contents/Resources/Stud0Gen.iconset"
xcrun actool Assets.xcassets --compile "$APP/Contents/Resources" --platform macosx --minimum-deployment-target 26.0 --accent-color AccentColor
# A source runtime is preferred; the signed H3 release is also a reproducible
# local source for the unchanged H3 helper and its matching notices.
LEGACY_APP="${STUD0GEN_LEGACY_APP:-${H3LOCAL_LEGACY_APP:-/Applications/Stud0Gen.app}}"
# Older installations are a fallback only when no explicit source was supplied.
if [[ ! -x "$LEGACY_APP/Contents/Resources/bin/h3-ncnn-vulkan" && -z "${STUD0GEN_LEGACY_APP:-${H3LOCAL_LEGACY_APP:-}}" ]]; then
  LEGACY_APP="/Applications/H3 Local.app"
fi
if [[ -f "$RUNTIME_ROOT/build/h3-ncnn-vulkan" ]]; then
  cp "$RUNTIME_ROOT/build/h3-ncnn-vulkan" "$APP/Contents/Resources/bin/"
  cp /opt/homebrew/opt/libomp/lib/libomp.dylib "$APP/Contents/Frameworks/"
  install_name_tool -change /opt/homebrew/opt/libomp/lib/libomp.dylib '@executable_path/../../Frameworks/libomp.dylib' "$APP/Contents/Resources/bin/h3-ncnn-vulkan"
  install_name_tool -id '@rpath/libomp.dylib' "$APP/Contents/Frameworks/libomp.dylib"
  cp "$RUNTIME_ROOT"/build/deps-install/licenses/* "$APP/Contents/Resources/Licenses/"
  cp "$RUNTIME_ROOT/LICENSE" "$APP/Contents/Resources/Licenses/h3-ncnn-vulkan-Apache-2.0.txt"
  cp "$RUNTIME_ROOT/src/ncnn/LICENSE.txt" "$APP/Contents/Resources/Licenses/ncnn-BSD-3-Clause.txt"
  cp "$RUNTIME_ROOT/src/ncnn/glslang/LICENSE.txt" "$APP/Contents/Resources/Licenses/glslang-LICENSE.txt"
  cp /opt/homebrew/opt/molten-vk/LICENSE "$APP/Contents/Resources/Licenses/MoltenVK-Apache-2.0.txt"
  cp /opt/homebrew/opt/libomp/LICENSE.TXT "$APP/Contents/Resources/Licenses/LLVM-OpenMP-LICENSE.txt"
else
  test -x "$LEGACY_APP/Contents/Resources/bin/h3-ncnn-vulkan" || { echo "Build the H3 runtime or set STUD0GEN_LEGACY_APP to a compatible installed app." >&2; exit 1; }
  cp "$LEGACY_APP/Contents/Resources/bin/h3-ncnn-vulkan" "$APP/Contents/Resources/bin/"
  cp "$LEGACY_APP/Contents/Frameworks/libomp.dylib" "$APP/Contents/Frameworks/"
  cp -R "$LEGACY_APP/Contents/Resources/Licenses/." "$APP/Contents/Resources/Licenses/"
fi
if [[ -x vendor/ffmpeg-8.0.1/ffmpeg ]]; then
  cp vendor/ffmpeg-8.0.1/ffmpeg "$APP/Contents/Resources/bin/"
  cp vendor/ffmpeg-8.0.1/COPYING.LGPLv2.1 "$APP/Contents/Resources/Licenses/FFmpeg-LGPLv2.1.txt"
  cp vendor/ffmpeg-8.0.1.tar.xz "$APP/Contents/Resources/"
else
  cp "$LEGACY_APP/Contents/Resources/bin/ffmpeg" "$APP/Contents/Resources/bin/"
  cp "$LEGACY_APP/Contents/Resources/ffmpeg-8.0.1.tar.xz" "$APP/Contents/Resources/"
fi
cp scripts/build-ffmpeg.sh "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/automation"
cp scripts/stud0gen-mcp.py "$APP/Contents/Resources/automation/"
cp scripts/setup-draw-things.sh scripts/setup-ltx-engine.sh scripts/download-ltx-weights.py docs/ltx-video.md scripts/connect-agents.py scripts/install-agent-tools.sh "$APP/Contents/Resources/automation/"
if [[ -f docs/agent-control.md ]]; then cp docs/agent-control.md "$APP/Contents/Resources/automation/"; fi
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Stud0Gen</string>
<key>CFBundleDisplayName</key><string>Stud0Gen</string>
<key>CFBundleIdentifier</key><string>com.timothynice.stud0gen</string>
<key>CFBundleExecutable</key><string>Stud0Gen</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>2.3.0</string>
<key>CFBundleVersion</key><string>17</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAccentColorName</key><string>AccentColor</string>
<key>NSRemovableVolumesUsageDescription</key><string>Stud0Gen reads model weights and writes generation scratch files on your selected drive.</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 Timothy Nice. Third-party components retain their own licenses.</string>
</dict></plist>
PLIST
REVISION="$(git rev-parse HEAD)"
/usr/libexec/PlistBuddy -c "Add :Stud0GenSourceRevision string $REVISION" "$APP/Contents/Info.plist"
IDENTITY="Developer ID Application: Timothy Nice (B7VLZJMQAL)"
for file in "$APP/Contents/Frameworks/libomp.dylib" "$APP/Contents/Resources/bin/h3-ncnn-vulkan" "$APP/Contents/Resources/bin/ffmpeg" "$APP/Contents/MacOS/Stud0GenControl"; do
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$file"
done
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
