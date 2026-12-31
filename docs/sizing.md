# Sizing guide

Two limits decide how many replicas you need, and the larger one wins.

| Limit | Question | How to know |
|---|---|---|
| Memory | How many requests fit in the KV cache at once? | Arithmetic |
| Throughput | How many tokens per second does one replica make at your latency target? | **Measure it** |

## Memory, step by step

Example: Qwen2.5-7B-Instruct on one A100 80 GB, 1,500 input and 300 output tokens.

1. **Weights:** 7.61 billion parameters x 2 bytes = 14.2 GiB.
2. **KV cache:** 79 GiB x 0.90 - 1.5 GiB overhead - 14.2 GiB = 55.4 GiB.
3. **KV bytes per token:** 2 (key and value) x 28 layers x 4 KV heads x 128 x 2 bytes = 57,344 bytes, or 56 KiB.
4. **Tokens that fit:** 55.4 GiB / 56 KiB = about 1,038,000.
5. **Requests that fit:** 1,038,000 / 1,800 = about 576, more than the `max-num-seqs` limit of 256.

So memory is not the limit here. Throughput is.

## Throughput

At 5 requests per second x 300 output tokens the site must generate 1,500 tokens per second. With 30% headroom that is 1,950. If you **measured** 900 tokens per second per replica, you need 3 replicas, plus 1 spare for node loss and upgrades: 4 GPUs.

```bash
python3 tools/loadgen.py --url https://chat-llm.ai.lab.internal --model chat -c 1,8,32,64 --prompt-words 1100 --max-tokens 300 --insecure
python3 tools/sizing.py --model qwen2.5-7b --gpu a100-80 --rps 5 --input 1500 --output 300 --tps 900 --node-hour 4.775
```

Take the highest concurrency whose p95 latency still meets the target. Its `output_tokens_per_second` is your `--tps`. The value 900 above is an example, not a benchmark.

## Traps

- **Average instead of peak.** Size for the busiest minute. Ask for requests per hour by hour of day.
- **RAG.** Retrieved documents often turn a 200-token question into a 4,000-token prompt.
- **`max-model-len` set to the model's maximum.** One long request can then take a large share of the cache. Set it to what the application needs.
- **Forgetting the canary.** An upgrade needs one free GPU. The spare replica covers it only if you accept less resilience for that hour.
- **GPU utilization.** 100% only means a kernel was always running. Use tokens per second and queue depth.

## Platform nodes

Start with three nodes of 8 vCPU and 32 GiB for the platform services at a production site. This is a planning figure: check it against your own Prometheus after a week. The laptop profile needs about 4 CPUs and 10 GiB for Docker.

## Reference prices

Azure West Europe, pay-as-you-go, US dollars per hour, from the Azure Retail Prices API on 30 December 2026. Spot prices change often, and spot nodes can disappear at any time.

| VM size | GPU | Regular | Spot |
|---|---|---|---|
| Standard_NC4as_T4_v3 | T4 16 GB | 0.658 | 0.354 |
| Standard_NV36ads_A10_v5 | A10 24 GB | 4.16 | 0.845 |
| Standard_NC24ads_A100_v4 | A100 80 GB | 4.775 | 0.970 |
| Standard_NC40ads_H100_v5 | H100 94 GB | 9.08 | 3.313 |
| Standard_D4s_v5 | none, 4 vCPU | 0.23 | |
| Standard_D8s_v5 | none, 8 vCPU | 0.46 | |
