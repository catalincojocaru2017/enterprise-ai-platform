# Security on Google Cloud

Three rules: no stored keys, one identity per job, no public addresses.

## How a person or a pipeline gets in

```mermaid
flowchart LR
  PR[Pull request] -->|OIDC token, environment dev-plan| P[terraform-plan: reads]
  M[Merge + approval] -->|OIDC token, environment dev| A[terraform-apply: changes]
  P --> G[(Google Cloud)]
  A --> G
  K[Pod external-secrets] -->|Kubernetes identity| S[(Secret Manager)]
```

GitHub signs a token for each job. Google checks the **numeric** repository id and the environment name, then gives a short-lived credential. The numeric id matters: a deleted name can be registered again by a stranger, an id cannot.

**The apply account is powerful, and not all-powerful.** It may grant only seven listed roles. It cannot make itself Owner. Widening the list means changing `0-bootstrap`, which only a person can apply.

## Who may do what

| Identity | Runs | May |
|---|---|---|
| `dataflow-worker` | Streaming workers | Read one subscription, write `raw_events`, use the work bucket |
| `dataform-runner` | SQL | Read raw, write staging and products |
| `airflow-worker` | Orchestration | Read landing files, write `raw_files` and `enriched`, start Dataform and quality scans, read one secret |
| `gke-nodes` | Nodes, not pods | Write logs and metrics, pull images |
| `external-secrets` | One pod | Read two secrets |
| `datastream` | Database user | Read two tables and the change log |

Grants sit on datasets, buckets, secrets and subscriptions. Only what Google offers no other way sits on the project.

## The network

| From | To | How |
|---|---|---|
| Any private machine | Google APIs | Private DNS zone to `private.googleapis.com`. No internet |
| Datastream | Cloud SQL | Private Service Connect, both directions named and accepted |
| Airflow | Model gateway | Internal load balancer in the same network |
| Dataflow workers | Each other | One firewall rule that names their service account, ports 12345 and 12346 |
| Everything | Inbound from the internet | Denied and logged |
| kubectl | GKE | A DNS name behind IAM. The control plane has no IP address |
| Private machines | Package sources, model weights | Cloud NAT, outbound only |

## Secrets

Terraform creates the empty secret. A person or a rotation job adds the value. No value is in code, in state or in a log. The database password is created by Terraform as an **ephemeral** value: it is written once and never stored in state.

## Personal data

- Lives only in `raw_support`, and in cut-down form in `staging`. Both carry the label `pii = true`.
- Message text is redacted in staging, before the language model or anyone else sees it. Patterns catch emails and long numbers. They do **not** catch names in a sentence, so staging stays closed too.
- A product cannot publish a column marked `personal`: Terraform and CI both refuse.

## Reporting a problem

Do not put the details in a public issue. Use **Report a vulnerability** on the repository's Security tab. If the button is not there, open an issue that only asks for a private contact.

## Known gaps

Checked on 31 December 2026 with Checkov, Bandit, zizmor, detect-secrets, pip-audit and the OSV database. These are open on purpose or cannot be fixed yet. Close them before real data or real users.

| Gap | Why it is open | For production |
|---|---|---|
| `orjson` (comes with Apache Beam) has unfixed advisories | No fixed release yet | Upgrade as soon as one exists |
| Airflow 3.3.1: a few advisories are fixed only in 3.3.2 | Google does not offer 3.3.2 yet | Raise `image_version` when it does |
| No customer-managed keys, bucket access logs or Binary Authorization | Cost and an organization | Add where a rule demands it |
| Database hostname and duration logging are off | Slow and noisy | Turn on if your auditor asks |
| pgAudit is off | Needs the extension and a decision on what to audit | Turn on for regulated data |
| AKS keeps the local admin account; Key Vault has no purge protection or private endpoint | The lab is deleted after each session | Entra ID only, purge protection, private endpoint |
| The vLLM container runs as root, without extra capabilities | The upstream image expects it | Build a non-root image and enforce `restricted` |
| The Dataflow launcher image sets no user | Follows Google's base image | Test a non-root user |

## Not covered here

VPC Service Controls, organization policies, customer-managed keys and SIEM export need an organization, which a lab account does not have. For a regulated customer, add them in this order: organization policies (no keys, no public buckets), VPC Service Controls around BigQuery and Storage, then your own keys where a rule demands it.
