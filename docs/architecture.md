# Architecture

One Git repository describes a data platform and a model platform on Google Cloud. The Kubernetes half also runs on AKS and on an isolated RKE2 site.

```mermaid
flowchart LR
  subgraph Sources
    DB[(Support database)]
    EV[Ticket events]
    FI[Partner files]
  end
  DB -->|Datastream| RAW
  EV -->|Pub/Sub, Dataflow| RAW
  FI -->|Cloud Storage, Airflow| RAW
  RAW[(raw)] -->|Dataform| STG[(staging, redacted)] -->|Dataform| PRD[(data product)]
  STG -->|redacted text| LLM[vLLM on GKE] -->|topic| ENR[(enriched)] --> PRD
  PRD --> CAT[Knowledge Catalog: contract, quality, access] --> USE[Consumers]
  AF[Airflow] -. order and time .-> RAW & STG & LLM & PRD & CAT
```

## The story it tells

A support team wants to know why customers write, today and not next month. Tickets are in a database, replies arrive as events, products come as a file. A language model on the company's own GPU gives each ticket a topic, and sees only redacted text. The result is a data product with an owner and a promise.

## Five layers

| Layer | Contains | Tool | Changes |
|---|---|---|---|
| 0 Bootstrap | Project, state bucket, GitHub identity | Terraform, by a person | Rarely |
| 1 Foundation | Network, identities, registry, empty secrets | Terraform, pipeline | Monthly |
| 2 Data | Pub/Sub, Dataflow, Datastream, BigQuery, Dataform, Airflow, products | Terraform, Dataform, Airflow | Weekly |
| 3 Cluster | GKE, node pools | Terraform, pipeline | Monthly |
| 4 In the cluster | Gateway, KServe, GPU Operator, monitoring, models | Argo CD | Daily |

Terraform stops at the door of the cluster. Two tools that manage the same object will fight.

## The path of one ticket

1. A customer writes. The application inserts a row in PostgreSQL.
2. Datastream reads the change log and merges the row into `raw_support`. Target: 15 minutes.
3. A reply becomes an event. Dataflow checks it. Good events go to `raw_events.ticket_events`, bad ones to a second table with the reason.
4. At 05:00 Airflow loads the partner file and starts Dataform. Staging removes repeats, emails and long numbers.
5. Airflow sends each new redacted text to vLLM through the internal gateway. Only five answers are allowed.
6. Dataform builds `ticket_facts`. The quality scan compares it with the contract. A broken promise turns the run red.

## The path of one model request

```mermaid
flowchart LR
  U[Client or Airflow] -->|HTTPS| G[Istio gateway]
  subgraph Cluster
    G -->|weighted| S[vLLM stable]
    G -->|canary share| C[vLLM canary]
    K[KServe] -.creates.-> S & C
    O[GPU Operator] -.driver, device plugin, MIG.-> N[(GPU node)]
    S --- N
    P[Prometheus] -->|queue depth| D[KEDA] -->|replicas| S
    S -->|traces| T[OTel Collector, Tempo]
  end
  V[(Secret Manager, Key Vault or Vault)] -->|External Secrets| Cluster
  R[(Git)] --> A[Argo CD] -.-> Cluster
  H[(Harbor mirror)] -.isolated site.-> Cluster
```

1. The Istio gateway ends TLS. An HTTPRoute, written by KServe, picks the stable or canary Service by weight.
2. vLLM checks the key and queues the request. **Prefill** reads the whole prompt and produces the first token. **Decode** then produces one token at a time.
3. Every running request keeps its tokens in the **KV cache** in GPU memory. When the cache is full, new requests wait.
4. Tokens stream back. vLLM updates its metrics and sends a trace without the prompt text.

## What differs per environment

| | Laptop (kind) | GKE | AKS | Isolated RKE2 |
|---|---|---|---|---|
| Data half | SQL and pipeline tests only | Full | Not included | Not included |
| Cluster made by | `kind` | Terraform | Terraform | RKE2 installer |
| Secrets | A namespace | Secret Manager | Key Vault | HashiCorp Vault |
| Images | Internet | Internet through NAT | Internet | Harbor mirror |
| GPU driver | None | Google's installer | GPU Operator | GPU Operator |

## Install order inside the cluster

Argo CD waits for each wave to be healthy before it starts the next.

| Wave | What | Why here |
|---|---|---|
| 0 | Gateway API CRDs, cert-manager, External Secrets | Everything else uses their types |
| 1 | Namespaces, quotas, secret store, Istio CRDs | Tenants exist before workloads |
| 2 | istiod, Prometheus stack | Later charts create monitors |
| 3 | KEDA, Tempo, OTel Collector, GPU Operator, KServe CRDs | Independent of each other |
| 4 | KServe | Needs cert-manager, Gateway API and its CRDs |
| 5 | Gateway, runtimes, alerts, dashboards | Uses all of the above |
| 10 | Models | Last in, first out |

## How each part fails

| Part | Owns | Fails as | Playbook |
|---|---|---|---|
| Datastream | Copy of the database | Old data, no error | [12](rca/12-cdc-lag.md) |
| Dataflow | Checked events | Events wait | [11](rca/11-stream-backlog.md) |
| Dataform | Tables after raw | Red run, failed assertion | [15](rca/15-dataform-failure.md) |
| Airflow | Order and time | Red or missing run | [14](rca/14-airflow-task.md) |
| Data product | The promise | Failed quality scan | [19](rca/19-contract-broken.md) |
| Argo CD | Cluster equals Git | OutOfSync, Degraded | [07](rca/07-argocd-sync.md) |
| Istio, Gateway API | TLS, routing, weights | 404, 503, cut streams | [08](rca/08-gateway-errors.md) |
| vLLM | Batching, KV cache | Slow first token, out of memory | [02](rca/02-ttft-breach.md) |
| GPU Operator | GPU as a resource | `Insufficient nvidia.com/gpu` | [01](rca/01-gpu-pod-pending.md) |
| Monitoring | Evidence | Silence, which has its own alert | [10](rca/10-metrics-missing.md) |

## What this design does not include

Model training, multi-node inference, a user-facing token quota, failover between regions, organization policies and VPC Service Controls. The [security guide](security.md) says in which order to add the last two.
