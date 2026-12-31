# 01 GPU pod stays Pending

**What it means.** The scheduler finds no node with a free GPU resource of the exact name that the pod asks for.

## Collect evidence first

```bash
kubectl -n llm describe pod <pod> | sed -n '/Events/,$p'
kubectl -n llm describe quota gpu
kubectl get nodes -o custom-columns='NODE:.metadata.name,GPU:.status.allocatable.nvidia\.com/gpu,SHARED:.status.allocatable.nvidia\.com/gpu\.shared,MIG:.status.allocatable.nvidia\.com/mig-3g\.40gb'
kubectl -n gpu-operator get pods -o wide
kubectl get nodes -L nvidia.com/mig.config,nvidia.com/mig.config.state,nvidia.com/device-plugin.config
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| `Insufficient nvidia.com/gpu`, and the node shows a number | All GPUs are taken | Free one or add a node. Check priorities |
| `Insufficient`, and the node shows `<none>` or 0 | Device plugin is not running or not ready | Look at the first failing pod in `gpu-operator`: driver, then toolkit, then device plugin |
| Node shows `gpu.shared`, pod asks for `gpu` | The names differ | Use the name the node advertises |
| `mig.config.state=failed` | The GPU was in use during the layout change, or the profile does not exist on this card | Drain the node, set the label again, read the mig-manager log |
| `untolerated taint` | Missing toleration, often the AKS spot taint | Add it to the pod **and** to the GPU Operator's DaemonSets |
| No pod at all, and `exceeded quota` in the ReplicaSet events | Namespace quota | Free quota or raise it on purpose |
| `UnexpectedAdmissionError` | Asked for more than one time-sliced GPU | Ask for 1 |

**Fixed when:** the pod runs and `nvidia-smi` works in it.

**Prevent it:** alert on pods Pending for more than 10 minutes, and run the GPU smoke test after every node change.
