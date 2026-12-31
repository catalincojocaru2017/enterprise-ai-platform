# ADR 0010: which service moves which data

**Status:** accepted, December 2026

| Data | Service | Why | What we gave up |
|---|---|---|---|
| Ticket events | Pub/Sub, Dataflow, BigQuery | Checks each event, sends bad ones aside with a reason | A direct BigQuery subscription is cheaper and has no code. Take it when no logic is needed |
| Database tables | Datastream | No code, no load on the application | A daily export is simpler, and a day old |
| Partner files | Cloud Storage, Airflow | A file, once a day | An event-driven load reacts faster |
| SQL steps | Dataform | Tests, dependencies and docs next to the SQL | dbt has a larger community |
| Order and time | Airflow | Waits for files, starts Dataform, the model and the checks in order | It costs money around the clock. If only SQL runs, Dataform's own schedule is enough |

**Rule for ownership.** Terraform owns datasets, permissions and raw tables. Dataform owns every table after raw. Nothing has two owners, so nothing is changed back and forth.

**Rule for repeats.** Every step can run twice with the same result. The pipeline drops repeats for ten minutes, staging removes the rest by event id.
