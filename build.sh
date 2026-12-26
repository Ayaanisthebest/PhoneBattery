#!/bin/sh
# Builds build/PhoneBattery.app. Pass --install to also copy it to /Applications.
set -e
cd "$(dirname "$0")"
APP=build/PhoneBattery.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
swiftc -O -swift-version 5 Sources/*.swift -o "$APP/Contents/MacOS/PhoneBattery"
codesign --force --sign - "$APP"
echo "Built $APP"
if [ "$1" = "--install" ]; then
  pkill -x PhoneBattery && sleep 1 || true
  rm -rf /Applications/PhoneBattery.app
  cp -R "$APP" /Applications/
  echo "Installed /Applications/PhoneBattery.app"
fi
