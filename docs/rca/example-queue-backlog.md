# RCA example: slow answers after a prompt change

> **This is a training example, not a real incident.** The numbers are invented. It shows the level of detail to aim for.

| | |
|---|---|
| Severity | 2: slow, not down |
| Started, detected, mitigated, resolved (UTC) | 09:02, 09:09, 09:31, 11:15 |
| Environment and versions | Production, vLLM 0.35.0, KServe 0.21.0, 3 replicas |

## Summary for the customer
Between 09:02 and 09:31 UTC, answers started slowly, with waits of up to 14 seconds. A change to the assistant's instructions made the system repeat work for each question. We reverted the change, and a test now blocks this kind of change.

## Impact
2,140 of 5,900 requests waited longer than the 2-second target. No request failed. Source: `vllm:time_to_first_token_seconds_bucket`, 09:02 to 09:31.

## Timeline (UTC)
| Time | Event | Source |
|---|---|---|
| 08:58 | New system prompt goes live | Deployment log |
| 09:02 | Prefix cache hit ratio falls from 0.71 to 0.02 | Prometheus |
| 09:05 | Queue passes 10 requests | Prometheus |
| 09:09 | `LLMTimeToFirstTokenHigh` fires | Alertmanager |
| 09:16 | Support bundle collected. Request rate is normal | Ticket |
| 09:24 | Cause suspected: new prompt starts with the current time | Prompt diff |
| 09:31 | Prompt reverted. Queue is empty within two minutes | Prometheus |
| 11:15 | Confirmed by repeating it in the test environment | Load test |

## Root cause
The new prompt began with the current time. vLLM reuses cached work only while the start of the prompt is identical. The time changed every second, so all 1,800 prompt tokens were computed again for each request. Prefill time rose sixfold and requests queued.

## Why it was possible
1. The prompt change was not treated as a release, so no load test ran.
2. No alert watches the prefix cache hit ratio.

## What we ruled out
| Hypothesis | Evidence against it |
|---|---|
| More traffic | Request rate within 4% of the previous day |
| GPU fault | No Xid, temperature normal |
| Engine change | Last vLLM change was 19 days earlier |

## Actions
| Action | Type | Proof it works |
|---|---|---|
| Move the time to the end of the prompt | Prevent | Hit ratio over 0.6 in the load test |
| Load test prompt changes in CI | Prevent | The bad prompt fails the test |
| Alert when the hit ratio halves within 15 minutes | Detect | Fires when the bad prompt is replayed |

## What went well, and where we were lucky
The alert came before the first support ticket. We were lucky that it was a quiet morning: at peak load, requests would have timed out.
