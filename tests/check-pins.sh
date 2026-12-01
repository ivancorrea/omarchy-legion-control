#!/bin/bash
# Run before tagging a release. Checks that the README install command pins a
# commit whose helper files match the digests written in that command, that
# helper/ has not changed since, and that discover.sh expects the same digests.
set -euo pipefail
cd "$(dirname "$0")/.."

commit=$(sed -n 's/^commit=\([0-9a-f]\{40\}\)$/\1/p' README.md)
[[ -n $commit ]] || { echo "README: the install command must set commit= to a full 40-character SHA" >&2; exit 1; }
git cat-file -e "$commit^{commit}" 2>/dev/null || { echo "README: commit $commit is not in this repository" >&2; exit 1; }

fail=0
check() {  # <file> <variable in discover.sh>
  local file=$1 var=$2 name=${1##*/} pinned readme current
  pinned=$(git show "$commit:$file" | sha256sum | cut -d' ' -f1)
  readme=$(sed -n "s/^  \([0-9a-f]\{64\}\) $name \\\\\$/\1/p; s/^  \([0-9a-f]\{64\}\) $name |\$/\1/p" README.md)
  current=$(sha256sum "$file" | cut -d' ' -f1)
  [[ $readme == "$pinned" ]] || { echo "README: digest for $name does not match commit $commit" >&2; fail=1; }
  [[ $current == "$pinned" ]] || { echo "$file changed since $commit: commit it first, then update the README pins" >&2; fail=1; }
  grep -q "^$var=$pinned\$" discover.sh || { echo "discover.sh: $var differs from the README pin" >&2; fail=1; }
}
check helper/legion-control-helper helper_sha256
check helper/io.github.ivancorrea.legion-control.policy policy_sha256

grep -q 'exec.path">/usr/local/bin/legion-control-helper<' helper/io.github.ivancorrea.legion-control.policy ||
  { echo "policy: exec.path must be /usr/local/bin/legion-control-helper" >&2; fail=1; }
grep -q 'helperPath: "/usr/local/bin/legion-control-helper"' Panel.qml ||
  { echo "Panel.qml: helperPath must be /usr/local/bin/legion-control-helper" >&2; fail=1; }

(( fail == 0 )) && echo "pins OK: commit $commit"
exit "$fail"
