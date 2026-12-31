# 19 A data product breaks its promise

**What it means.** The quality scan failed, or a consumer says the numbers are wrong. Treat it as an outage: people decide with this data.

## Collect evidence first

```bash
gcloud dataplex datascans jobs list --datascan support-insights-ticket-facts --location europe-west4 --limit 5
gcloud dataplex datascans jobs describe <job> --datascan support-insights-ticket-facts --location europe-west4 --view FULL | grep -B2 -A8 'passed: false'
bq show --schema --format=json dp_support_insights.ticket_facts > /tmp/live.json
python3 -m platformctl contract live support-insights ticket_facts /tmp/live.json
```

## Match the evidence

| Failed rule | Usual cause | Look at |
|---|---|---|
| `fresh` | The run did not finish today | [Playbook 14](14-airflow-task.md) |
| `not-null` on country or customer | A ticket arrived before its customer | Order of the two source tables in Datastream |
| `unique` on the ticket | A join got a second match | Duplicates in the partner file |
| `values` on status or topic | A producer or the model invented a word | Extend the list as a **new major version**, or map it |
| All rules pass, numbers are still wrong | The rule for this mistake does not exist | Write it now |

## Tell the consumers

Within 30 minutes, also when you know nothing yet: which product, since when, which columns, when the next message comes. The owner's address is in the contract.

**Repair:** fix the source, rebuild staging and product, run the scan. BigQuery keeps seven days of history if you need the last good table:

```bash
bq cp 'dp_support_insights.ticket_facts@-86400000' dp_support_insights.ticket_facts_yesterday
```

**Prevent it:** every incident of this kind ends with a new rule in the contract.
