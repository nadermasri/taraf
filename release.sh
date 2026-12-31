#!/bin/bash
# Makes a release: build/release/Taraf-<version>.zip and build/release/appcast.xml.
# Upload both files to a GitHub release on nadermasri/taraf; installed copies
# find updates at releases/latest/download/appcast.xml.
#
# The app is signed with a Developer ID and notarized by Apple. Save the notary login once with:
#   xcrun notarytool store-credentials taraf-notary
#
# Before running, bump CFBundleShortVersionString and CFBundleVersion in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")"

KEY="${SPARKLE_KEY:-$HOME/.taraf/sparkle_private_key}"
[ -f "$KEY" ] || { echo "Missing update key at $KEY"; exit 1; }

PROFILE="${NOTARY_PROFILE:-taraf-notary}"
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 || {
    echo "error: can't sign in to Apple's notary service with the saved login '$PROFILE'."
    echo "Save it with: xcrun notarytool store-credentials $PROFILE"
    exit 1
}

./build.sh
SIGNATURE=$(codesign -dvv build/Taraf.app 2>&1)
grep -q "^Authority=Developer ID Application" <<<"$SIGNATURE" || {
    echo "error: Taraf.app isn't signed with a Developer ID certificate, so it can't be notarized."
    exit 1
}
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" Resources/Info.plist)
OUT="build/release"
ZIP="Taraf-$VERSION.zip"
mkdir -p "$OUT"
rm -f "$OUT/$ZIP"

# Notarize, then attach Apple's ticket so the app opens cleanly even offline.
echo "Sending Taraf $VERSION to Apple for notarization (usually a few minutes)…"
ditto -c -k --keepParent build/Taraf.app build/notarize.zip
RESULT=$(xcrun notarytool submit build/notarize.zip --keychain-profile "$PROFILE" --wait --output-format json) || true
rm -f build/notarize.zip
if [[ "$(plutil -extract status raw -o - - <<<"$RESULT" 2>/dev/null)" != "Accepted" ]]; then
    echo "error: Apple didn't accept the app: $RESULT"
    ID=$(plutil -extract id raw -o - - <<<"$RESULT" 2>/dev/null) && xcrun notarytool log "$ID" --keychain-profile "$PROFILE"
    exit 1
fi
xcrun stapler staple build/Taraf.app
spctl --assess --type execute --verbose=2 build/Taraf.app

ditto -c -k --sequesterRsrc --keepParent build/Taraf.app "$OUT/$ZIP"

SIG_ATTRS=$(.build/artifacts/sparkle/Sparkle/bin/sign_update --ed-key-file "$KEY" "$OUT/$ZIP")
URL="https://github.com/nadermasri/taraf/releases/download/v$VERSION/$ZIP"

cat > "$OUT/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Taraf</title>
    <item>
      <title>Taraf $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="$URL" type="application/octet-stream" $SIG_ATTRS />
    </item>
  </channel>
</rss>
XML

# Homebrew cask with this version's checksum (copy into nadermasri/homebrew-taraf/Casks/).
SHA=$(shasum -a 256 "$OUT/$ZIP" | cut -d' ' -f1)
sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" packaging/homebrew/taraf.rb.template > "$OUT/taraf.rb"

echo
echo "Release files are in $OUT:"
ls -1 "$OUT"
echo
echo "To publish:"
echo "  1. gh release create v$VERSION $OUT/$ZIP $OUT/appcast.xml --repo nadermasri/taraf --title \"Taraf $VERSION\""
echo "  2. Copy $OUT/taraf.rb to Casks/taraf.rb in your homebrew-taraf repo, then commit and push it."
