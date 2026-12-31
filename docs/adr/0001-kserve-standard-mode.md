# ADR 0001: KServe in Standard mode, with its own canary

**Status:** accepted, December 2026

**Context.** KServe can run on Knative or on plain Deployments (Standard mode). Knative adds scale-to-zero, but also its own networking layer and a queue-proxy in the path of every streamed token. Until KServe 0.20, canary releases needed Knative.

**Decision.** Use Standard mode with the Gateway API. Use the `spec.canary` list for weighted rollouts.

**Consequences.**
- One Deployment per model version: easy to inspect with everyday `kubectl` skills.
- A canary needs a free GPU while it runs. Sizing must include it.
- No scale-to-zero for HTTP traffic. A GPU endpoint costs money while idle, so the `GPUIdle` alert matters.
- KServe's default route timeout is 60 seconds. We set 600, because a long answer can stream for minutes.
