# 13 BigQuery is slow, or suddenly expensive

**What it means.** On-demand price depends on bytes read. Speed depends on slots. They are two different problems: decide which one you have.

## Collect evidence first

```bash
bq query --location=europe-west4 --use_legacy_sql=false '
SELECT user_email, job_id, ROUND(total_bytes_billed/POW(1024,4),3) AS tib, total_slot_ms/1000 AS slot_seconds,
       TIMESTAMP_DIFF(start_time, creation_time, SECOND) AS waited, TIMESTAMP_DIFF(end_time, start_time, SECOND) AS ran
FROM `region-europe-west4`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
WHERE creation_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY) ORDER BY total_bytes_billed DESC LIMIT 20'
bq show --format=prettyjson -j <job_id> | jq '.statistics.query.queryPlan[] | {name, recordsRead, recordsWritten, waitMsAvg, computeMsAvg, computeMsMax}'
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| One query reads the whole table | No partition filter, or a function around the partition column | Filter on the plain column. Set `require_partition_filter` |
| `SELECT *` on a wide table | Columns are read and paid for even when unused | Name the columns. `LIMIT` does not make it cheaper |
| `computeMsMax` far above `computeMsAvg` in a join | One value holds most rows | Aggregate before the join, or treat that value apart |
| `waited` is high for everybody | Slots are used up | Move batch jobs in time, or reserve capacity |
| A stage writes far more rows than it reads | A join multiplies rows | The key is not unique. Add a uniqueness assertion |
| Same query, many times an hour | A dashboard reads raw data | Give it a small table, or a materialized view |

**Stop the bleeding:** set a custom daily quota for query usage, and `maximum_bytes_billed` on service queries. A query that goes over fails instead of costing money.

**Prevent it:** a dry run in the pull request shows bytes before anybody pays: `bq query --dry_run`.
