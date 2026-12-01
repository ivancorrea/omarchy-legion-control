#!/bin/bash
# Runs once when the plugin loads. Prints key=value lines naming the sysfs
# directories the panel reads, and whether the root helper is installed.

helper=/usr/bin/legion-control-helper
policy=/usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy
# Digests of the files the legion-control-helper package installs; they match
# sha256sums in packaging/helper/PKGBUILD (tests/check-packaging.sh checks this).
helper_sha256=e1431f7af52f8b823e3f97f44b33f80e1c3cf62140fc058d8becfc0ae4092bb7
policy_sha256=53bfc02ffa915c842bf254726f2d4d880a2ee1ffab7782adf1126f2c87b44f14

# Root-owned and not writable by group or others.
root_only() {
  local meta
  meta=$(/usr/bin/stat -c '%u %a' -- "$1" 2>/dev/null) || return 1
  [[ $meta =~ ^0\ ([0-7]{3,4})$ ]] && (( (8#${BASH_REMATCH[1]} & 8#022) == 0 ))
}

# A regular root-owned file in a root-owned directory, with the expected digest.
trusted() {
  [[ -f $1 && ! -L $1 ]] && root_only "$1" && root_only "${1%/*}" || return 1
  [[ $(/usr/bin/sha256sum -- "$1" 2>/dev/null) == "$2  $1" ]]
}

for d in /sys/class/platform-profile/*; do
  [[ -r $d/name && $(<"$d/name") == "lenovo-wmi-gamezone" ]] && echo "profile_dir=$d" && break
done
for a in /sys/class/firmware-attributes/lenovo-wmi-other-*/attributes; do
  [[ -d $a ]] && echo "attrs_dir=$a" && break
done
for i in /sys/bus/platform/devices/VPC2004:*; do
  [[ -d $i ]] && echo "ideapad_dir=$i" && break
done
for b in /sys/class/power_supply/*; do
  [[ $(<"$b/type") == "Battery" && -e $b/charge_types ]] && echo "battery_dir=$b" && break
done
# Writes stay off unless both files are exactly the reviewed ones. Anything
# else found, including the old /usr/local/bin install, asks for a reinstall.
if trusted "$helper" "$helper_sha256" && trusted "$policy" "$policy_sha256"; then
  echo "helper=yes"
elif [[ -e $helper || -e $policy || -e /usr/local/bin/legion-control-helper ]]; then
  echo "helper=outdated"
fi
