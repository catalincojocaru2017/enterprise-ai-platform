# ADR 0005: pinned versions, one release behind

**Status:** accepted, December 2026

**Decision.** Every chart and image has an exact version in `gitops/platform/components.json` or in values. We take the latest patch of a minor release that has been out for some weeks, not the newest minor. vLLM is pinned at 0.35.0 while 0.36.0 is the upgrade drill.

**Review monthly,** and at once for a security fix. Do not take automatically:
- **External Secrets 3.x**, which removes `v1beta1`. Check `kubectl get externalsecrets -A -o yaml` for old versions first.
- **dcgm-exporter 4.9 and 4.10**, which rename metrics. The recording rules accept both sets of names for the metrics we alert on.
- **vLLM metric removals.** A deprecated metric is hidden one minor release later and removed the next.
