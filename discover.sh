#!/bin/bash
# Runs once when the plugin loads. Prints key=value lines naming the sysfs
# directories the panel reads, and whether the root helper is installed.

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
if [[ -x /usr/local/bin/legion-control-helper && -r /usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy ]]; then
  echo "helper=yes"
fi
