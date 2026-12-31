#!/usr/bin/env bash
# Install Argo CD and hand the cluster over to Git.  Usage: scripts/bootstrap.sh kind|gke|aks|rke2 [kube-context]
set -euo pipefail
cd "$(dirname "$0")/.."
env=${1:?usage: bootstrap.sh kind|gke|aks|rke2 [kube-context]}
ctx=${2:-$([ "$env" = kind ] && echo kind-ai-lab || kubectl config current-context)}
[ -f "gitops/envs/$env.yaml" ] || { echo "unknown environment: $env" >&2; exit 2; }
if grep -rqE 'YOUR_ORG' "gitops/envs/$env.yaml"; then
  echo "Set your repository first: grep -rl YOUR_ORG gitops | xargs sed -i 's/YOUR_ORG/<your GitHub name>/'" >&2; exit 2
fi
if [ "$env" != kind ] && grep -rnE 'REPLACE_WITH' platform/*/values-"$env".yaml charts/*/values-"$env".yaml; then
  echo "Fill in the REPLACE_WITH values above and push them first." >&2; exit 2
fi
if [ "$env" != kind ]; then
  read -r -p "Install the platform on context '$ctx'? Type the context name to continue: " answer
  [ "$answer" = "$ctx" ] || { echo "stopped"; exit 1; }
fi
chart=(argo-cd --repo https://argoproj.github.io/argo-helm)
[ "$env" = rke2 ] && chart=(oci://harbor.lab.internal/charts/argo-cd)
helm --kube-context "$ctx" upgrade --install argocd "${chart[@]}" --version 10.21.1 \
  --namespace argocd --create-namespace -f platform/argocd/values.yaml --wait --timeout 10m
kubectl --context "$ctx" apply -f "gitops/envs/$env.yaml"
echo "Watch it converge:  kubectl --context $ctx -n argocd get applications -w"
