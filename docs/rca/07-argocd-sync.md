# 07 Argo CD OutOfSync or Degraded

**What it means.** OutOfSync: the cluster differs from Git. Degraded: it was applied and is not healthy. They have different causes.

## Collect evidence first

```bash
kubectl -n argocd get applications
kubectl -n argocd get application <app> -o jsonpath='{.status.operationState.message}{"\n"}{range .status.conditions[*]}{.type}: {.message}{"\n"}{end}'
argocd app diff <app>
kubectl -n argocd logs deploy/argocd-repo-server --tail=50
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| `ComparisonError`, `failed to fetch` | Chart repository or Git is not reachable, or the version does not exist | Test from the repo-server pod. At an isolated site set `mirror.enabled` |
| `no matches for kind` | The CRD is not installed yet, or was removed by an upgrade | Fix the wave order, sync the CRD application first |
| `metadata.annotations: Too long` | Large CRD with client-side apply | Use `ServerSideApply=true` |
| Always OutOfSync on one field | A controller writes that field | `ignoreDifferences` for that exact field, not for the object |
| A manual fix disappears | `selfHeal` works as intended | Change it in Git |
| Later waves never start | An earlier application is not healthy | Fix the first unhealthy one |
| Stuck deleting | A finalizer waits for a controller that is gone | Bring the controller back. Remove a finalizer only when you know what it cleans up |

**Fixed when:** all applications are Synced and Healthy, with automation on.

**Prevent it:** render and diff every version change in the pull request.
