#!/bin/bash
set -e
swift build -c release
APP="OpenComputer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/OpenComputer "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
codesign -s - "$APP"
echo "Built $APP"
