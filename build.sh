#!/bin/sh
# Builds build/PhoneBattery.app. Pass --install to also copy it to /Applications and add the phonebattery command.
set -e
cd "$(dirname "$0")"
APP=build/PhoneBattery.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
swiftc -O -swift-version 5 Sources/*.swift Shared/*.swift -o "$APP/Contents/MacOS/PhoneBattery"
WIDGET="$APP/Contents/PlugIns/PhoneBatteryWidget.appex"
mkdir -p "$WIDGET/Contents/MacOS"
cp Widget/Info.plist "$WIDGET/Contents/"
swiftc -O -swift-version 5 -parse-as-library -application-extension -module-name PhoneBatteryWidget \
  Widget/*.swift Shared/*.swift -Xlinker -e -Xlinker _NSExtensionMain -o "$WIDGET/Contents/MacOS/PhoneBatteryWidget"
codesign --force --sign - --entitlements Widget/Widget.entitlements "$WIDGET"
codesign --force --sign - "$APP"
echo "Built $APP"
if [ "$1" = "--install" ]; then
  if pkill -x PhoneBattery; then
    # Opening the new copy fails while the old one is still closing.
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x PhoneBattery >/dev/null || break; sleep 0.5; done
    sleep 2
  fi
  rm -rf /Applications/PhoneBattery.app
  cp -R "$APP" /Applications/
  echo "Installed /Applications/PhoneBattery.app"
  TOOL=/Applications/PhoneBattery.app/Contents/MacOS/PhoneBattery
  LINKED=
  for DIR in /usr/local/bin /opt/homebrew/bin "$HOME/.local/bin"; do
    case ":$PATH:" in *":$DIR:"*) ;; *) continue ;; esac
    LINK="$DIR/phonebattery"
    [ "$(readlink "$LINK")" = "$TOOL" ] && LINKED=$LINK && break
    [ -w "$DIR" ] && [ ! -e "$LINK" ] && ln -s "$TOOL" "$LINK" && LINKED=$LINK && break
  done
  if [ -n "$LINKED" ]; then
    echo "Command: $LINKED"
  else
    echo "To add the phonebattery command, run: sudo mkdir -p /usr/local/bin && sudo ln -s $TOOL /usr/local/bin/phonebattery"
  fi
fi
