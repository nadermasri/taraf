#!/bin/bash
# Builds Taraf.app into ./build. Pass --run to launch it afterwards.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Taraf.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Taraf "$APP/Contents/MacOS/Taraf"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null

echo "Built $APP"

if [[ "${1:-}" == "--run" ]]; then
    pkill -x Taraf 2>/dev/null || true
    sleep 0.3
    open "$APP"
fi
