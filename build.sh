#!/bin/sh
# Builds build/PhoneBattery.app. Pass --install to also copy it to /Applications and add the phonebattery command.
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
