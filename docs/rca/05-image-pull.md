# 05 ImagePullBackOff

**What it means.** The node cannot get the image. At an isolated site, first ask: is the image in Harbor, and does the node ask Harbor?

## Collect evidence first

```bash
kubectl get events -A --field-selector reason=Failed --sort-by=.lastTimestamp | tail
# On the node:
sudo /var/lib/rancher/rke2/bin/crictl --runtime-endpoint unix:///run/k3s/containerd/containerd.sock pull <image>
sudo tail -50 /var/lib/rancher/rke2/agent/containerd/containerd.log
sudo cat /etc/rancher/rke2/registries.yaml
curl -sS --cacert /etc/rancher/rke2/harbor-ca.crt https://harbor.lab.internal/v2/_catalog | head -c 400
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| `not found`, other images work | The image is missing from the bundle | Add it to `airgap/extra-images.txt`, rebuild, load |
| The error names a public address | The mirror does not cover this registry, or the node was not restarted after the change | Add it to `registries.yaml`, restart `rke2-agent` |
| `x509: certificate signed by unknown authority` | Harbor's CA is missing on this node | Copy the CA, restart |
| `401` or `403` from Harbor | The project is private, or the robot account expired | Make it public inside the site, or renew the account |
| `403` from `gcr.io/istio-release` or `registry.istio.io/release` | Istio's old registries closed on 16 December 2026 | Use `docker.io/istio` and `blob.istio.io`, or your mirror |
| `429 Too Many Requests` from Docker Hub | Anonymous pull limit | Mirror, or a pull secret |
| Only the driver pod fails: `driver:595-<kernel>-...` not found | A kernel update without a matching driver image | Add that tag, or boot the previous kernel |

**Fixed when:** a new pod starts on a node that never had the image.

**Prevent it:** generate the image list from rendered charts in CI, and pull every image once on a clean node before you change production.
