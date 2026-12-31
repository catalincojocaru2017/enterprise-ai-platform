# 15 A Dataform run failed

## Collect evidence first

In the Dataform page open **Workflow execution logs**, then the first red action. Note its compiled SQL and the BigQuery job ID.

```bash
bq show --format=prettyjson -j <job_id> | jq .status
npx @dataform/cli@3.4.0 compile data/dataform       # does it still compile here?
bq ls dataform_assertions                           # a failed assertion keeps the bad rows in a view
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| Compilation fails | A missing reference or a typing error reached the main branch | Fix forward, or revert the commit |
| `Not found: Table raw_...` | The source was never loaded, or was renamed | Check Datastream and the file load first |
| `Access Denied` | The runner has no rights on a dataset | [Playbook 16](16-access-denied.md) |
| `iam.serviceAccounts.actAs` | Strict mode: the caller may not use the runner account | Grant `serviceAccountUser` on the runner to the caller |
| Assertion failed | Real data broke a rule | Query the assertion view. Decide with the owner: bad data or wrong rule |
| Works in a workspace, fails in the release | The release is an older commit | Compile the release configuration again |

**Fixed when:** the run is green, and you looked at the numbers. A green run over an empty source is still wrong.

**Prevent it:** `tests/test_sql.py` runs the SQL on ten rows in a second, before any cloud is involved.
