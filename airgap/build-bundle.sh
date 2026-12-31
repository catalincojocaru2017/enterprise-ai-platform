#!/usr/bin/env bash
# CONNECTED side: collect everything the isolated site needs into ./bundle.
# Needs helm, hauler 2.x, python3, curl, git. Plan for 100 GB of free disk (vLLM images are large).
set -euo pipefail
cd "$(dirname "$0")/.."
RKE2_VERSION=${RKE2_VERSION:-v1.36.8+rke2r1}
out=${1:-bundle}; mkdir -p "$out/charts" "$out/rke2"

echo "== images"
python3 tools/image_list.py --env rke2 --hauler > "$out/hauler-images.yaml"
hauler store sync --store "$out/store" --filename "$out/hauler-images.yaml" --platform linux/amd64
hauler store save --store "$out/store" --filename "$out/images.tar.zst"
rm -rf "$out/store"

echo "== charts"
python3 - <<'PY' | while read -r repo chart version; do
import json
for c in json.load(open("gitops/platform/components.json"))["components"]:
    if "chart" in c: print(c["repo"], c["chart"], c["version"])
print("https://argoproj.github.io/argo-helm argo-cd 10.21.1")
PY
  case $repo in
    oci://*) helm pull "$repo/$chart" --version "$version" -d "$out/charts" ;;
    *)       helm pull "$chart" --repo "$repo" --version "$version" -d "$out/charts" ;;
  esac
done

echo "== RKE2 $RKE2_VERSION"
base="https://github.com/rancher/rke2/releases/download/${RKE2_VERSION/+/%2B}"
for f in rke2-images.linux-amd64.tar.zst rke2.linux-amd64.tar.gz sha256sum-amd64.txt; do
  curl -fL --retry 3 -o "$out/rke2/$f" "$base/$f"
done
curl -fL -o "$out/rke2/install.sh" https://get.rke2.io
(cd "$out/rke2" && sha256sum --check --ignore-missing sha256sum-amd64.txt)

echo "== this repository"
git bundle create "$out/repo.bundle" --all

(cd "$out" && find . -type f ! -name MANIFEST.sha256 -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256)
echo "Bundle ready in $out. Carry the folder and send the hash of MANIFEST.sha256 by a separate route:"
sha256sum "$out/MANIFEST.sha256"
