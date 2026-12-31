# RCA playbooks

Each playbook has the same four parts: what it means, evidence to collect, a table that matches evidence to a cause, and how to prevent it.

## Models and Kubernetes

| Symptom | Playbook |
|---|---|
| GPU pod stays Pending | [01](01-gpu-pod-pending.md) |
| Slow first token, slow tokens, growing queue | [02](02-ttft-breach.md) |
| KV cache nearly full, preemptions | [03](03-kv-cache-preemption.md) |
| Model pod crashes while starting | [04](04-model-startup-crash.md) |
| ImagePullBackOff | [05](05-image-pull.md) |
| Secret missing or stale | [06](06-external-secrets.md) |
| Argo CD OutOfSync or Degraded | [07](07-argocd-sync.md) |
| 404, 503, or answers cut in the middle | [08](08-gateway-errors.md) |
| GPU Xid error | [09](09-gpu-xid.md) |
| Metrics or dashboards empty | [10](10-metrics-missing.md) |

## Data and cloud

| Symptom | Playbook |
|---|---|
| Events are waiting, streaming job slow | [11](11-stream-backlog.md) |
| Copied database tables are old | [12](12-cdc-lag.md) |
| BigQuery slow or expensive | [13](13-bigquery-slow-or-expensive.md) |
| Airflow run red, stuck or missing | [14](14-airflow-task.md) |
| Dataform run or assertion failed | [15](15-dataform-failure.md) |
| Access denied, workload identity rejected | [16](16-access-denied.md) |
| Timeouts between private services | [17](17-private-connectivity.md) |
| Terraform drift, lock, surprising plan | [18](18-terraform-state.md) |
| Data contract broken, wrong numbers | [19](19-contract-broken.md) |

## How to work an incident

1. **Protect users first.** Roll back or add capacity before you understand everything.
2. **Collect before you change.** A restart destroys logs. Run `scripts/support-bundle.sh` for Kubernetes or `scripts/data-support-bundle.sh` for data services.
3. **Write a timeline in UTC** while it happens.
4. **One change at a time,** each with an expected result.
5. **Separate facts from guesses.** A cause is confirmed when removing it removes the symptom, or when you can reproduce it.

Write the result with the [template](template.md). See a [worked example](example-queue-backlog.md).

## The assistant

`platformctl triage <evidence folder> "<symptom>"` lets the platform's own model read a bundle and these playbooks. It can only read, it must quote its evidence, and quotes that are not in the files are rejected. It suggests. You decide.
