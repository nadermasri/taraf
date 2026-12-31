#!/bin/bash
# Builds Taraf.app into ./build. Pass --run to launch it afterwards.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Taraf.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp .build/release/Taraf "$APP/Contents/MacOS/Taraf"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/ThirdPartyNotices.txt"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework \
      "$APP/Contents/Frameworks/Sparkle.framework"

# Sign with a stable identity so macOS permissions survive rebuilds: a Developer ID
# if this Mac has one, else a local certificate, else ad-hoc. Override with SIGN_IDENTITY.
IDENTITIES=$(security find-identity -p codesigning)
IDENTITY="${SIGN_IDENTITY:-$(sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' <<<"$IDENTITIES" | head -1)}"
IDENTITY="${IDENTITY:-Taraf Local Signing}"
if ! grep -qF "\"$IDENTITY\"" <<<"$IDENTITIES"; then
    echo "warning: signing identity '$IDENTITY' not found, using ad-hoc signing"
    IDENTITY="-"
fi

ENTITLEMENTS="build/Taraf.entitlements"
cp Resources/Taraf.entitlements "$ENTITLEMENTS"
if [[ "$IDENTITY" == "Developer ID Application:"* ]]; then
    # Notarization needs a secure timestamp. Taraf and Sparkle now share a Team ID,
    # so library validation can stay on.
    TIMESTAMP=--timestamp
    /usr/libexec/PlistBuddy -c "Delete :com.apple.security.cs.disable-library-validation" "$ENTITLEMENTS"
else
    TIMESTAMP=--timestamp=none
fi
OPTS=(--force --sign "$IDENTITY" --options runtime "$TIMESTAMP")
FW="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for item in "$FW/XPCServices/Installer.xpc" "$FW/XPCServices/Downloader.xpc" "$FW/Autoupdate" "$FW/Updater.app"; do
    [ -e "$item" ] && codesign "${OPTS[@]}" "$item" >/dev/null
done
codesign "${OPTS[@]}" "$APP/Contents/Frameworks/Sparkle.framework" >/dev/null
codesign "${OPTS[@]}" --entitlements "$ENTITLEMENTS" "$APP" >/dev/null

echo "Built $APP (signed with: $IDENTITY)"

if [[ "${1:-}" == "--run" ]]; then
    pkill -x Taraf 2>/dev/null || true
    sleep 0.3
    open "$APP"
fi
