# 02 Slow first token, slow tokens, or a growing queue

**What it means.** Time to first token = time in the queue + prefill. Inter-token latency depends on how many requests run together. Find out which part grew before you act.

## Collect evidence first

```bash
# Grafana, LLM serving: "Queue, prefill and decode time". Or with PromQL:
#   llm:queue_seconds:p95      llm:requests_waiting:sum      llm:kv_cache_usage:max
#   rate(vllm:prompt_tokens_total[5m]) / rate(vllm:request_success_total[5m])     average prompt length
kubectl -n llm get scaledobject,hpa,pods -o wide
kubectl -n llm logs deploy/chat-predictor --tail=100 | grep -iE "preempt|waiting|error"
kubectl -n argocd get applications -o wide      # what changed, and when?
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| Queue time grew, request rate grew | More load than capacity | Add a replica. Then check KEDA's limits |
| Queue time grew, request rate is flat | Requests got longer, or a replica is gone | Compare token rates. Check pods |
| Prefill grew, average prompt is longer | Bigger prompts, often a RAG change | Limit retrieved text. Put the shared prefix first |
| Prefix cache hit ratio dropped | Something at the start of the prompt now changes each time, for example a timestamp | Move changing text to the end |
| Decode grew, running requests are high | Too many requests share the GPU | Lower `--max-num-seqs`, add replicas |
| All parts grew on one pod only | Neighbour on a time-sliced GPU, or a hot GPU | Check the GPU dashboard, move the pod |
| Replicas are at the maximum | Limit reached | Raise the maximum, check quota and free GPUs |

**Fixed when:** p95 is under target for 30 minutes at normal load.

**Prevent it:** load test with real prompt lengths before each release, and alert on the queue, which rises before users complain.
