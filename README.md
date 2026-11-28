# Legion Control for Omarchy

A bar widget for [Omarchy](https://omarchy.org) that controls the hardware settings of Lenovo Legion and LOQ laptops: performance mode, custom power limits, battery charging, Fn Lock, USB charging and the built-in screen's refresh rate on battery.

![Legion Control panel](screenshots/panel-v2.png)

Not affiliated with or endorsed by Lenovo. "Legion" and "LOQ" are Lenovo trademarks, used here only to say which laptops the plugin works with.

## What it does

- **Performance mode** (what Fn+Q cycles through): Quiet, Balanced, Performance, Extreme and Custom, as offered by the firmware. Omarchy's own power menu only reaches the first three. Quiet, Balanced and Performance also go through Omarchy's power profiles, so Omarchy keeps remembering your choice separately for AC and battery.
- **Custom limits**: in Custom mode, sliders for CPU sustained and boost power (PL1/PL2), the CPU temperature limit, GPU power (cTGP), GPU Dynamic Boost and the GPU temperature limit. The ranges come from the firmware, and a change applies when you release the slider.
- **Battery charging**: Rapid, Standard or Long life. Long life stops charging around 80% to extend battery life, which suits a laptop that stays plugged in.
- **Fn Lock**: use F1–F12 without holding Fn.
- **USB charging** while the laptop is off or asleep.
- **60 Hz on battery**: drops the built-in screen to 60 Hz on battery and restores its highest rate on AC, keeping the resolution, position and scale. Off by default.

The bar icon is an original "cut O" mark whose color follows the performance mode: blue for Quiet, the bar color for Balanced, red for Performance, deep red for Extreme and purple for Custom. It follows Fn+Q changes made on the keyboard too.

On laptops without these drivers the widget hides itself.

## Requirements

- A Lenovo Legion or LOQ laptop with a kernel that provides the `lenovo-wmi-gamezone`, `lenovo-wmi-other` and `ideapad_laptop` drivers. Omarchy's kernel does.
- A section only appears when the firmware exposes its setting.

Tested on a Lenovo Legion 5 15IAX11 (Intel Arrow Lake + RTX 5070): performance modes, battery charge types, the toggles and the 60 Hz switch. The custom-mode sliders are shown and wired to the helper but have had little real-world use yet. Reports from other Legion and LOQ models are welcome.

## NVIDIA GPU power: enable nvidia-powerd

On Legion laptops with an NVIDIA GPU, the GPU power settings (cTGP and Dynamic Boost) only take effect while NVIDIA's `nvidia-powerd` service runs. Without it the GPU stays at its base power limit whatever mode is selected. `nvidia-smi -q -d POWER` then shows a current limit equal to the default (50 W on an RTX 5070 Laptop). The service ships with `nvidia-utils` but is not enabled by default:

```bash
sudo systemctl enable --now nvidia-powerd
```

After that the current limit follows cTGP, and Dynamic Boost adds to it under load. On AC power its log may show `DC power limits table is not supported`; that table is for battery power and the message can be ignored.

## Install

```bash
omarchy plugin add https://github.com/ivancorrea/omarchy-legion-control.git --enable
```

Changing settings needs root, so the plugin comes with a small helper that does the writing. Install it once from the plugin folder:

```bash
cd ~/.config/omarchy/plugins/ivancorrea.legion-control
sudo ./install-helper.sh
```

Until the helper is installed, the panel shows the current settings read-only.

Move the widget on the bar like any other, for example next to the battery:

```bash
omarchy bar move ivancorrea.legion-control --before omarchy.power
```

## How changes are made

Every hardware write goes through `/usr/local/bin/legion-control-helper`. The helper:

- accepts only a fixed list of commands: performance mode, six custom-mode limits, Fn Lock, USB charging and battery charge type;
- checks each value against the choices or minimum and maximum that the firmware itself reports, and refuses anything else;
- runs through `pkexec`, with a polkit policy that lets the active local user call it without a password, and nobody else.

The firmware enforces its own limits as well, so values outside Lenovo's ranges cannot be set. Higher power limits still mean more heat and fan noise.

To remove the helper:

```bash
sudo ~/.config/omarchy/plugins/ivancorrea.legion-control/uninstall-helper.sh
```

## Not included

- **GPU mode** (hybrid or discrete only): the driver does not expose the switch on Linux. Use the BIOS.
- **Fan curves**: not exposed by the mainline drivers.
- **Game library and launcher features** from Lenovo's Windows app: this plugin is only about hardware settings.

## Translations

Strings live in `i18n/<language>.json`, one file per Omarchy language code. English, Spanish and Brazilian Portuguese are included, and the widget follows the language picked in Omarchy under Setup > Language. To add a language, copy `i18n/en.json` and translate the values.

## License

MIT. See [LICENSE](LICENSE).
