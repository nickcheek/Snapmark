#!/bin/zsh
set -euo pipefail

project_dir=${0:A:h}
app_dir="$project_dir/build/Snapmark.app"
mkdir -p "$project_dir/build/ModuleCache"
stage_dir=$(mktemp -d "$project_dir/build/.Snapmark.XXXXXX")
trap 'rm -rf "$stage_dir"' EXIT
stage_app="$stage_dir/Snapmark.app"
compiler=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc
sdk=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk
mkdir -p "$stage_app/Contents/MacOS"
mkdir -p "$stage_app/Contents/Resources"
cp "$project_dir/AppBundle/Info.plist" "$stage_app/Contents/Info.plist"
cp "$project_dir/AppBundle/Snapmark.icns" "$stage_app/Contents/Resources/Snapmark.icns"
"$compiler" -O -whole-module-optimization -target arm64-apple-macosx13.0 -sdk "$sdk" \
  -module-cache-path "$project_dir/build/ModuleCache" \
  -framework AppKit -framework UniformTypeIdentifiers \
  "$project_dir"/Sources/*.swift \
  -o "$stage_app/Contents/MacOS/Snapmark"
signing_identity=${SNAPMARK_SIGNING_IDENTITY:-A2019FA4AB4E410A1383D1A9599C080831C2DF2F}
codesign --force --timestamp=none --sign "$signing_identity" "$stage_app"
codesign --verify --strict "$stage_app"
if [[ -d "$app_dir" ]]; then mv "$app_dir" "$stage_dir/previous.app"; fi
mv "$stage_app" "$app_dir"
echo "$app_dir"
