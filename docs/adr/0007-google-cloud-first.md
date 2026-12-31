# ADR 0007: Google Cloud first, Kubernetes everywhere

**Status:** accepted, December 2026. Replaces the first version, which started on AKS.

**Context.** The platform now has two halves: data (BigQuery, Dataflow, Airflow) and models (vLLM on Kubernetes). The data half depends on managed services of one cloud. The model half does not.

**Decision.** Google Cloud is the main environment. The Kubernetes layer stays portable: the same Argo CD applications run on GKE, AKS and RKE2, and only small value files differ.

**Consequences.**
- What differs per cloud is visible in one place: `values-gke.yaml`, `values-aks.yaml`, `values-rke2.yaml`.
- The data half is **not** portable, and we say so. Moving it to Azure means rebuilding it, not changing a setting.
- GKE's managed Prometheus and gateway are switched off, so one set of dashboards and playbooks works everywhere. The price is that we run them ourselves.

**Look at it again when** all customers are on one cloud. Then the managed versions are less work.
