#!/bin/bash
# Makes a release: build/release/Taraf-<version>.zip and build/release/appcast.xml.
# Upload both files to a GitHub release on nadermasri/taraf; installed copies
# find updates at releases/latest/download/appcast.xml.
#
# Before running, bump CFBundleShortVersionString and CFBundleVersion in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")"

KEY="${SPARKLE_KEY:-$HOME/.taraf/sparkle_private_key}"
[ -f "$KEY" ] || { echo "Missing update key at $KEY"; exit 1; }

./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" Resources/Info.plist)
OUT="build/release"
ZIP="Taraf-$VERSION.zip"
mkdir -p "$OUT"
rm -f "$OUT/$ZIP"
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
