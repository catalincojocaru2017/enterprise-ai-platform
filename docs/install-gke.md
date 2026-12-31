# Install on GKE: models

Time: about 90 minutes. Cost: two e2-standard-4 nodes and disks, plus the GPU node while it runs. The cluster fee of $0.10 per hour is covered by the monthly free tier for one zonal cluster.

**Before you start:** [the foundation](install-gcp.md), and GPU quota. A new project has zero. Ask for `GPUS_ALL_REGIONS` = 1 and the model you want (L4 or A100 80 GB) in your region.

## 1. Cluster

```bash
scripts/tf.sh dev 3-ai apply
eval "$(scripts/tf.sh dev 3-ai output -raw get_credentials)"
kubectl config current-context                        # must name this project and ai-platform
```

## 2. Platform

```bash
sed -i "s/REPLACE_WITH_DEV_PROJECT_ID/<dev-project>/" charts/platform-base/values-gke.yaml
git commit -am "Configure GKE environment" && git push
kubectl create namespace gpu-operator
kubectl apply -f labs/gke-gpu-operator-quota.yaml     # GKE allows system priority classes only where a quota says so
kubectl apply -f https://raw.githubusercontent.com/GoogleCloudPlatform/container-engine-accelerators/master/nvidia-driver-installer/cos/daemonset-preloaded.yaml
scripts/preflight.sh gke && scripts/bootstrap.sh gke
kubectl -n argocd get applications -w
```

## 3. GPU node

Choose one `gpu_pool` line in `infra/gcp/envs/dev/3-ai.tfvars`, then apply the stack. The driver installer starts on the new node by itself.

```bash
scripts/tf.sh dev 3-ai apply
kubectl get nodes -L nvidia.com/gpu.product,nvidia.com/gpu.count -w
kubectl apply -f labs/gpu-smoke.yaml && kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/gpu-smoke --timeout=10m
kubectl logs gpu-smoke && kubectl delete pod gpu-smoke
```

The 7B model in `chat-gpu` fits on an L4: 14 GiB of weights and about 4.6 GiB of KV cache. An A100 leaves far more room for the cache, so it serves more users at once.

## 4. Accept

The gateway has an internal address, so test through a port-forward:

```bash
kubectl -n ai-gateway port-forward svc/ai-gateway-istio 8080:80 &
KEY=$(kubectl -n llm get secret vllm-api-key -o jsonpath='{.data.VLLM_API_KEY}' | base64 -d)
curl -s localhost:8080/v1/chat/completions -H 'Host: chat-llm.ai.lab.internal' -H "Authorization: Bearer $KEY" \
  -H 'Content-Type: application/json' -d '{"model":"chat","messages":[{"role":"user","content":"Say hello in five words."}]}'
```

## Stop paying

```bash
# pause: gpu_pool = null, then
scripts/tf.sh dev 3-ai apply
# finish. Delete the gateway first: its load balancer was made by Kubernetes, so Terraform does not know it
kubectl -n argocd delete application root --wait=false; kubectl delete namespace ai-gateway
scripts/tf.sh dev 3-ai destroy
gcloud compute forwarding-rules list && gcloud compute disks list
```
