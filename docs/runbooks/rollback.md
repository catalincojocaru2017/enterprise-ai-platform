# Rollback runbook

**Decide fast.** Roll back when a pass condition fails and the cause is not known within 15 minutes. Collect evidence first, it takes a minute: `scripts/support-bundle.sh`.

Git is the source of truth. **Do not use `helm rollback` or `kubectl edit`:** Argo CD will undo it, or drift will hide the real state.

| What went wrong | Rollback | Time |
|---|---|---|
| Canary is worse than stable | Set `canary.enabled: false` | Seconds: stable never stopped |
| Bad after promotion | `git revert` the promotion commit | One model load |
| Bad chart version | `git revert`, then check CRDs (below) | Minutes |
| GPU driver | Revert, then restart the driver pod node by node | 10 to 15 minutes per node |
| Kubernetes minor version | No downgrade on AKS. RKE2: restore the etcd snapshot, with data loss since then | Hours: test before |

```bash
git log --oneline -5
git revert --no-edit <commit> && git push
argocd app sync root            # or wait up to three minutes
kubectl -n llm get inferenceservice chat -w
```

## Emergency: Git or Argo CD is not available

```bash
kubectl -n argocd patch application root --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
kubectl -n argocd patch application model-chat-gpu --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
# apply the last good manifest, then write in the ticket that the cluster differs from Git
```

Put the same change into Git and switch automation on again before you close the incident.

## CRDs do not roll back cleanly

A newer CRD can hold objects that the older one rejects. Before you revert a chart that changed CRDs, check stored versions:

```bash
kubectl get crd <name> -o jsonpath='{.status.storedVersions}'
```

If the old CRD does not know a stored version, roll **forward** with a fixed release. Never delete a CRD to "clean up": it deletes every object of that type.

## After the rollback

- [ ] Load test matches the numbers from before the upgrade.
- [ ] Alerts are quiet for 30 minutes.
- [ ] Reason written down, and a check added that would have caught it.
