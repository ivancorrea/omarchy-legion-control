#!/bin/bash
# Run before tagging a release. Checks that the PKGBUILD pins a commit whose
# helper files match its sha256sums, and that discover.sh expects the same
# digests, so the package, the repository and the plugin agree.
set -euo pipefail
cd "$(dirname "$0")/.."
pkgbuild=packaging/helper/PKGBUILD
commit=$(sed -n 's/^_commit=\([0-9a-f]\{40\}\)$/\1/p' "$pkgbuild")
[[ -n $commit ]] || { echo "PKGBUILD: _commit must be a full 40-character SHA" >&2; exit 1; }
mapfile -t sums < <(sed -n "s/^.*'\([0-9a-f]\{64\}\)'.*$/\1/p" "$pkgbuild")
files=(helper/legion-control-helper helper/io.github.ivancorrea.legion-control.policy LICENSE)
(( ${#sums[@]} == ${#files[@]} )) || { echo "PKGBUILD: expected ${#files[@]} sha256sums" >&2; exit 1; }
fail=0
for i in "${!files[@]}"; do
  pinned=$(git show "$commit:${files[i]}" | sha256sum | cut -d' ' -f1)
  current=$(sha256sum "${files[i]}" | cut -d' ' -f1)
  [[ $pinned == "${sums[i]}" ]] || { echo "PKGBUILD sum for ${files[i]} does not match commit $commit" >&2; fail=1; }
  [[ $current == "$pinned" ]] || { echo "${files[i]} changed since $commit: update _commit and sha256sums" >&2; fail=1; }
done
grep -q "^helper_sha256=${sums[0]}$" discover.sh || { echo "discover.sh: helper_sha256 differs from the PKGBUILD" >&2; fail=1; }
grep -q "^policy_sha256=${sums[1]}$" discover.sh || { echo "discover.sh: policy_sha256 differs from the PKGBUILD" >&2; fail=1; }
pkgver=$(sed -n 's/^pkgver=//p' "$pkgbuild")
grep -q "\"version\": \"$pkgver\"" manifest.json || { echo "manifest.json version differs from pkgver $pkgver" >&2; fail=1; }
(( fail == 0 )) && echo "packaging OK: commit $commit, pkgver $pkgver"
exit "$fail"
