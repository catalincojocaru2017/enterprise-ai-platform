# 16 Access denied: IAM and workload identity

**What it means.** Four questions, in this order: **who** is calling, **what** did they ask for, **on which resource**, and **what stopped them**?

## Collect evidence first

```bash
gcloud logging read 'protoPayload.status.code=7' --freshness=1h --limit=10 \
  --format='value(timestamp,protoPayload.authenticationInfo.principalEmail,protoPayload.methodName,protoPayload.resourceName)'
gcloud projects get-iam-policy <project> --flatten='bindings[].members' --filter='bindings.members:<account>' --format='table(bindings.role,bindings.condition.title)'
gcloud iam service-accounts get-iam-policy <account>
```

Data access to BigQuery and Secret Manager appears in the log only when data access audit logs are on.

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| The caller is not the account you expected | The job runs as a default account | Set the account in Terraform. Do not grant rights to the default account |
| `actAs` or `serviceAccountUser` in the message | The caller may not attach that account | Grant it on that one account, never on the project |
| GitHub: `The given credential is rejected by the attribute condition` | Another repository, or a pull request from a fork | Expected. Check the numeric repository id |
| GitHub: `Permission 'iam.serviceAccounts.getAccessToken' denied` | The job does not use the right GitHub environment | Add `environment:` to the job |
| `terraform-apply` may not grant a role | The role is not in `grantable_roles` | Discuss it in a pull request to `0-bootstrap`. This is the guard rail, working |
| Pod gets 403 from Secret Manager | Namespace or service account name differs from the IAM entry | Compare with `principal://.../ns/external-secrets/sa/external-secrets` |
| Rights are correct, access still fails | An organization policy, a deny policy, or it is not active yet | Wait up to seven minutes, then ask the organization administrator |

**Never** fix it with Editor or Owner "for now". Grant the smallest role on the smallest resource, through a pull request.

**Prevent it:** the plan check blocks owner, editor, public members and service account keys.
