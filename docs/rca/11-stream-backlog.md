# 11 Events are waiting: Pub/Sub and Dataflow

**What it means.** Events arrive faster than Dataflow writes them. Nothing is lost yet: the topic keeps seven days.

## Collect evidence first

```bash
gcloud dataflow jobs list --region europe-west4 --created-after=-P2D
gcloud pubsub subscriptions describe ticket-events-dataflow
gcloud logging read 'resource.type="dataflow_step" AND severity>=ERROR' --freshness=2h --limit=20 --format='value(timestamp,jsonPayload.message)'
bq query --use_legacy_sql=false 'SELECT reason, COUNT(*) AS n FROM raw_events.ticket_events_rejected WHERE rejected_at > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY) GROUP BY 1 ORDER BY 2 DESC'
```

In the Dataflow page, look at **data freshness**, **system latency** and the number of workers.

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| No job is running | It was cancelled, or a new version did not start | Set the last good template path in `2-data.tfvars` and apply |
| Workers at the maximum, CPU high | Too little capacity | Raise `max_workers`. Check the regional CPU quota first |
| One worker busy, others idle | One key gets most events | Find the key. Spread it, or handle it apart |
| The same error again and again | An event that crashes the code is retried forever | Reject it in `parse()` and add a test with this event |
| `PERMISSION_DENIED` on BigQuery or Pub/Sub | A grant of the worker account is gone | [Playbook 16](16-access-denied.md) |
| Workers do not start, `ZONE_RESOURCE_POOL_EXHAUSTED` | No machines of this type in the zone | Wait, or use another machine type |
| Many rows in the rejected table | A producer changed its format | Talk to the producer, then replay |

**Fixed when:** the oldest unread event is younger than a minute, and the number of events per hour in BigQuery looks normal again.

**Prevent it:** alert on the age of the oldest event, not on the number of events. A thousand events can be one second of work.
