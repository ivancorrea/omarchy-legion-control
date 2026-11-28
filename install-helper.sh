#!/bin/bash
# Installs the Legion Control root helper and its polkit policy, so the
# plugin can change hardware settings without asking for a password.
# Run once: sudo ./install-helper.sh   (or: pkexec "$PWD/install-helper.sh")
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
if (( EUID != 0 )); then
  echo "Run as root: sudo $0" >&2
  exit 1
fi
install -Dm755 "$dir/helper/legion-control-helper" /usr/local/bin/legion-control-helper
install -Dm644 "$dir/helper/io.github.ivancorrea.legion-control.policy" /usr/share/polkit-1/actions/io.github.ivancorrea.legion-control.policy
echo "Legion Control helper installed."
