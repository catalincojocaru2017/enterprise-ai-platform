# Terraform state and lifecycle

State is the memory of Terraform: which cloud object belongs to which block of code. Treat it like a database.

## How it is set up

- One bucket per environment, `<project>-tfstate`. One prefix per stack. A lock file prevents two applies at once.
- Every apply keeps the previous state as an older version of the object.
- Stacks read each other's outputs, never each other's resources. Order: `0-bootstrap`, `1-foundation`, then `2-data` and `3-ai` in any order.
- `scripts/tf.sh` picks the bucket, prefix and variables, so nobody applies dev settings to prod.

## Rename or move a resource

Write it down in code. A reviewer can read it, and it runs in every environment.

```hcl
moved {
  from = google_storage_bucket.work
  to   = module.work.google_storage_bucket.this
}
```

The plan must say `has moved`, with 0 to add and 0 to destroy. Remove the block after every environment has it.

## Adopt something that exists

```hcl
import {
  to = google_pubsub_topic.legacy
  id = "projects/PROJECT/topics/legacy"
}
```

```bash
scripts/tf.sh dev 2-data plan -generate-config-out=generated.tf     # writes a first version of the code
```

Clean the generated code until the plan shows no change, then apply.

## Stop managing something without deleting it

```hcl
removed {
  from = google_pubsub_topic.legacy
  lifecycle { destroy = false }
}
```

## Go back to an earlier state

Only when the state itself is damaged. For a bad change in the cloud, revert the code instead.

```bash
gcloud storage ls -a gs://<project>-tfstate/2-data/default.tfstate          # find the version before the accident
scripts/tf.sh dev 2-data state pull > /tmp/now.tfstate                       # keep what you have
gcloud storage cp 'gs://<project>-tfstate/2-data/default.tfstate#<generation>' /tmp/old.tfstate
jq '.serial' /tmp/now.tfstate                                                # set serial in old.tfstate one higher than this
scripts/tf.sh dev 2-data state push /tmp/old.tfstate
scripts/tf.sh dev 2-data plan                                                # must be empty, or explainable
rm /tmp/now.tfstate /tmp/old.tfstate                                         # state can hold sensitive values
```

## Release a stuck lock

Read who holds it in the error message. Check that this run is really dead. Then: `scripts/tf.sh dev 2-data force-unlock <id>`.

## Upgrade a provider or module

1. One provider per pull request. Read its upgrade guide.
2. `terraform init -upgrade` in the stack, commit the lock file.
3. `scripts/tf-test.sh`, then read the dev plan. It should be empty.
4. Leave it in dev for some days before prod.

## Delete a resource that holds data

The pipeline blocks it on purpose. Take a copy, get a second person's approval, then start the `infra` workflow by hand with the exact address in `allow`. For prod, remove the deletion protection in one pull request and the resource in the next.
