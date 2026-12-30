#!/usr/bin/env bash
# test/check-tool-pins.sh
# ──────────────────────────────────────────────────────────────────────────────
# Does bootstrap.sh download, on each CPU, exactly the assets install/tool-versions.env
# holds a hash for?
#
# The URLs are written twice: in bootstrap.sh's verified_install calls, and in the table in
# scripts/update-tool-checksums.sh that computes the hashes. If they part company the
# checksum is of a different file and the tool is refused on a real box. This runs
# bootstrap.sh's own install block with stub installers, once per CPU, and compares.
#
# Offline, installs nothing. Whether the pins still match what upstream serves is
# `make tool-checksums`; whether the ARM binaries run is .github/workflows/arm64.yml.
#
# Exit codes:  0 in step   1 could not read bootstrap.sh   2 a mismatch or a missing pin
# ──────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")/.." || exit 1

# The block under test, plus the function it calls. Joined continuation lines, so each
# verified_* call is one line.
sha_fn="$(sed -n '/^tool_sha() {$/,/^}$/p' bootstrap.sh)"
cpu_block="$(sed -n '/^  local cpu=x86_64 /,/^  fi$/p' bootstrap.sh | sed 's/^  local /  /')"
calls="$(sed -e ':a' -e '/\\$/N; s/\\\n//; ta' bootstrap.sh | grep -E '^ +verified_(tree_)?install [a-z]')"
[[ -n "$sha_fn" && -n "$cpu_block" && -n "$calls" ]] || {
  echo "could not find the pinned-install block in bootstrap.sh — update this test with it" >&2
  exit 1
}

# shellcheck source=install/tool-versions.env
source install/tool-versions.env
rc=0
for machine in x86_64 aarch64; do
  # shellcheck disable=SC2329 # all three are called by the eval'd block
  got="$(
    uname() { echo "$machine"; }
    verified_install() { printf '%s %s\n' "$2" "$3"; }
    verified_tree_install() { verified_install "$@"; }
    eval "$sha_fn"$'\n'"$cpu_block"$'\n'"$calls"
  )"
  suffix=SHA256
  [[ "$machine" == aarch64 ]] && suffix=SHA256_AARCH64
  want="$(scripts/update-tool-checksums.sh --urls | while read -r key url; do
    [[ "$key" == *_"$suffix" ]] && printf '%s %s\n' "$url" "${!key:-}"
  done)"
  if grep -qvE ' [0-9a-f]{64}$' <<<"$got"; then
    echo "$machine: no valid pin for:" >&2
    grep -vE ' [0-9a-f]{64}$' <<<"$got" >&2
    rc=2
  fi
  if ! d="$(diff <(sort <<<"$want") <(sort <<<"$got"))"; then
    printf '%s: update-tool-checksums.sh (<) and bootstrap.sh (>) disagree:\n%s\n' "$machine" "$d" >&2
    rc=2
  else
    echo "$machine: $(wc -l <<<"$got") pinned downloads, all in step"
  fi
done
exit "$rc"
