#!/usr/bin/env bash
# Validate every Terraform folder and run its tests, four at a time. No cloud account needed.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
mkdir -p "${TF_PLUGIN_CACHE_DIR:-out}" out/tf
one() {
  local d=$1 log; log=out/tf/$(echo "$d" | tr / -).txt
  if terraform -chdir="$d" init -backend=false -input=false -no-color >"$log" 2>&1 && terraform -chdir="$d" validate -no-color >>"$log" 2>&1 &&
     { [ ! -d "$d/tests" ] || terraform -chdir="$d" test -no-color >>"$log" 2>&1; }; then
    echo "ok    $d  $(grep -oE '[0-9]+ passed' "$log" | tail -1)"
  else echo "FAIL  $d"; tail -40 "$log"; return 1; fi
}
export -f one
folders=$(find infra -name versions.tf -not -path '*/.terraform/*' -exec dirname {} \; | sort)
if [ -n "${TF_PLUGIN_CACHE_DIR:-}" ]; then one "$(echo "$folders" | grep 2-data)" || exit 1; fi    # fills the cache before the parallel part
echo "$folders" | xargs -P 4 -I{} bash -c 'one {}'
