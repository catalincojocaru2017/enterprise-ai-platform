# Discovery questions

Ask these before you name a GPU. An unanswered question becomes a written assumption in the proposal.

## Workload

| Question | Why it matters | Default if unknown |
|---|---|---|
| Which use cases, and which one goes first? | One clear first workload beats five vague ones | Internal chat with documents |
| Requests in the busiest minute? | Drives the replica count | Active users x requests per hour / 3,600 x 3 |
| Input tokens, with retrieved documents? | Memory and first-token delay | 2,000 |
| Output tokens? | Throughput | 300 |
| Acceptable wait for the first token, and for the whole answer? | The latency target used in measurements | 2 s and 15 s at p95 |
| Which model and license? Is a smaller one good enough? | Often the largest saving | 7-8B, evaluated on their own examples |

## Platform

| Question | Why it matters |
|---|---|
| Cloud, on-premises or isolated? Who carries files across the gap, how often? | Decides the bundle process and the patch rhythm |
| Which Kubernetes, which version, who upgrades it? | KServe 0.21 needs 1.32 or newer |
| Which GPUs exist already? Who else uses them? | MIG and quotas |
| Which registry, vault, identity provider and monitoring must we use? | Replace our component, do not add a second one |
| Do they have an internal CA, DNS zone and proxy? | The most common cause of a failed first install day |

## Operations and risk

| Question | Why it matters |
|---|---|
| Availability target, and is it 24x7? | Spares, on-call, second site |
| May prompts be logged? Where may data live? | Tracing setup, region |
| Who approves changes, and when is the maintenance window? | Upgrade plan |
| Who takes the first call, and who takes the third? | Handover and L3 scope |

## Warning signs

- "We need H100s" before any workload numbers.
- "It must be fully isolated" together with "it updates itself nightly".
- Nobody can name the owner after go-live.
