# ADR 0003: choose GPU sharing per node pool

**Status:** accepted, December 2026

| | Whole GPU | MIG | Time-slicing |
|---|---|---|---|
| Memory isolation | Yes | Yes, in hardware | **No** |
| Fault isolation | Yes | Yes | **No**: one crash can hit every sharer |
| Latency | Steady | Steady | Changes with the neighbours |
| GPUs | Any | A100, H100 and newer data-center cards | Any |
| Metrics per container | Yes | Yes, per slice | No |
| Use for | Large or busy models | Several small production models | Development, demos |

**Decision.** Production endpoints get a whole GPU or a MIG slice. Time-slicing is for development pools only and is advertised as `nvidia.com/gpu.shared`, so nobody gets a shared GPU by accident.

**Consequences.** Changing a MIG layout drains the GPU, so layouts belong to node pools and maintenance windows. On AKS, pick one owner: this repository uses the GPU Operator, and does not also set `--gpu-instance-profile`.
