<img src="Resources/icon.png" width="96" alt="PhoneBattery icon">

# PhoneBattery

Shows your iPhone's and Apple Watch's batteries in the Mac's own Batteries widget, next to your Mac and AirPods. Nothing to install on either.

- Its own **Battery Rings** widget: a large square with 9 rings, or a medium one that goes from 4 to 8 rings as you add devices, in the style of Apple's. It shows this Mac and every accessory macOS has a battery level for
- Percentage and charging state, refreshed every 2 minutes over Wi-Fi
- Apple Watch included, read through your iPhone; turn it off in the window if you don't want it
- Falls back to Bluetooth for the iPhone (percentage only) when Wi-Fi gets no answer
- Small window to pick your iPhone and turn on Start at login
- Makes no internet connections; it only talks to your iPhone and Apple Watch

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
4. Control-click the desktop, choose **Edit Widgets** and add **Battery Rings** from PhoneBattery. Apple's own **Batteries** widget works too, but shows at most 4 rings.

Allow Bluetooth if macOS asks. If you use a firewall such as Little Snitch, allow PhoneBattery to connect to your iPhone.

## Command line

`./build.sh --install` also adds a `phonebattery` command, so scripts and other apps can use the readings:

```sh
phonebattery                              # both devices
phonebattery --json                       # for programs
phonebattery --device watch --field percent
phonebattery --refresh                    # take a new reading first
phonebattery help
```

The app has to be running. [LLMS.md](LLMS.md) describes the output and errors for AI assistants and scripts.

## Good to know

- It uses private macOS functions, so a macOS update could break it, and it can't go on the App Store. It has only been tested on macOS 27.3 on Apple silicon.
- Apple's widget has no iPhone icon for accessories, so PhoneBattery uses the one for an iPhone battery case, which looks almost the same.
- Over Bluetooth, charging is a guess based on whether the level is rising.
- The watch needs the iPhone to be reachable over Wi-Fi. It has no Bluetooth fallback, and can take a minute to appear.
- With more than one Apple Watch, only one is shown.
- A device leaves the widget after about 20 minutes without an answer, or when you quit the app.

## Uninstall

Turn off **Start at login**, quit PhoneBattery, then delete it from Applications. Also delete the `phonebattery` link (`which phonebattery` shows where it is) and `~/Library/Application Support/PhoneBattery`.

## How it works

| File | Job |
| --- | --- |
| `Sources/WiFiReader.swift` | Reads the batteries of a trusted iPhone and its watch through Apple's MobileDevice framework |
| `Sources/BluetoothReader.swift` | Reads the standard Bluetooth battery level |
| `Sources/BatteryEntry.swift` | Adds each device to the system's power-source list, which the widget reads |
| `Widget/` and `Shared/` | The Battery Rings widget, which reads the same power-source list |
| `Sources/CLI.swift` | The `phonebattery` command, which reads the file written by `Sources/StatusFile.swift` |
| `Sources/Monitor.swift` | Decides when to read and which source to use |

`swift Scripts/make-icon.swift` redraws the icon.

## License

[MIT](LICENSE)
