# Sizing worksheet, with a worked example

The customer in this example is invented.

## Inputs

| Input | Value | Source |
|---|---|---|
| Users, and share active in the peak hour | 3,000 and 20% | Customer |
| Requests per active user in the peak hour | 10 | Assumption A1 |
| Peak factor inside that hour | 3 | Assumption A2 |
| Input and output tokens | 1,500 and 300 | Sample of 50 questions |
| Targets | First token under 2 s, p95 | Customer |

Peak rate: 3,000 x 0.20 x 10 / 3,600 x 3 = **5 requests per second**.

## Options

Calculated with `tools/sizing.py`, Qwen2.5-7B, one A100 80 GB per replica at $4.775 per hour, 730 hours per month. Throughput is an example value until the proof of concept measures it.

| | Pilot | Production | Production, 24x7 on two sites |
|---|---|---|---|
| Active replicas + spare | 1 + 0 | 3 + 1 | 2 x (3 + 1) |
| GPUs | 1 | 4 | 8 |
| GPU cost per month | $3,486 | $13,943 | $27,886 |
| Survives losing a GPU node | No | Yes | Yes, and a site |
| Rolling engine upgrade | With downtime | With reduced spare | Site by site |

Add platform nodes, storage, network, support and people. For on-premises, replace the hourly price with purchase cost / 36 months + power, space and support.

## What moves the price

1. **A smaller or quantized model.** Test quality on the customer's own questions.
2. **Shorter prompts.** Better retrieval cuts both cost and delay.
3. **Prefix caching.** Put the shared system prompt first and keep it identical.
4. **Reserved capacity** for the base load. Spot only for batch work.

## Assumptions and exclusions

- A1, A2: from the customer's own estimate. Recheck after two weeks of pilot traffic.
- A3: throughput per replica. To be measured in week 1 of the proof of concept, on the real model and GPU.
- Not included: model fine-tuning, application development, network changes, GPU delivery time.

## Proof of concept: pass or fail

| Test | Pass |
|---|---|
| First token, p95, at the agreed peak | Under 2 s |
| Errors during a 1-hour run at peak | Under 0.5% |
| Lose one GPU node at peak | Recovers without manual action |
| Upgrade the engine and roll back | Under 30 minutes each, no failed requests on rollback |
| Answers on the customer's 50 questions | Accepted by their reviewer |
