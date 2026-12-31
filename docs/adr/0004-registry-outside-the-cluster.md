# ADR 0004: Harbor runs outside the cluster it feeds

**Status:** accepted, December 2026

**Context.** At an isolated site every image comes from Harbor. If Harbor runs in the same cluster, a cold start is a deadlock: nodes need Harbor to pull images, and Harbor needs nodes to run.

**Decision.** Production sites run Harbor on its own host, with its own backup. The `platform/harbor` values are for the laptop lab only. containerd on each node rewrites public registry names to Harbor, so manifests stay the same in every environment.

**Consequences.**
- One more machine to patch, back up and monitor.
- Losing Harbor does not stop running pods. It blocks new nodes, reschedules to nodes without the image, and upgrades.
- The mirror also protects connected sites. On 16 December 2026 Istio's old Google-hosted registries were [shut down](https://istio.io/latest/blog/2026/retirement-of-gcp/); a site with its own mirror did not notice.
