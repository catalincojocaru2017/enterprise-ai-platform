# 12 Copied data is old: Datastream

**What it means.** The copy in `raw_support` is behind the database. Reports still run, and they are quietly wrong.

## Collect evidence first

```bash
gcloud datastream streams describe support --location europe-west4 --format='yaml(state,errors,backfillAll)'
gcloud datastream objects list --stream support --location europe-west4
gcloud logging read 'resource.type="datastream.googleapis.com/Stream" AND severity>=WARNING' --freshness=6h --limit=20
bq query --use_legacy_sql=false 'SELECT MAX(datastream_metadata.source_timestamp) AS newest FROM raw_support.public_tickets'
```

On the database, in Cloud SQL Studio:

```sql
SELECT slot_name, active, wal_status, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), confirmed_flush_lsn)) AS behind
FROM pg_replication_slots;
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| State `PAUSED` or `FAILED` | Someone paused it, or a permanent error | Read the error, fix it, resume |
| `wal_status` is `lost` | The stream was away too long and PostgreSQL deleted the log | Create the slot again, then recover the stream and backfill every table |
| Slot not active, nothing in the log | Network path is broken | [Playbook 17](17-private-connectivity.md) |
| Slot is fine, copy is late | A long transaction or a very large update in the source | Find it in `pg_stat_activity`. Agree smaller batches with the owner |
| One table fails, others work | No primary key, or a column type that cannot be copied | Add the key, or leave the table out on purpose |
| Source has rows that the copy never gets | The table is not in the publication | `ALTER PUBLICATION datastream ADD TABLE ...`, then backfill it |

**Never** drop the slot to "clean up" while the stream exists. **Never** leave a slot without a stream: the log fills the database disk.

**Prevent it:** alert on freshness. Keep `max_slot_wal_keep_size` set, so that a dead stream cannot take the source database down with it.
