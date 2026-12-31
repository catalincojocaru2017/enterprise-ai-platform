# Turn on for a real workload:
# gpu_pool = { machine_type = "g2-standard-8",  accelerator = "nvidia-l4" }          # small models, time-slicing
# gpu_pool = { machine_type = "a2-ultragpu-1g", accelerator = "nvidia-a100-80gb" }   # 7B models, MIG
gpu_pool = null
