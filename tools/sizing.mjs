// The formula from tools/sizing.py for the page's calculator. tests/test_tools.py checks that both agree.
export const MODELS = {
  "qwen2.5-0.5b": { params_b: 0.49, layers: 24, kv_heads: 2, head_dim: 64 },
  "qwen2.5-7b": { params_b: 7.61, layers: 28, kv_heads: 4, head_dim: 128 },
  "llama-3.1-8b": { params_b: 8.03, layers: 32, kv_heads: 8, head_dim: 128 },
  "llama-3.3-70b": { params_b: 70.55, layers: 80, kv_heads: 8, head_dim: 128 },
};
export const GPUS = { "t4": 15, "l4": 22.5, "a10-24": 22.5, "a100-80": 79, "h100-94": 93, "mig-1g.10gb": 9.5, "mig-3g.40gb": 39 };

export function size({ params_b, layers, kv_heads, head_dim, gpu_gib, rps, input_tokens, output_tokens, tps, spares, node_hour }) {
  const GIB = 2 ** 30, r1 = x => Math.round(x * 10) / 10;
  const weights = params_b * 1e9 * 2 / GIB;
  const kv = gpu_gib * 0.9 - 1.5 - weights;
  const perToken = 2 * layers * kv_heads * head_dim * 2;
  const kvTokens = Math.trunc(Math.max(kv, 0) * GIB / perToken);
  const seqs = Math.min(Math.floor(kvTokens / (input_tokens + output_tokens)), 256);
  const out = { weights_gib: r1(weights), kv_cache_gib: r1(kv), requests_per_replica: seqs };
  if (seqs < 1) return { ...out, fits: false, reason: "The model plus one request needs more memory. Use a bigger GPU, several GPUs per replica, or a quantized model." };
  const inFlight = rps * (1 + output_tokens * 0.03);
  const byMemory = Math.ceil(inFlight * 1.3 / seqs);
  const byThroughput = Math.ceil(rps * output_tokens * 1.3 / tps);
  const gpus = Math.max(byMemory, byThroughput, 1) + spares;
  return { ...out, fits: true, limited_by: byThroughput > byMemory ? "throughput" : "memory", gpus, cost_per_month: Math.round(gpus * node_hour * 730) };
}
