#!/usr/bin/env python3
"""Size a vLLM deployment: how many GPUs, nodes and dollars for a given workload.

Two limits decide the replica count, and the larger one wins:
  memory      each running request holds its tokens in the KV cache
  throughput  each replica generates a finite number of tokens per second

Memory is arithmetic. Throughput is not: measure it with tools/loadgen.py on the real
model and GPU, then pass --tps. The built-in default is deliberately low.

  python3 tools/sizing.py --model qwen2.5-7b --gpu a100-80 --rps 5 --input 1500 --output 300 --tps 900
"""
import argparse
import json
import math

# params in billions, layers, KV heads and head size come from each model's config.json.
MODELS = {
    "qwen2.5-0.5b": dict(params_b=0.49, layers=24, kv_heads=2, head_dim=64),
    "qwen2.5-7b": dict(params_b=7.61, layers=28, kv_heads=4, head_dim=128),
    "llama-3.1-8b": dict(params_b=8.03, layers=32, kv_heads=8, head_dim=128),
    "llama-3.3-70b": dict(params_b=70.55, layers=80, kv_heads=8, head_dim=128),
}
# Usable memory in GiB, a little under the marketing number.
GPUS = {"t4": 15.0, "l4": 22.5, "a10-24": 22.5, "a100-80": 79.0, "h100-94": 93.0,
        "mig-1g.10gb": 9.5, "mig-3g.40gb": 39.0}
WEIGHT_BYTES = {"fp16": 2.0, "fp8": 1.0, "int4": 0.55}
GIB = 2 ** 30


def kv_bytes_per_token(layers, kv_heads, head_dim, kv_bytes=2):
    """One key and one value vector per layer, for every token of every running request."""
    return 2 * layers * kv_heads * head_dim * kv_bytes


def size(params_b, layers, kv_heads, head_dim, gpu_gib, rps, input_tokens, output_tokens,
         gpus_per_replica=1, weight_bytes=2.0, gpu_util=0.90, overhead_gib=1.5, max_num_seqs=256,
         ttft_s=1.0, itl_s=0.03, tps=500.0, headroom=0.30, spares=1, gpus_per_node=1,
         node_hour=0.0, hours=730):
    weights = params_b * 1e9 * weight_bytes / GIB
    kv_gib = gpus_per_replica * (gpu_gib * gpu_util - overhead_gib) - weights
    per_token = kv_bytes_per_token(layers, kv_heads, head_dim)
    out = {"weights_gib": round(weights, 1), "kv_cache_gib": round(kv_gib, 1), "kv_bytes_per_token": per_token}
    tokens_per_request = input_tokens + output_tokens
    kv_tokens = int(max(kv_gib, 0) * GIB / per_token)
    seqs = min(kv_tokens // tokens_per_request, max_num_seqs)
    out.update(kv_tokens=kv_tokens, requests_per_replica=seqs)
    if seqs < 1:
        out.update(fits=False, reason="Model plus one request does not fit. Use a bigger GPU, more GPUs per "
                                      "replica, or a quantized model.")
        return out
    # Little's law: requests in flight = arrival rate x time each one stays.
    seconds = ttft_s + output_tokens * itl_s
    in_flight = rps * seconds
    by_memory = math.ceil(in_flight * (1 + headroom) / seqs)
    by_throughput = math.ceil(rps * output_tokens * (1 + headroom) / tps)
    active = max(by_memory, by_throughput, 1)
    total = active + spares
    gpus = total * gpus_per_replica
    nodes = math.ceil(gpus / gpus_per_node)
    out.update(fits=True, seconds_per_request=round(seconds, 1), in_flight=round(in_flight, 1),
               replicas_for_memory=by_memory, replicas_for_throughput=by_throughput,
               limited_by="throughput" if by_throughput > by_memory else "memory",
               replicas=total, gpus=gpus, nodes=nodes)
    if node_hour:
        month = nodes * node_hour * hours
        tokens_month = rps * tokens_per_request * hours * 3600
        out.update(cost_per_month=round(month), cost_per_million_tokens_at_peak=round(month / tokens_month * 1e6, 2))
    return out


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--model", choices=MODELS, required=True)
    p.add_argument("--gpu", choices=GPUS, required=True)
    p.add_argument("--weights", choices=WEIGHT_BYTES, default="fp16")
    p.add_argument("--rps", type=float, required=True, help="peak requests per second, not the average")
    p.add_argument("--input", type=int, required=True, help="average input tokens, including RAG context")
    p.add_argument("--output", type=int, required=True, help="average output tokens")
    p.add_argument("--tps", type=float, default=500.0, help="MEASURED output tokens/s per replica at your latency target")
    p.add_argument("--ttft", type=float, default=1.0, help="target seconds to first token")
    p.add_argument("--itl", type=float, default=0.03, help="target seconds between tokens")
    p.add_argument("--gpus-per-replica", type=int, default=1)
    p.add_argument("--gpus-per-node", type=int, default=1)
    p.add_argument("--spares", type=int, default=1, help="extra replicas for node loss and upgrades")
    p.add_argument("--node-hour", type=float, default=0.0, help="price of one GPU node per hour")
    a = p.parse_args(argv)
    r = size(**MODELS[a.model], gpu_gib=GPUS[a.gpu], weight_bytes=WEIGHT_BYTES[a.weights], rps=a.rps,
             input_tokens=a.input, output_tokens=a.output, tps=a.tps, ttft_s=a.ttft, itl_s=a.itl,
             gpus_per_replica=a.gpus_per_replica, gpus_per_node=a.gpus_per_node, spares=a.spares,
             node_hour=a.node_hour)
    print(json.dumps(r, indent=2))
    return 0 if r["fits"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
