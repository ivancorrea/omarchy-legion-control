#!/bin/bash
# Removes the Legion Control root helper and its polkit policy.
set -euo pipefail
if (( EUID != 0 )); then
  echo "Run as root: sudo $0" >&2
  exit 1
fi
rm -f /usr/local/bin/legion-control-helper /usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy
echo "Legion Control helper removed."
