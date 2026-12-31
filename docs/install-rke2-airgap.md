# Install on RKE2 at an isolated site

Three zones: a **connected** machine that builds the bundle, a **registry host** that runs Harbor, and the **cluster nodes**. Nothing at the site reaches the internet.

| Host | Minimum for a lab | Notes |
|---|---|---|
| Connected machine | 100 GB free disk | helm, hauler, python3, git |
| Registry host | 4 vCPU, 8 GB, 200 GB disk | Harbor and an internal Git server |
| Server node | 4 vCPU, 16 GB | Three of them in production |
| GPU node | 8 vCPU, 32 GB, one NVIDIA GPU | Ubuntu 24.04 with a kernel that has a precompiled driver image |

Agree on these names first: `harbor.lab.internal`, `git.lab.internal`, `vault.lab.internal`, `k8s.lab.internal`, `*.ai.lab.internal`. Most failed first days are DNS, certificates or time.

## 1. Build the bundle (connected)

```bash
# On a GPU node, note `uname -r`, then add the exact nvcr.io/nvidia/driver tag to airgap/extra-images.txt
python3 tools/image_list.py --env rke2 > airgap/images.txt && git diff --stat airgap/images.txt
airgap/build-bundle.sh
```

Carry `bundle/` across. Send the SHA-256 of `MANIFEST.sha256` by a different route, so a swapped bundle is noticed. Scan it as your policy requires.

## 2. Load the registry (isolated)

In Harbor, create two public projects, `mirror` and `charts`, and a robot account that may push to them.

```bash
hauler login harbor.lab.internal
helm registry login harbor.lab.internal
airgap/load-bundle.sh bundle
```

Push the repository to the internal Git server: `git clone bundle/repo.bundle enterprise-ai-platform`, then add the remote and push.

## 3. Cluster

On every node, copy `infra/rke2/registries.yaml` and the Harbor CA certificate to `/etc/rancher/rke2/`, and `infra/rke2/config.yaml` to the first server.

```bash
mkdir -p /root/rke2-artifacts && cp bundle/rke2/* /root/rke2-artifacts/
INSTALL_RKE2_ARTIFACT_PATH=/root/rke2-artifacts sh /root/rke2-artifacts/install.sh    # agents: add INSTALL_RKE2_TYPE=agent
systemctl enable --now rke2-server
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml PATH=$PATH:/var/lib/rancher/rke2/bin
kubectl get nodes
```

RKE2 needs a default route even without internet. The `cis` profile also needs an `etcd` user and kernel settings: follow the RKE2 hardening guide first, or the service refuses to start.

**Prove the mirror before you continue:**

```bash
export CONTAINER_RUNTIME_ENDPOINT=unix:///run/k3s/containerd/containerd.sock
/var/lib/rancher/rke2/bin/crictl pull docker.io/library/busybox:1.37.0
```

## 4. Model weights

Weights are the largest file and need their own route. On the connected side, download the model at a fixed revision and pack it as an OCI image whose files are under `/models`. Push it to `harbor.lab.internal/models/qwen2.5-7b-instruct:1` and set in `workloads/chat-gpu.yaml`:

```yaml
storageUri: oci://harbor.lab.internal/models/qwen2.5-7b-instruct:1
allowInternetEgress: false
```

## 5. Platform

Put `grafana-admin` and `vllm-api-key` into Vault, with the key `password`. Configure Vault's Kubernetes auth role `external-secrets`. Then:

```bash
scripts/preflight.sh rke2
scripts/bootstrap.sh rke2
```

## 6. Accept

- [ ] `kubectl get pods -A` shows no ImagePullBackOff, and the firewall log shows no attempt to reach the internet.
- [ ] The GPU smoke test prints the GPU.
- [ ] The model answers through the gateway.
- [ ] Reboot the GPU node: the model comes back without help.
- [ ] Stop Harbor for 10 minutes: running models keep answering.
- [ ] A test alert reaches the on-call person.
