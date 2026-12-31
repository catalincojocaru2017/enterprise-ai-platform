# 09 GPU Xid error

**What it means.** The NVIDIA driver reports a numbered error. Some mean a bug in the program, others mean broken hardware. Look the number up before you replace anything.

## Collect evidence first

```bash
kubectl -n gpu-operator exec ds/nvidia-driver-daemonset -- nvidia-smi -q | grep -iE "Xid|ECC|Retired|Remapped|Temp" | head -40
kubectl debug node/<node> -it --image=docker.io/library/busybox:1.37.0 -- chroot /host dmesg -T | grep -i xid
kubectl -n llm get pods -o wide | grep <node>
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| 13 or 31 | Usually the program: illegal memory access | Look at the pod's log and at the last engine change. The same pod on another GPU gives the same Xid |
| 48, 94, 95, 63, 64 | Memory errors (ECC), or page remapping | Drain the node, reset the GPU or reboot. If it returns, replace the card or the VM |
| 74 | NVLink | Reset. If it returns, hardware support |
| 79, fallen off the bus | Power, heat, PCIe or a dead card | Drain at once, power cycle, hardware support |
| 119 or 120 | GPU firmware (GSP) timeout | Reboot, then check the driver version against known issues |

**Fixed when:** the GPU passes `dcgmi diag -r 2` and runs the smoke test, and the node is back in service.

**Prevent it:** keep a spare. Record every Xid with the GPU serial number: one card that fails twice should go. NVIDIA's Xid catalogue is the authority, this table is a start.
