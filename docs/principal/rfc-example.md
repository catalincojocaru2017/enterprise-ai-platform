# RFC: replace the nightly database export with change data capture

| | |
|---|---|
| Decision by | Lead of the data platform |
| Status | Accepted. An invented example, to show the length and tone |

## The problem
Support leads look at yesterday's numbers. On the first day of a product recall that was too late. The export also slows the database for 40 minutes each night.

## What must be true at the end
- Tickets are in BigQuery within 15 minutes.
- No nightly load on the database.
- If the copy stops, the source database is not in danger.
- Personal data stays in the closed layer.

## Proposal
Datastream reads the change log of PostgreSQL through a private connection and merges into `raw_support`. Dataform and all products stay as they are.

## Other options
| Option | Better | Worse |
|---|---|---|
| Do nothing | Costs nothing | The problem stays |
| Export every hour | Simple, no new service | 24 times the load, still an hour old |
| Own Debezium on Kubernetes | Works with every target | We run Kafka. Nobody here has done that |

## Risks
| Risk | How we notice | What we do |
|---|---|---|
| Stream stops, log fills the disk | Freshness alert, disk alert | `max_slot_wal_keep_size` limits it; a full backfill follows |
| A schema change breaks SQL | The SQL test, the quality scan | The owner announces changes in the contract |

## Way back
Week 1: the export still runs, switch the view back. Month 6: the export is deleted, so the way back is a new export, about two days of work.

## Cost
A few gigabytes of changes per month at $2 per GiB. No new system to operate.

## Rollout
Two weeks side by side with a daily comparison of row counts. The export ends when they agreed for ten days.
