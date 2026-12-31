#!/usr/bin/env bash
# Check that a cluster is ready for the platform. Read-only.
# Usage: scripts/preflight.sh kind|gke|aks|rke2 [kube-context]     Exit 0 = ready, 1 = something failed.
set -uo pipefail
env=${1:?usage: preflight.sh kind|gke|aks|rke2 [kube-context]}
ctx=${2:-$([ "$env" = kind ] && echo kind-ai-lab || kubectl config current-context)}
k() { kubectl --context "$ctx" --request-timeout=15s "$@"; }
fail=0
ok()   { printf 'PASS  %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; }
bad()  { printf 'FAIL  %s\n' "$*"; fail=1; }

for t in kubectl helm jq; do command -v "$t" >/dev/null && ok "$t found" || bad "$t is not installed"; done
minor=$(k version -o json 2>/dev/null | jq -r '.serverVersion.minor // empty' | tr -dc 0-9)
if [ -z "$minor" ]; then bad "cannot reach the API server on context $ctx"; exit 1; fi
[ "$minor" -ge 32 ] && ok "Kubernetes 1.$minor" || bad "Kubernetes 1.$minor; KServe needs 1.32 or newer"

admin=$(k auth can-i '*' '*' --all-namespaces 2>/dev/null)
[ "$admin" = yes ] && ok "cluster-admin rights" || bad "installing needs cluster-admin"

notready=$(k get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type=="Ready" and .status!="True"))] | length')
[ "$notready" = 0 ] && ok "all nodes Ready" || bad "$notready node(s) not Ready"

sc=$(k get storageclass -o json | jq -r '.items[] | select(.metadata.annotations["storageclass.kubernetes.io/is-default-class"]=="true") | .metadata.name')
[ -n "$sc" ] && ok "default storage class: $sc" || bad "no default storage class; Prometheus and Tempo volumes will stay Pending"

for crd in inferenceservices.serving.kserve.io gateways.gateway.networking.k8s.io certificates.cert-manager.io; do
  owner=$(k get crd "$crd" -o json 2>/dev/null | jq -r '.metadata.labels["app.kubernetes.io/instance"] // .metadata.annotations["argocd.argoproj.io/tracking-id"] // "unknown"')
  [ -n "$owner" ] && warn "$crd already exists (owner: $owner). A second installation will fight over it."
done

if [ "$env" != kind ]; then
  gpus=$(k get nodes -o json | jq '[.items[].status.allocatable | to_entries[] | select(.key|startswith("nvidia.com/")) | .value | tonumber] | add // 0')
  pci=$(k get nodes -l feature.node.kubernetes.io/pci-10de.present=true -o name 2>/dev/null | wc -l)
  [ "$gpus" -gt 0 ] && ok "$gpus GPU resources allocatable" || warn "no GPU resources yet ($pci nodes show NVIDIA hardware). Normal before the GPU Operator runs."
fi
if [ "$env" = rke2 ]; then
  code=$(curl -sS -m 10 -o /dev/null -w '%{http_code}' https://harbor.lab.internal/api/v2.0/ping 2>/dev/null)
  [ "$code" = 200 ] && ok "Harbor answers over trusted TLS" || bad "Harbor ping returned '$code'; check DNS and the CA certificate on this machine"
  curl -sS -m 5 -o /dev/null https://registry-1.docker.io/v2/ 2>/dev/null && warn "this machine can reach the internet; the site is not isolated from here"
fi
[ "$fail" = 0 ] && echo "Ready." || echo "Not ready: fix the FAIL lines first."
exit "$fail"
