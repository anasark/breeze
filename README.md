# Breeze

A free fan control app for Apple silicon MacBooks. Pick the sensor and the temperatures, and Breeze sets the fan speed. You can keep the battery cool, give the CPU more air during heavy work, or set the RPM yourself.

![Breeze](docs/screenshot.png)

- Presets that watch any sensor: battery, CPU, GPU, SSD, or the hottest of all
- Several presets can be on at once. The one asking for the fastest fan wins
- Manual mode to hold the fan at any RPM
- Gentle speed changes: the fan winds up over a few seconds and slows down gradually before handing back to macOS, instead of jumping
- Shows every temperature sensor the Mac has (142 on an M5 MacBook Pro)
- A safety limit: at 95°C on the CPU or GPU the fan goes to full speed, whatever the settings
- Lives in the menu bar. Next to the fan icon it can show the hottest temperature (battery, CPU, GPU or SSD), the fan speed while it spins, both, or neither

## Install

Pick either way. Both install the same app.

**1. Download**

1. Download [Breeze.dmg](https://github.com/anasark/breeze/releases/latest/download/Breeze.dmg).
2. Open it and drag Breeze into Applications.
3. Open Breeze. macOS blocks it the first time, because the app is not signed with a paid Apple developer account. Go to **System Settings › Privacy & Security** and click **Open Anyway**. You only do this once.

**2. Terminal**

Paste this line and press Return. There is no macOS warning this way.

```bash
curl -fsSL https://breeze.anasabdur.com/get.sh | bash
```

Needs a Mac with Apple silicon (M1 or newer), a fan (the MacBook Air has none) and macOS 14 or later. More at [breeze.anasabdur.com](https://breeze.anasabdur.com).

## Enable fan control

Breeze can read every sensor right away, but macOS only lets a process with administrator rights change the fan speed. So Breeze is two parts:

- **The app** shows the temperatures and keeps your settings. It runs as you.
- **The helper** (`breeze-helper`) is a small background process that sets the fan speed from those settings. It runs as root.

The first time you open Breeze, click **Enable fan control** and enter your Mac password. That installs the helper, and you only do it once. The helper starts with the Mac and keeps working when the Breeze window is closed or the app has quit.

The helper only reads your settings file and talks to the fan. When it stops for any reason, it gives the fan back to macOS.

If another fan app (Macs Fan Control, TG Pro, smcFanControl) is running, set it back to automatic and quit it first. Two apps setting the fan at once keep overwriting each other.

## Using Breeze

The fan card has three modes:

| Mode | What happens |
|---|---|
| **Auto** | macOS runs the fan, as if Breeze were not there |
| **Presets** | The fan follows the presets that are on |
| **Manual** | The fan holds the RPM you set with the slider, or Min, 50%, 75% and Max |

A preset has a sensor and three numbers: the temperature where Breeze takes over, the starting RPM, and the temperature for full speed. Below the first temperature, macOS runs the fan. Between the two, the fan speeds up in a straight line. Every preset card draws its curve and marks the current temperature on it.

Breeze comes with three presets you can change or delete:

| Preset | Sensor | Starts | Full speed |
|---|---|---|---|
| Keep battery cool (on) | Battery | 33°C at 4,500 RPM | 35°C |
| Heavy CPU work | Hottest CPU | 70°C at 3,500 RPM | 90°C |
| Extreme heat | Hottest of all | 80°C at 2,500 RPM | 95°C |

Once the fan has sped up, it slows down only after the temperature drops 0.5°C below its peak, so it does not flip back and forth around a threshold.

## Uninstall

1. In Breeze, open the **⋯** menu next to the status and choose **Remove helper**. The fan goes back to macOS.
2. Drag Breeze from Applications to the Trash.

If the app is already gone, this removes the helper from Terminal:

```bash
sudo launchctl bootout system/local.breeze.helper; sudo rm -f /Library/LaunchDaemons/local.breeze.helper.plist /Library/PrivilegedHelperTools/local.breeze.helper
```

Settings live in `~/Library/Application Support/Breeze` and the helper's log in `/var/log/breeze.log`.

## Build from source

Needs the Xcode command line tools.

```bash
./install.sh
```

This builds the app, puts it in /Applications and opens it. Run it again after any code change, then click **Update helper** in Breeze if the helper changed. It also writes `build/Breeze.dmg` and `build/Breeze.zip`, the files to upload when publishing a release. `./install.sh --no-install` builds without touching /Applications.

The code is in four parts:

| Folder | What it is |
|---|---|
| `Sources/SMC` | C access to the System Management Controller, where the sensors and the fan live |
| `Sources/Helper` | `breeze-helper`, the root process that sets the fan |
| `Sources/App` | The SwiftUI app and menu bar panel |
| `Sources/Shared` | Settings, presets and sensor names, used by both |

`tools/make_icon.sh` redraws the app icon from `tools/make_icon.swift`.

Sensor names were mapped on an M5 MacBook Pro by loading the CPU and watching which sensors rose. Other Macs may name some sensors differently. Breeze still lists them, under their raw SMC key.

### Publishing a release

1. Run `./install.sh`.
2. On GitHub, create a new release and attach both `build/Breeze.dmg` and `build/Breeze.zip`. Keep those file names: the website downloads Breeze.dmg and get.sh downloads Breeze.zip from the latest release.

The website is the `docs/` folder, served by GitHub Pages.

## Support

Breeze is free and always will be. If it keeps your Mac cool, a small tip helps keep it going:

- [Ko-fi](https://ko-fi.com/anasark): card or PayPal
- [Trakteer](https://trakteer.id/anasark): QRIS, GoPay, OVO, DANA (Indonesia)

The ♥ Support button in the app opens the same pages.

## Contributing

Anyone is welcome to help develop Breeze. Changes come in as pull requests and are merged only after the maintainer reviews and approves them. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Breeze is free and open source under the [MIT License](LICENSE). Anyone may use, change and share it, as long as the copyright notice stays in place.

Copyright © 2026 Anas · [anasabdur.com](https://anasabdur.com)
