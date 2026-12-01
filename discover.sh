#!/bin/bash
# Runs once when the plugin loads. Prints key=value lines naming the sysfs
# directories the panel reads, and whether the root helper is installed.

helper=/usr/local/bin/legion-control-helper
policy=/usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy
# Digests of the files the README install command installs; they match the
# digests in that command (tests/check-pins.sh checks this).
helper_sha256=a2a069987db55e201e2b1a4a15d28e4557a4a6a213d438ad7449d4845fa52813
policy_sha256=a249d942137ca98f9f1066ba12239983213a533e0d3d48122c410fcdf48be43e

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
# else found, including the 1.1.0 package in /usr/bin, asks for a reinstall.
if trusted "$helper" "$helper_sha256" && trusted "$policy" "$policy_sha256" && [[ ! -e /usr/bin/legion-control-helper ]]; then
  echo "helper=yes"
elif [[ -e $helper || -e $policy || -e /usr/bin/legion-control-helper ]]; then
  echo "helper=outdated"
fi
