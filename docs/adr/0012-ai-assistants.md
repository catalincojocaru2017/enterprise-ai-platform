# ADR 0012: where AI helps, and where it may not act

**Status:** accepted, December 2026

| Use | Allowed to | Not allowed to | What checks it |
|---|---|---|---|
| Coding agent in the repository | Write code, tests, docs in a branch | Apply, push to `main`, see credentials | CI, plan check, a person |
| Ticket labels in the pipeline | Choose one word from five | See text that was not redacted, write anything else | JSON schema, 20% limit, quality scan |
| `platformctl triage` | Read an evidence folder and the playbooks | Run a command, reach the network | Quotes compared with the files, 15 steps at most |

**Decision.** Limits live in code, not in the prompt. A prompt is a wish: text inside a log or a ticket can talk a model out of it.

**We measure it.** Keep ten old incidents as test cases: evidence folder plus the known cause. Before you change model or prompt, count how many it finds and how many it answers wrongly with confidence. Silence is better than a confident mistake.

**Consequences.** The assistant runs on the platform's own model, so evidence never leaves the company. A 7B model is weaker than the best hosted ones. The endpoint is a setting.
