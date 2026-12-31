#!/usr/bin/env bash
# Create random lab secrets in the secret-source namespace (the stand-in for a vault).
# Values are generated, never printed, and never written to disk.
set -euo pipefail
ctx=${CTX:-kind-ai-lab}
k() { kubectl --context "$ctx" "$@"; }
k create namespace secret-source --dry-run=client -o yaml | k apply -f - >/dev/null
for name in grafana-admin vllm-api-key; do
  if k -n secret-source get secret "$name" >/dev/null 2>&1; then
    echo "$name exists, kept"
  else
    k -n secret-source create secret generic "$name" --from-literal=password="$(openssl rand -hex 16)"
  fi
done
