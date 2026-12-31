# Skills map

Which part of the project trains which requirement, what you can show, and what you will be asked.

> **Be honest about this.** A lab shows that you understand and can build something. It is not years of owning production. Say "in my reference project I built and broke this", and connect it to real work where you have it. Fill the evidence column with your own results, not with this text.

## Main requirements

| Requirement | Code | Labs | Evidence to keep |
|---|---|---|---|
| **Terraform:** modules, state, lifecycle | `infra/gcp/modules` (11), `infra/gcp/stacks` (4), [state runbook](runbooks/terraform-state.md) | 2, 5, 7 | A `moved` plan with 0 to destroy, a restored state |
| **CI/CD:** workflows, tests, release controls | `.github/workflows`, [ADR 0009](adr/0009-keyless-delivery.md) | 4, 5, 11 | A blocked pull request, an approved release, a drift issue |
| **GCP infrastructure and security:** projects, IAM, networks, secrets | [Security guide](security.md), modules `network`, `github-identity`, `service-account` | 5, 6, 10 | Three refusals you caused and explained |
| **Software engineering:** Python, scripting, tooling | `platformctl`, `tests`, `scripts` | 3, 4, 28 | Test run, one feature you added yourself |
| **BigQuery, Cloud Storage** | module `data-lake`, [playbook 13](rca/13-bigquery-slow-or-expensive.md) | 8 | Bytes before and after your fix |
| **Pub/Sub, Dataflow** | `data/streaming`, module `stream-ingest` | 9 | Replay with no lost and no doubled event |
| **Datastream** | module `cdc-postgres` | 10 | Seconds from a database change to BigQuery |
| **Dataform** | `data/dataform`, `tests/test_sql.py` | 11 | A failed assertion and what you did |
| **Cloud Composer** (now Managed Service for Apache Airflow) | `data/airflow` | 12 | A red run, and the clean second run |
| **Knowledge Catalog** (was Dataplex) | module `data-product` | 13 | The product page with quality results |
| **Finding service-level problems** | [Playbooks 11 to 19](rca/README.md) | 14, 30 | A finished RCA |
| **Principal level:** decisions, leadership, enablement | [ADRs](adr/), [vision](principal/vision.md), [golden path](principal/golden-path.md), [enablement](principal/enablement.md) | 30 | Your own RFC, a review with another person |

## Bonus points

| Requirement | Code | Labs | Evidence |
|---|---|---|---|
| **Azure next to GCP** | `infra/aks`, `values-aks.yaml`, [ADR 0007](adr/0007-google-cloud-first.md) | 29 | The same model answering on both clouds |
| **Kubernetes and Helm** | `charts`, `gitops`, `platform` | 15 to 27 | Canary, upgrade and rollback with times |
| **AI-assisted engineering** | `platformctl triage`, `AGENTS.md`, [ADR 0012](adr/0012-ai-assistants.md) | 28 | How often the assistant was right on known incidents |
| **Data products, mesh, governance** | `data-products`, [ADR 0011](adr/0011-contracts-and-domains.md) | 3, 13 | A breaking change that was stopped |

## Questions to prepare

**Terraform.** How do you split state, and what goes wrong if you do not? A colleague renamed a resource and the plan wants to delete a database: what now? When do you *not* write a module?

**Delivery.** How does GitHub reach the cloud without a key? Who could apply to prod, exactly? Why plan twice?

**Google Cloud.** Draw the path of a packet from Datastream to Cloud SQL. What is the difference between a role on the project and a role on the dataset? What does `actAs` protect?

**Data.** Exactly once: where is it true here, and where not? A report shows doubled numbers since 08:00: your first three steps? When would you not use Dataflow? A partition filter is there and the query is still expensive: why?

**Models.** What limits the number of users per GPU? Why scale on the queue and not on GPU use?

**Leadership.** Tell me about a decision you would make differently today. A team refuses to use the platform: what do you do? How do you prove that a platform is worth its cost?

## What this project does not show

Running it for a year, a real on-call rota, budgets and people, organization-level policies, and petabytes. If you have done these elsewhere, tell that story next to this one.
