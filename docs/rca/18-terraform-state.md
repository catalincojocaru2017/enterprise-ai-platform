# 18 Terraform: drift, locks and surprising plans

**What it means.** Code, state and cloud disagree. Find out which one is wrong before you apply anything.

## Collect evidence first

```bash
scripts/tf.sh dev 2-data plan -lock=false -out=/tmp/p.tfplan
scripts/tf.sh dev 2-data show -json /tmp/p.tfplan | jq -r '.resource_changes[] | select(.change.actions != ["no-op"]) | [(.change.actions|join("+")), .address] | @tsv'
gcloud storage ls -a gs://<project>-tfstate/2-data/        # every earlier state is still here
gcloud logging read 'protoPayload.authenticationInfo.principalEmail!~"terraform-apply" AND protoPayload.methodName:("update" OR "patch" OR "delete" OR "Set")' --freshness=1d --limit=20
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| `Error acquiring the state lock` | Another run is active, or one died | Look at the lock's owner and time. `force-unlock` only when you are sure it is dead |
| Plan wants to undo a change you did not make | Someone used the console | Ask them. Put the change into code, or let Terraform undo it |
| Plan replaces a database or dataset | A field that cannot change was changed | Stop. Find the field under `forces replacement`. Usually the code should go back |
| Plan creates what already exists | State lost it, or it was made by hand | `import` block |
| Plan destroys and creates after a rename | Terraform only sees names | `moved` block |
| A provider upgrade changes many fields | New defaults | Upgrade alone, in its own pull request |
| `The plan changed since it was approved` | Something moved between plan and apply | Run the workflow again and read the new plan |

The commands for each repair are in the [state runbook](../runbooks/terraform-state.md).

**Prevent it:** the daily drift check, no write access in the console, and small stacks. A mistake in `2-data` cannot touch the network.
