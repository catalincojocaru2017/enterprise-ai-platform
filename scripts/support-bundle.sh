#!/usr/bin/env bash
# Collect evidence for a root cause analysis. Read-only on the cluster; Secrets are never read.
# Usage: scripts/support-bundle.sh [kube-context] [output-dir]
set -uo pipefail
ctx=${1:-$(kubectl config current-context)}
out=${2:-evidence/bundle-$(date -u +%Y%m%dT%H%M%SZ)}
mkdir -p "$out/logs"
k() { kubectl --context "$ctx" --request-timeout=30s "$@"; }
save() { local f=$1; shift; "$@" > "$out/$f" 2>&1 || echo "(command failed: $*)" >> "$out/$f"; }
{ echo "context: $ctx"; echo "collected (UTC): $(date -u +%FT%TZ)"; } > "$out/README.txt"

save version.txt          k version
save nodes.txt            k get nodes -o wide -L nvidia.com/gpu.product,nvidia.com/gpu.count,nvidia.com/mig.config,nvidia.com/mig.config.state,nvidia.com/device-plugin.config
save nodes-describe.txt   k describe nodes
save pods.txt             k get pods -A -o wide
save events.txt           k get events -A --sort-by=.lastTimestamp
save applications.txt     k -n argocd get applications -o wide
save inferenceservices.yaml k get inferenceservices -A -o yaml
save runtimes.yaml        k get clusterservingruntimes -o yaml
save routes.yaml          k get gateways,httproutes -A -o yaml
save scaling.txt          k get scaledobjects,hpa -A
save externalsecrets.txt  k get externalsecrets,clustersecretstores -A
save clusterpolicy.yaml   k get clusterpolicies.nvidia.com -o yaml

for ns in llm kserve ai-gateway gpu-operator istio-system external-secrets observability argocd; do
  for pod in $(k -n "$ns" get pods -o name 2>/dev/null); do
    n=${pod#pod/}
    k -n "$ns" logs "$n" --all-containers --prefix --tail=400 > "$out/logs/$ns--$n.log" 2>&1
    if [ "$(k -n "$ns" get pod "$n" -o jsonpath='{.status.containerStatuses[*].restartCount}' | tr ' ' '+' | bc 2>/dev/null || echo 0)" != 0 ]; then
      k -n "$ns" logs "$n" --all-containers --prefix --previous --tail=400 > "$out/logs/$ns--$n.previous.log" 2>&1
    fi
  done
done
# Mask anything that looks like a credential before the bundle leaves the site.
find "$out" -type f -exec sed -i -E \
  -e 's/([Bb]earer )[A-Za-z0-9._~+\/-]{8,}=*/\1[MASKED]/g' \
  -e 's/((password|passwd|token|api[_-]?key|secret)["'"'"']?[=:] ?["'"'"']?)[A-Za-z0-9._~+\/-]{8,}=*/\1[MASKED]/Ig' {} +
tar -czf "$out.tar.gz" -C "$(dirname "$out")" "$(basename "$out")"
echo "Wrote $out.tar.gz. Read it before you send it: masking catches common patterns, not everything."
