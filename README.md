<img src="Resources/icon.png" width="96" alt="PhoneBattery icon">

# PhoneBattery

Shows your iPhone's battery in the Mac's own Batteries widget, next to your Mac and AirPods. Nothing to install on the iPhone.

- Percentage and charging state, refreshed every 2 minutes over Wi-Fi
- Falls back to Bluetooth (percentage only) when Wi-Fi gets no answer
- Small window to pick your iPhone and turn on Start at login
- Makes no internet connections; it only talks to your iPhone

## Install

You need macOS 14 or later and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/Ayaanisthebest/PhoneBattery.git
cd PhoneBattery
./build.sh --install
open /Applications/PhoneBattery.app
```

## Set up

1. Plug your iPhone into the Mac, unlock it and tap **Trust**.
2. In Finder, select the iPhone, turn on **Show this iPhone when on Wi-Fi** and click **Apply**.
3. Wait for it to appear in PhoneBattery, then unplug the cable.
4. Control-click the desktop, choose **Edit Widgets** and add **Batteries**.

Allow Bluetooth if macOS asks. If you use a firewall such as Little Snitch, allow PhoneBattery to connect to your iPhone.

## Good to know

- It uses private macOS functions, so a macOS update could break it, and it can't go on the App Store. It has only been tested on macOS 27.3 on Apple silicon.
- The widget has no iPhone icon for accessories, so PhoneBattery uses the one for an iPhone battery case, which looks almost the same.
- Over Bluetooth, charging is a guess based on whether the level is rising.
- The iPhone leaves the widget after about 20 minutes without an answer, or when you quit the app.

## Uninstall

Turn off **Start at login**, quit PhoneBattery, then delete it from Applications.

## How it works

| File | Job |
| --- | --- |
| `Sources/WiFiReader.swift` | Reads the battery from a trusted iPhone through Apple's MobileDevice framework |
| `Sources/BluetoothReader.swift` | Reads the standard Bluetooth battery level |
| `Sources/BatteryEntry.swift` | Adds the iPhone to the system's power-source list, which the widget reads |
| `Sources/Monitor.swift` | Decides when to read and which source to use |

`swift Scripts/make-icon.swift` redraws the icon.

## License

[MIT](LICENSE)
