# ADR 0006: secrets stay in a vault, Git holds references

**Status:** accepted, December 2026

**Decision.** Secret Manager on GKE, Azure Key Vault on AKS, HashiCorp Vault at the isolated site, a Kubernetes namespace as a stand-in on a laptop. External Secrets copies values into the cluster. On GKE and AKS it signs in with workload identity, so there is no stored password.

**Consequences.**
- Rotation is two steps: change the vault, then restart pods that read the value as an environment variable.
- vLLM holds one shared API key. It proves the caller may use the endpoint, not who the caller is. Per-user access needs an API gateway or JWT validation at the Istio gateway.
