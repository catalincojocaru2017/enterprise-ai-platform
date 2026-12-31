# 06 External Secrets errors

**What it means.** Either the operator cannot read the vault, or the copy is right and the application still uses the old value.

## Collect evidence first

```bash
kubectl get clustersecretstore platform -o jsonpath='{.status.conditions}'; echo
kubectl -n llm describe externalsecret vllm-api-key | tail -20
kubectl -n external-secrets logs deploy/external-secrets --tail=50
kubectl -n external-secrets get sa external-secrets -o yaml | grep -A3 annotations
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| Store not Ready, `AADSTS700213` or `AADSTS70021` | The federated credential does not match issuer, namespace or service account | Compare with `subject` in `infra/aks/main.tf` |
| Store not Ready, `Forbidden` from Key Vault | Missing role, or it was assigned minutes ago | Grant Key Vault Secrets User, wait ten minutes |
| Store Ready, `SecretSyncedError`, not found | Wrong key or property name | Compare with the vault |
| Synced, but clients get 401 | The pod read the old value at start | Restart the Deployment |
| `no matches for kind ... v1beta1` | Old API version after an upgrade to External Secrets 3 | Convert manifests to `external-secrets.io/v1` |

**Fixed when:** `kubectl get externalsecrets -A` shows True everywhere, and a real request succeeds with the new key.

**Prevent it:** alert on ExternalSecrets that are not Ready, and rehearse a rotation each quarter.
