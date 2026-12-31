# 10 Metrics or dashboards are empty

**What it means.** No data is not good news: no alert can fire. Follow the path: pod, monitor, Prometheus target, rule, dashboard.

## Collect evidence first

```bash
kubectl -n llm port-forward deploy/chat-predictor 8080:8080 & sleep 2; curl -s localhost:8080/metrics | grep -c '^vllm:'; kill %1
kubectl -n observability get podmonitors,prometheusrules
kubectl -n observability port-forward svc/kube-prometheus-stack-prometheus 9090 &
curl -s 'localhost:9090/api/v1/targets?state=any' | jq -r '.data.activeTargets[] | [.labels.job,.health,.lastError] | @tsv' | sort | uniq -c
kubectl -n gpu-operator logs ds/nvidia-dcgm-exporter --tail=30
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| The pod has no `vllm:` lines | Wrong port, or metrics are switched off | Check the runtime's arguments |
| No target in Prometheus | The PodMonitor does not match: label, port name or selector | Compare labels. The port must be **named** `http` |
| Target down, timeout | A NetworkPolicy blocks the `observability` namespace | Allow it |
| Target up, the panel is empty | The metric was renamed | Compare names on `/metrics` with the query. dcgm-exporter 4.9 renamed most GPU metrics, vLLM removes deprecated ones |
| GPU metrics without pod names | Time-slicing: DCGM cannot tell sharers apart | Expected. Use vLLM's own metrics |
| Traces missing, metrics fine | Sampling, or the collector is down | Run `labs/telemetrygen.yaml`, read the collector's log |

**Fixed when:** `LLMMetricsMissing` clears and the dashboard shows the last five minutes.

**Prevent it:** keep the `absent()` alert, and compare metric names before each vLLM or GPU Operator upgrade.
