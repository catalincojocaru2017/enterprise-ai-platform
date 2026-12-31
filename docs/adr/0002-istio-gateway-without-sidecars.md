# ADR 0002: Istio as the gateway controller only

**Status:** accepted, December 2026

**Context.** We need TLS, weighted routing, request metrics and traces at the edge. A full service mesh adds a sidecar or a node proxy to every pod.

**Decision.** Run istiod as a Gateway API controller. Inject nothing. Model pods accept traffic only from the gateway and observability namespaces, by NetworkPolicy.

**Consequences.**
- Traffic from gateway to pod is not encrypted. If a customer requires mTLS inside the cluster, enable ambient mode for the `llm` namespace and test streaming again.
- NetworkPolicies do nothing unless the CNI enforces them. AKS uses Cilium here, RKE2 uses Canal. Recent kind versions enforce them too.
