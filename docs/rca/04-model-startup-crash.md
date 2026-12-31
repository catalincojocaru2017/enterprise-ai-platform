# 04 Model pod crashes while starting

**What it means.** Loading has stages: pull the image, fetch the weights, load them into the GPU, reserve the KV cache, answer the health check. The last log line tells you the stage.

## Collect evidence first

```bash
POD=$(kubectl -n llm get pod -l serving.kserve.io/inferenceservice=chat -o jsonpath='{.items[0].metadata.name}')
kubectl -n llm get pod $POD -o jsonpath='{range .status.containerStatuses[*]}{.name}{" exit="}{.lastState.terminated.exitCode}{" "}{.lastState.terminated.reason}{"\n"}{end}'
kubectl -n llm logs $POD -c storage-initializer --tail=50
kubectl -n llm logs $POD -c kserve-container --previous --tail=80
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| `torch.OutOfMemoryError: CUDA out of memory` | Weights do not fit, or another process holds memory | `nvidia-smi` on the node. Smaller or quantized model |
| `No available memory for the cache blocks` | Weights fit, but nothing is left for the KV cache | Raise `--gpu-memory-utilization`, or use a bigger GPU |
| Max sequence length `is larger than the maximum number of tokens that can be stored in KV cache` | `max-model-len` is too high for this GPU | Lower `--max-model-len` |
| Exit 137, `OOMKilled` | **Container** memory, not GPU memory | Raise the memory limit |
| `storage-initializer`: timeout or 401 | No route to the model store, or a missing token | Check `allowInternetEgress`, DNS, token |
| Killed after 20 minutes while still loading | Startup probe limit | Faster storage, or raise `failureThreshold` |
| `Failed to infer device type` or no CUDA device | No GPU in the container | Playbook 01, then the toolkit pod |
| `unrecognized arguments` | A flag was removed in this vLLM version | Read the release notes, fix `args` |

**Fixed when:** the pod is Ready and answers one real request.

**Prevent it:** start every new model in the test environment with production flags, and record how long loading takes.
