# Legion Control for Omarchy

A bar widget for [Omarchy](https://omarchy.org) that controls the hardware settings of Lenovo Legion and LOQ laptops: performance mode, custom power limits, battery charging, Fn Lock, USB charging and the built-in screen's refresh rate on battery.

<p>
  <img src="screenshots/panel-en.png" alt="Legion Control panel in Balanced mode: performance modes, battery charging and system toggles" width="49%">
  <img src="screenshots/panel-custom-en.png" alt="Legion Control panel in Custom mode, with sliders for the CPU and GPU power and temperature limits" width="49%">
</p>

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

Changing settings needs root, so the writing is done by a small helper, installed once by an administrator. Copy this command from [the README on GitHub](https://github.com/ivancorrea/omarchy-legion-control#install), not from the copy in your plugin folder, and run it:

```bash
sudo -k /usr/bin/bash --noprofile --norc -euo pipefail -c '
export PATH=/usr/bin LC_ALL=C
umask 022
cd /
commit=cbad2c0cd8c1a586084e697dc4cc37b75d2d049c
src="https://raw.githubusercontent.com/ivancorrea/omarchy-legion-control/$commit/helper"
stage=$(mktemp -d /root/legion-control.XXXXXXXXXX)
trap "rm -rf -- $stage" EXIT
for f in legion-control-helper io.github.ivancorrea.legion-control.policy; do
  curl -q --proto =https --tlsv1.2 -fsS --max-redirs 0 --max-filesize 65536 --max-time 30 -o "$stage/$f" "$src/$f"
done
cd "$stage"
printf "%s  %s\n" \
  a2a069987db55e201e2b1a4a15d28e4557a4a6a213d438ad7449d4845fa52813 legion-control-helper \
  a249d942137ca98f9f1066ba12239983213a533e0d3d48122c410fcdf48be43e io.github.ivancorrea.legion-control.policy |
  sha256sum --check --strict
install -o root -g root -m 0755 legion-control-helper /usr/local/bin/legion-control-helper
install -o root -g root -m 0644 io.github.ivancorrea.legion-control.policy /usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy
echo "Legion Control helper installed."
'
```

Run as root, the command downloads the helper and its polkit policy from one fixed commit of this repository into a private folder under `/root`, checks each file against the SHA-256 written in the command itself, and installs them only if both match. It never reads anything from your plugin folder, so nothing a program running as your user can change there ends up as root.

Until the helper is installed, the panel shows the current settings read-only. It also stays read-only if the installed helper is not exactly the one this plugin version expects, and asks you to run the command again.

**Upgrading from 1.1.0**, which used a `legion-control-helper` pacman package: remove it first with `sudo pacman -Rns legion-control-helper`. Version 1.0.0 files are simply replaced.

Move the widget on the bar like any other, for example next to the battery:

```bash
omarchy bar move ivancorrea.legion-control --before omarchy.power
```

## How changes are made

Every hardware write goes through `/usr/local/bin/legion-control-helper`. The helper:

- accepts only a fixed list of commands: performance mode, six custom-mode limits, Fn Lock, USB charging and battery charge type;
- checks each value against the choices or minimum and maximum that the firmware itself reports, and refuses anything else (numbers must be plain decimals);
- runs through `pkexec`, with a polkit policy that lets the active local user call it without a password, and nobody else.

The firmware enforces its own limits as well, so values outside Lenovo's ranges cannot be set. Higher power limits still mean more heat and fan noise.

### Privilege boundary

- **What runs as root:** only `/usr/local/bin/legion-control-helper`, started by `pkexec` with fixed arguments chosen in the panel, plus the install command above when you run it. The panel calls `/usr/bin/pkexec` by absolute path and never runs anything from the plugin folder as root.
- **How it gets there:** the install command is the trust anchor. It names a full commit SHA and the SHA-256 of both files, root downloads them over HTTPS into a root-owned folder, and installs nothing unless both digests match. `tests/check-pins.sh` checks before a release that the command, the files in `helper/` at that commit and the plugin's own expectations agree.
- **Before every write:** at load the plugin checks that both installed files are regular root-owned files in root-owned directories, not writable by group or others, and that their SHA-256 matches the values pinned for this version. Otherwise it stays read-only.
- **Polkit:** the action allows the active local session only, with no password, and only for that exact helper path. Inactive and remote sessions are refused.
- **Out of scope:** malware already running as your user can hijack any command you type, including `sudo`. No install method can prevent that.

To remove the helper:

```bash
sudo rm -f /usr/local/bin/legion-control-helper /usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy
```

## Not included

- **GPU mode** (hybrid or discrete only): the driver does not expose the switch on Linux. Use the BIOS.
- **Fan curves**: not exposed by the mainline drivers.
- **Game library and launcher features** from Lenovo's Windows app: this plugin is only about hardware settings.

## Translations

Strings live in `i18n/<language>.json`, one file per Omarchy language code. English, Spanish and Brazilian Portuguese are included, and the widget follows the language picked in Omarchy under Setup > Language. To add a language, copy `i18n/en.json` and translate the values.

## License

MIT. See [LICENSE](LICENSE).
