#!/usr/bin/env bash
# ISOLATED side: verify the bundle, then push images and charts to Harbor.
# First: create the public projects "mirror" and "charts" in Harbor, and log in with a robot account:
#   hauler login harbor.lab.internal ; helm registry login harbor.lab.internal
set -euo pipefail
in=${1:-bundle}; registry=${REGISTRY:-harbor.lab.internal}
(cd "$in" && sha256sum --check --quiet MANIFEST.sha256) || { echo "Checksum mismatch: do not load this bundle." >&2; exit 1; }
echo "checksums match"
hauler store load --store "$in/store" --filename "$in/images.tar.zst"
hauler store copy --store "$in/store" "registry://$registry/mirror"
for c in "$in"/charts/*.tgz; do helm push "$c" "oci://$registry/charts"; done
echo "Loaded. Prove it from a node:  crictl pull docker.io/library/busybox:1.37.0"
