#!/bin/bash
# Builds the version written in project.yml, ready to publish, in build/release. Puts nothing online.
#
#   scripts/release.sh          signed with Developer ID and notarized by Apple
#   scripts/release.sh --test   signed for this Mac only and not notarized, to try the steps
#
# Needed once for a real release:
#   - a "Developer ID Application" certificate: Xcode > Settings > Accounts > Manage Certificates
#   - xcrun notarytool store-credentials togglery
#   - Sparkle's generate_keys --account togglery, then its public key in project.yml (TOGGLERY_UPDATE_KEY)
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n== %s\n' "$1"; }
fail() { echo "error: $1" >&2; exit 1; }

TEST=false
case "${1:-}" in "") ;; --test) TEST=true ;; *) fail "unknown option: $1" ;; esac

VERSION=$(sed -nE 's/^ *MARKETING_VERSION: "(.*)"$/\1/p' project.yml)
BUILD=$(git rev-list --count HEAD) # Sparkle needs a number that grows.
TEAM=$(sed -nE 's/^DEVELOPMENT_TEAM *= *([A-Z0-9]+).*/\1/p' Config/Local.xcconfig)
FEED=$(sed -nE 's/^ *SUFeedURL: (.*)$/\1/p' project.yml)
DOWNLOADS="${FEED%/latest/*}/download/v$VERSION"
OUT=build/release
APP=$OUT/export/Togglery.app
DMG=$OUT/publish/Togglery-$VERSION.dmg
# Without this, Xcode asks for the GitHub password of the Keychain to download public files.
PACKAGES=(-packageAuthorizationProvider netrc -clonedSourcePackagesDirPath build/packages)

step "Checks"
[ -n "$VERSION" ] && [ -n "$TEAM" ] || fail "no version in project.yml, or no team in Config/Local.xcconfig"
NOTES=$(awk -v v="## $VERSION" 'index($0, v) == 1 { found = 1; next } /^## / { found = 0 } found' CHANGELOG.md)
SETTINGS=(CURRENT_PROJECT_VERSION="$BUILD")
if $TEST; then
    METHOD=debugging
    # A throwaway key, given by the caller to try an update.
    if [ -n "${TOGGLERY_TEST_PUBLIC_KEY:-}" ]; then SETTINGS+=(TOGGLERY_UPDATE_KEY="$TOGGLERY_TEST_PUBLIC_KEY"); fi
else
    METHOD=developer-id
    [ -z "$(git status --porcelain)" ] || fail "some changes are not committed"
    [ "$(git branch --show-current)" = main ] || fail "releases are made from main"
    [ -z "$(git tag -l "v$VERSION")" ] || fail "v$VERSION already exists: change MARKETING_VERSION"
    [ -n "$NOTES" ] || fail "CHANGELOG.md has no section \"## $VERSION\""
    grep -qE '^ *TOGGLERY_UPDATE_KEY: "[^"]+"' project.yml || fail "TOGGLERY_UPDATE_KEY is empty in project.yml"
    security find-identity -v -p codesigning | grep -q "Developer ID Application: .*($TEAM)" || fail "no Developer ID certificate for this team"
    xcrun notarytool history --keychain-profile togglery >/dev/null 2>&1 || fail "no notarization credentials named togglery"
fi
echo "Togglery $VERSION ($BUILD), $METHOD"

step "Build"
rm -rf "$OUT"
mkdir -p "$OUT/publish" "$OUT/dmg"
xcodegen generate -q
xcodebuild archive -project Togglery.xcodeproj -scheme Togglery -configuration Release -destination "generic/platform=macOS" \
    -archivePath "$OUT/Togglery.xcarchive" -derivedDataPath build/release-dd -allowProvisioningUpdates "${PACKAGES[@]}" \
    "${SETTINGS[@]}" >"$OUT/archive.log" 2>&1 || { grep -E "error:" "$OUT/archive.log"; fail "see $OUT/archive.log"; }

step "Sign"
plutil -create xml1 "$OUT/options.plist"
plutil -insert method -string "$METHOD" "$OUT/options.plist"
plutil -insert teamID -string "$TEAM" "$OUT/options.plist"
xcodebuild -exportArchive -archivePath "$OUT/Togglery.xcarchive" -exportPath "$OUT/export" -exportOptionsPlist "$OUT/options.plist" \
    -allowProvisioningUpdates >"$OUT/export.log" 2>&1 || { grep -E "error:" "$OUT/export.log"; fail "see $OUT/export.log"; }
codesign --verify --deep --strict "$APP"

notarize() {
    xcrun notarytool submit "$1" --keychain-profile togglery --wait --output-format json >"$OUT/notary.json"
    if [ "$(plutil -extract status raw "$OUT/notary.json")" != Accepted ]; then
        xcrun notarytool log "$(plutil -extract id raw "$OUT/notary.json")" --keychain-profile togglery >&2
        fail "Apple refused $1"
    fi
}

if ! $TEST; then
    step "Notarize the app"
    ditto -c -k --keepParent "$APP" "$OUT/Togglery.zip"
    notarize "$OUT/Togglery.zip"
    # The app then opens without a connection, once out of the disk image.
    xcrun stapler staple -q "$APP"
fi

step "Disk image"
ditto "$APP" "$OUT/dmg/Togglery.app"
ln -s /Applications "$OUT/dmg/Applications"
hdiutil create -quiet -volname Togglery -srcfolder "$OUT/dmg" -format ULFO -ov "$DMG"
if ! $TEST; then
    codesign --sign "Developer ID Application" --timestamp "$DMG"
    notarize "$DMG"
    xcrun stapler staple -q "$DMG"
    spctl --assess --type open --context context:primary-signature "$DMG"
    spctl --assess --type execute "$APP"
fi

step "Update feed"
SPARKLE=build/packages/artifacts/sparkle/Sparkle/bin
KEY=(--account togglery)
if $TEST; then KEY=(--ed-key-file "${TOGGLERY_TEST_PRIVATE_KEY:-}"); DOWNLOADS=${TOGGLERY_TEST_DOWNLOADS:-$DOWNLOADS}; fi
if $TEST && [ -z "${TOGGLERY_TEST_PRIVATE_KEY:-}" ]; then
    echo "skipped: no test key"
else
    printf '%s\n' "$NOTES" >"${DMG%.dmg}.md"
    "$SPARKLE/generate_appcast" "${KEY[@]}" --download-url-prefix "$DOWNLOADS/" --embed-release-notes --maximum-deltas 0 "$OUT/publish"
    grep -q "sparkle:edSignature" "$OUT/publish/appcast.xml" || fail "the update is not signed"
fi

step "Homebrew"
SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
if $TEST; then CASK=$OUT/togglery.rb; cp Casks/togglery.rb "$CASK"; else CASK=Casks/togglery.rb; fi
sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 .*/  sha256 \"$SHA\"/" "$CASK"

step "Done"
ls -lh "$OUT/publish" | awk 'NR > 1 { print $5, $9 }'
if ! $TEST; then
    cat <<EOF
Nothing is online yet. To publish:
  git commit -am "Release $VERSION" && git tag "v$VERSION" && git push origin main "v$VERSION"
  gh release create "v$VERSION" "$DMG" "$OUT/publish/appcast.xml" --title "Togglery $VERSION" --notes-file "${DMG%.dmg}.md"
EOF
fi
