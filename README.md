# Enterprise AI platform: a reference architecture

A data platform and a model platform, built the way a platform team would run them: **Terraform, GitHub Actions and Google Cloud data services** on one side, **vLLM and KServe on Kubernetes** on the other. The Kubernetes half also runs on **AKS** and on an isolated **RKE2** site.

```mermaid
flowchart LR
  S[Database, events, files] -->|Datastream, Dataflow, Airflow| BQ[(BigQuery: raw, staging)]
  BQ -->|redacted text| V[vLLM on GKE] -->|topics| BQ
  BQ -->|Dataform| DP[(Data product with a contract)] --> KC[Knowledge Catalog]
  Git[(Git)] -->|GitHub Actions, no keys| TF[Terraform] --> BQ
  Git --> Argo[Argo CD] --> V
```

## Start here

| You want to | Read |
|---|---|
| Learn it step by step | `index.html`: 30 labs, 12 of them free on a laptop |
| Match it to a job description | [Skills map](docs/skills-map.md) |
| Understand the design | [Architecture](docs/architecture.md), [security](docs/security.md), [decisions](docs/adr/) |
| Lead with it | [Vision](docs/principal/vision.md), [golden path](docs/principal/golden-path.md), [helping other teams](docs/principal/enablement.md), [RFC template](docs/principal/rfc-template.md) |
| Size it and talk to a customer | [Sizing](docs/sizing.md), [discovery questions](docs/presales/discovery.md), [worksheet](docs/presales/proposal-worksheet.md) |
| Install it | [Google Cloud](docs/install-gcp.md), [GKE](docs/install-gke.md), [AKS](docs/install-aks.md), [isolated RKE2](docs/install-rke2-airgap.md) |
| Run it | [Data](docs/runbooks/data-operations.md), [Terraform state](docs/runbooks/terraform-state.md), [Kubernetes](docs/runbooks/daily-operations.md), [upgrade](docs/runbooks/upgrade.md), [rollback](docs/runbooks/rollback.md) |
| Fix it | [19 RCA playbooks](docs/rca/README.md) |

## What is in the box

| Folder | What |
|---|---|
| `infra/gcp` | 11 Terraform modules, 4 stacks, dev and prod settings, tests with a fake cloud |
| `data-products` | Contracts. One file makes a governed product |
| `data` | Streaming pipeline (Beam), SQL (Dataform), orchestration (Airflow), sample data |
| `platformctl` | Python tool: contract checks, Terraform plan check, incident assistant |
| `.github/workflows` | CI, plan and apply with approval, daily drift check, data release |
| `gitops`, `platform`, `charts`, `workloads` | Argo CD applications, KServe, Istio, GPU Operator, monitoring, models |
| `infra/aks`, `infra/rke2`, `airgap` | The same cluster platform on Azure and without internet |

## Status: what has been tested

| Check | Result |
|---|---|
| Terraform modules and stacks: validate, plus tests with a fake cloud | Done |
| Python tests, SQL on sample rows, streaming pipeline on sample events | Done |
| Dataform compiles, the Airflow DAG loads | Done |
| Charts render for kind, GKE, AKS and RKE2 and match the CRD schemas; alert queries parse | Done |
| Pull request checks (`ci.yml`) on GitHub | Done, 31 December 2026: [runs](https://github.com/catalincojocaru2017/enterprise-ai-platform/actions/workflows/ci.yml) |
| Cloud workflows on GitHub: plan and apply, drift check, data release | **Not yet** |
| Any part on a real Google Cloud or Azure account | **Not yet** |
| Laptop labs on a real kind cluster | **Not yet** |
| A model on a real GPU, an isolated RKE2 install | **Not yet** |

Replace "Not yet" with a date and a link to your evidence as you complete the labs.

## Try it without a cloud account

```bash
pip install -r requirements-dev.txt
python3 -m unittest discover -s tests
python3 -m platformctl contract check
python3 data/streaming/ticket_events.py --input data/sample/ticket-events.jsonl --output out/events
scripts/tf-test.sh
```

## License

[Apache 2.0](LICENSE). The Gateway API definitions in `platform/gateway-api-crds` are by The Kubernetes Authors, under the same license. Models, charts and images that the platform downloads keep their own licenses.
