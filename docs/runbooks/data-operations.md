# Data operations

## Morning check

```bash
gcloud dataflow jobs list --region europe-west4 --status=active
gcloud datastream streams list --location europe-west4
gcloud composer environments run platform --location europe-west4 dags list-runs -- support_insights
bq query --use_legacy_sql=false 'SELECT MAX(refreshed_at) AS built, COUNT(*) AS tickets FROM dp_support_insights.ticket_facts'
```

## Release a new version of the streaming job

1. Merge the code. The `data-release` workflow builds a template named after the commit.
2. Put its path into `2-data.tfvars` in a pull request. The plan shows one job to replace. That is the release and its record.
3. The old job **drains**: it finishes what it read. The new one starts. Events wait in Pub/Sub in between, so nothing is lost.
4. Compare events per minute before and after, and look at the rejected table.

**Roll back:** put the previous path back. Templates are never overwritten.

## Replay events after a bad release

The topic keeps seven days. Dataflow must not run while you move the bookmark.

```bash
# 1. set streaming_template = null and apply: the job drains
gcloud pubsub subscriptions seek ticket-events-dataflow --time=2026-12-30T08:00:00Z
# 2. put the good template back and apply
```

Some events now arrive twice. That is planned: `stg_ticket_events` keeps one row per `event_id`. Look at the staging table, not at the raw one, to check the count.

## Fill in missing days

```bash
gcloud composer environments run platform --location europe-west4 backfill create -- --dag-id support_insights --from-date 2026-12-20 --to-date 2026-12-22 --max-active-runs 1
```

The product is rebuilt completely in every run, so one run for the newest day repairs old rows too. A backfill is only needed when the partner files of those days matter.

## Add a table to the database copy

1. Owner adds it to the publication: `ALTER PUBLICATION datastream ADD TABLE orders;` and grants `SELECT`.
2. Add it to `tables` in the `2-data` stack. Datastream backfills it.
3. Declare it in `data/dataform/definitions/sources/`. Personal columns stop in staging.

## Delete a person's data

1. Delete or anonymize in the source database. Datastream carries it to `raw_support`.
2. Run the DAG. Staging and products are rebuilt without the person.
3. Older copies: BigQuery time travel keeps up to seven days, then seven days of fail-safe. Landing files follow their retention rule. Write these dates into your answer.

## Pause the lab

In `infra/gcp/envs/dev/2-data.tfvars` set `streaming_template = null`, `cdc = { enabled = false }`, `airflow = { enabled = false }`, and apply. Storage and queries then cost cents.
