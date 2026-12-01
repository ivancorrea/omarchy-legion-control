#!/bin/bash
# Sets the internal panel's refresh rate: "low" picks the slowest mode of at
# least 59 Hz at the current resolution, "high" the fastest. Keeps the
# current resolution, position and scale.
set -euo pipefail
want=${1:-high}
json=$(hyprctl monitors -j)
mon=$(jq -c '[.[] | select(.name | test("^(eDP|LVDS|DSI)-"))][0] // empty' <<<"$json")
[[ -n $mon ]] || exit 0
name=$(jq -r .name <<<"$mon")
res="$(jq -r .width <<<"$mon")x$(jq -r .height <<<"$mon")"
rates=$(jq -r --arg res "$res" '.availableModes[] | select(startswith($res + "@")) | sub(".*@"; "") | sub("Hz$"; "")' <<<"$mon")
if [[ $want == "low" ]]; then
  rate=$(awk '$1 >= 59' <<<"$rates" | sort -n | head -1)
else
  rate=$(sort -n <<<"$rates" | tail -1)
fi
[[ -n $rate ]] || exit 0
current=$(jq -r .refreshRate <<<"$mon")
awk -v a="$current" -v b="$rate" 'BEGIN { exit !(a - b < 0.5 && b - a < 0.5) }' && exit 0
x=$(jq -r .x <<<"$mon"); y=$(jq -r .y <<<"$mon"); scale=$(jq -r .scale <<<"$mon")
[[ $name =~ ^[A-Za-z0-9-]+$ && $res =~ ^[0-9]+x[0-9]+$ && $rate =~ ^[0-9]+(\.[0-9]+)?$ &&
   $x =~ ^-?[0-9]+$ && $y =~ ^-?[0-9]+$ && $scale =~ ^[0-9]+(\.[0-9]+)?$ ]] || exit 1
hyprctl eval "hl.monitor({ output = \"$name\", mode = \"$res@$rate\", position = \"${x}x${y}\", scale = $scale })" >/dev/null
