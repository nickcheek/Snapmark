#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to your notarytool Keychain profile}"
export SNAPMARK_SIGNING_IDENTITY=${SNAPMARK_SIGNING_IDENTITY:-A2019FA4AB4E410A1383D1A9599C080831C2DF2F}
version=$(plutil -extract CFBundleShortVersionString raw AppBundle/Info.plist)
[[ "$version" =~ '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' ]] || exit 1
./build.sh
app=build/Snapmark.app
codesign --force --options runtime --timestamp --sign "$SNAPMARK_SIGNING_IDENTITY" "$app"
codesign --verify --deep --strict "$app"
mkdir -p dist
stage=$(mktemp -d "$PWD/build/.package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Snapmark.app"
ln -s /Applications "$stage/Applications"
dmg="dist/Snapmark-$version.dmg"
hdiutil create -volname Snapmark -srcfolder "$stage" -ov -format UDZO "$dmg"
codesign --force --timestamp --sign "$SNAPMARK_SIGNING_IDENTITY" "$dmg"
xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
spctl --assess --type open --context context:primary-signature --verbose=4 "$dmg"
(cd dist && shasum -a 256 "${dmg:t}" > "${dmg:t}.sha256")
