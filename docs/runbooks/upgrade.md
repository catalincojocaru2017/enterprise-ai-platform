# Upgrade runbook

**Rule:** one component per change, one environment at a time: kind, then test, then production. Every upgrade has a rollback you have already practised.

## Before any upgrade

```bash
kubectl -n argocd get applications                       # all Synced and Healthy
scripts/support-bundle.sh                                # the "before" picture
python3 tools/loadgen.py --url "$URL" --model chat -c 8 -n 50 --insecure | tee evidence/before.json
```

- [ ] Release notes read, from the current version to the target. Breaking changes written in the change request.
- [ ] Rollback steps written, with a time limit for the decision.
- [ ] Isolated site: new images and charts are already in Harbor.
- [ ] Stateful parts backed up: etcd, Harbor, Prometheus volumes if you must keep history.

## vLLM engine (0.35 to 0.36), with a canary

Needs one free GPU. Edit `workloads/chat-gpu.yaml` and push:

```yaml
canary:
  enabled: true
  name: v036
  trafficPercent: 10
  image: docker.io/vllm/vllm-openai:v0.36.0
```

| Step | Do | Continue only if |
|---|---|---|
| 1 | Wait for `CanaryPredictorReady=True` | Pod is Ready, no restarts |
| 2 | Watch the per-pod panels for 15 minutes under load | First-token and inter-token p95 are within 10% of stable, no new errors |
| 3 | Set `trafficPercent: 50`, wait 15 minutes | Same |
| 4 | Promote in **one** commit: `stableName: v036`, `image: docker.io/vllm/vllm-openai:v0.36.0`, `canary.enabled: false` | InferenceService is Ready |
| 5 | Repeat the load test, compare with `before.json` | Numbers match |
| 6 | Later: move the image to `charts/platform-config/values.yaml` for all models and empty `image` | No pod restarts |

Read before step 1: has a metric you alert on been renamed or removed? Check that `/metrics` on the canary pod still has every name used in `charts/platform-config/rules/llm.yaml`.

During step 4 the route can point at the old Service for a moment. Promote at a quiet time, and let clients retry.

**Only one GPU?** Then there is no canary. Announce downtime, change `image`, and expect the length of one model load (time it in advance).

## Platform charts

Change `version` in `gitops/platform/components.json`, render, and read the difference before you push:

```bash
helm template x <chart> --repo <repo> --version <old> -f platform/<name>/values.yaml > /tmp/old.yaml
helm template x <chart> --repo <repo> --version <new> -f platform/<name>/values.yaml > /tmp/new.yaml
diff /tmp/old.yaml /tmp/new.yaml | less
```

| Component | Watch out for |
|---|---|
| Gateway API CRDs | First. Never go below what Istio and KServe need. Never delete them: that deletes every route |
| cert-manager | One minor version at a time |
| External Secrets | 3.x removes `v1beta1`. Convert first |
| Istio | base, then istiod, then restart the gateway pod so it gets the new proxy |
| kube-prometheus-stack | Major versions often change CRDs |
| KServe | `kserve-crd` first, then `kserve`. Same version for both |
| GPU Operator | Driver change unloads the GPU driver: drain GPU nodes one by one. `autoUpgrade` is off here for that reason |
| Argo CD | Not managed by itself in this repository. Upgrade with `helm upgrade`, last |

## Kubernetes

1. Check that every component supports the target version. KServe and the GPU Operator are usually the last to do so.
2. Look for removed APIs: `kubectl get --raw /metrics | grep apiserver_requested_deprecated_apis`.
3. Control plane first, then system nodes, then GPU nodes one at a time. One minor version per step.
4. RKE2: servers one by one, then agents. Take an etcd snapshot first: `rke2 etcd-snapshot save --name before-upgrade`.
5. A new node image can bring a new kernel. With precompiled drivers, check that the matching driver image exists **before** you upgrade.
