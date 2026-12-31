# 03 KV cache nearly full, or preemptions

**What it means.** Every running request keeps its tokens in GPU memory. When space runs out, vLLM evicts a request and computes it again later. Users see stuttering answers.

## Collect evidence first

```bash
# PromQL: vllm:kv_cache_usage_perc    increase(vllm:num_preemptions_total[10m])    vllm:num_requests_running
kubectl -n llm logs deploy/chat-predictor | grep -iE "preempt|KV cache size|Maximum concurrency"
kubectl -n llm get isvc chat -o jsonpath='{.spec.predictor.model.args}'
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| Cache near 100%, many running requests | Too many requests at once | Lower `--max-num-seqs`. A short queue is better than recomputing |
| Cache near 100%, few running requests | Very long prompts or answers | Lower `--max-model-len`, limit `max_tokens` |
| The log shows a small KV cache at start | Low `--gpu-memory-utilization`, or a neighbour on the same GPU | Raise it to 0.90 on a GPU you own. Not on a time-sliced one |
| Started after a model change | Larger weights leave less room | Run `tools/sizing.py` again. Use a quantized model or a bigger GPU |

**Fixed when:** preemptions stay at zero through a peak.

**Prevent it:** run the sizing tool for every model change. Cache use of 80% at peak with zero preemptions is healthy, not a problem.
