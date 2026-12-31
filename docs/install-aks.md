# Install on AKS

Time: about 90 minutes, mostly waiting. Cost while it runs with one A100: about $0.46 per hour for two system nodes, plus $0.97 (spot) or $4.78 (regular) for the GPU node, plus disks and a load balancer.

**Before you start:** a budget alert on the subscription, and quota for the GPU family. Spot and regular cores are separate quotas. Quota requests can take days.

```bash
az vm list-usage -l westeurope -o table | grep -iE "NCADS|Spot"
```

## 1. Infrastructure

```bash
cd infra/aks
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
printf 'api_server_allowed_cidrs = ["%s/32"]\n' "$(curl -s https://api.ipify.org)" > terraform.tfvars
terraform init && terraform plan -out tf.plan     # read the plan
terraform apply tf.plan
eval "$(terraform output -raw get_credentials)"
cd ../..
```

The GPU pool is off by default. Leave it off until step 4.

## 2. Secrets

Create the two values in Key Vault. The commands do not print them.

```bash
KV=$(terraform -chdir=infra/aks output -raw key_vault_name)
for s in grafana-admin vllm-api-key; do
  az keyvault secret set --vault-name "$KV" -n "$s" --value "$(openssl rand -hex 24)" -o none
done
```

## 3. Platform

Fill in the placeholders, push, and bootstrap.

```bash
grep -rn REPLACE_WITH platform charts     # client ID, vault name, tenant ID: see terraform output
git commit -am "Configure AKS environment" && git push
scripts/preflight.sh aks
scripts/bootstrap.sh aks
kubectl -n argocd get applications -w
```

`gpu-operator` stays healthy without a GPU node. The model stays Pending until step 4.

## 4. GPU node

```bash
terraform -chdir=infra/aks apply -var gpu_pool_enabled=true
kubectl get nodes -L nvidia.com/gpu.product,nvidia.com/gpu.count -w     # 10 to 15 minutes for the driver
kubectl apply -f labs/gpu-smoke.yaml && kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/gpu-smoke --timeout=10m
kubectl logs gpu-smoke && kubectl delete pod gpu-smoke
```

## 5. Accept

```bash
IP=$(kubectl -n ai-gateway get gateway ai-gateway -o jsonpath='{.status.addresses[0].value}')
KEY=$(kubectl -n llm get secret vllm-api-key -o jsonpath='{.data.VLLM_API_KEY}' | base64 -d)
curl -k --resolve chat-llm.ai.lab.internal:443:$IP https://chat-llm.ai.lab.internal/v1/chat/completions \
  -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"model":"chat","messages":[{"role":"user","content":"Say hello in five words."}]}'
```

`-k` accepts the lab certificate. In production, give clients the CA certificate instead.

## Stop paying

```bash
terraform -chdir=infra/aks apply -var gpu_pool_enabled=false    # pause: removes only the GPU node
terraform -chdir=infra/aks destroy                              # finish: removes everything
az resource list --tag purpose=lab -o table                     # must be empty
```
