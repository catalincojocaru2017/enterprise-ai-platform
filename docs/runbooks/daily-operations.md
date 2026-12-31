# Daily operations

## Five-minute morning check

```bash
kubectl -n argocd get applications | grep -v "Synced.*Healthy"
kubectl get pods -A | grep -vE "Running|Completed"
kubectl -n llm get inferenceservices
kubectl get externalsecrets -A | grep -v True
kubectl get nodes -L nvidia.com/gpu.count,nvidia.com/mig.config.state
```

Then open **LLM serving** in Grafana: first token, queue, KV cache, preemptions.

## Add a model

1. Size it: `tools/sizing.py`.
2. Copy `workloads/chat-gpu.yaml`, change name, model and flags. The schema rejects unknown fields.
3. Add the file name to `models:` in `gitops/envs/<env>.yaml`, and re-apply that root file.
4. Load test it and record the numbers in the pull request.

## Rotate the model API key

1. Write the new value to the vault.
2. Wait for `refreshInterval`, or force it: `kubectl -n llm annotate externalsecret vllm-api-key force-sync=$(date +%s) --overwrite`.
3. vLLM reads the key once, at start. Restart: `kubectl -n llm rollout restart deployment chat-predictor`.
4. With one replica this is downtime. Tell the callers when to switch.

## Drain a GPU node

```bash
kubectl drain <node> --ignore-daemonsets --delete-emptydir-data --timeout=15m
kubectl uncordon <node>
```

A drain that hangs usually means a PodDisruptionBudget with no spare replica.

## Who gets called

| Level | Does | Hands over with |
|---|---|---|
| L1 | Morning check, known alerts, follows this page | Alert name and time |
| L2 | RCA playbooks, rollback, node drain | Support bundle and what was tried |
| L3 | New failures, performance, upstream bugs, writes the RCA | Finished RCA and a prevention task |
