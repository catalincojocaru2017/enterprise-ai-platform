# 14 An Airflow run is red, stuck, or did not start

**What it means.** Airflow starts work elsewhere. So first find out: did Airflow fail, or the service it called?

## Collect evidence first

```bash
gcloud composer environments describe platform --location europe-west4 --format='value(state,config.softwareConfig.imageVersion)'
gcloud composer environments run platform --location europe-west4 dags list-import-errors
gcloud composer environments run platform --location europe-west4 dags list-runs -- support_insights
```

Then open the log of the **first** red task, not the last one.

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| DAG missing in the page | Import error, or the file is not in the bucket | Read the import error. Run the `data-release` workflow |
| `wait_for_products` waits | The partner file is late, or its name is wrong | List the bucket. Call the partner. Do not copy yesterday's file |
| `load_products` fails | The file has other columns | Keep the file as evidence, ask for a correct one |
| `build_staging` or `build_product` fails | SQL error or failed assertion | [Playbook 15](15-dataform-failure.md) |
| `label_topics` fails with `answers were unusable` | The model or its prompt changed | Go back to the last good model. Tickets keep an empty topic until then |
| `check_...` fails | The data breaks the contract | [Playbook 19](19-contract-broken.md) |
| Tasks stay queued | Workers busy, or `max_active_runs` reached | Look for an older run that never ended |
| Everything is slow after an upgrade | A provider package changed | Compare image versions. A new environment next to the old one is the safe way back |

**Run it again:** clear the failed task and those after it. Every task in this DAG can run twice with the same result. That was designed, not luck.

**Prevent it:** CI loads every DAG before it reaches the bucket.
