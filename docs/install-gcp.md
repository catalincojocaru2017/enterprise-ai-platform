# Install on Google Cloud: foundation and data

Time: about two hours, half of it waiting. Cost at rest: cents. The four expensive switches (Dataflow, Datastream with Cloud SQL, Airflow, GPU) are off until you turn them on.

**You need:** a **new, empty** project with billing, for this platform only. Never use a project that holds anything else. Your own login needs Owner on it, once.

## 1. Fill in the settings

```bash
gcloud auth login && gcloud auth application-default login
gcloud config set project <dev-project>
gcloud config get-value project                       # read it aloud before you go on
curl -s https://api.github.com/repos/<owner>/enterprise-ai-platform | jq .id
```

Put the project, the repository id and a team mailbox into the files in `infra/gcp/envs/dev`.

## 2. Bootstrap, once, by hand

```bash
LOCAL_STATE=1 scripts/tf.sh dev 0-bootstrap apply     # creates the state bucket, with local state
scripts/tf.sh dev 0-bootstrap plan                    # moves the state into the bucket: answer yes. Then: no changes
scripts/tf.sh dev 0-bootstrap output github_variables
```

If an API was only just switched on, the first apply can fail. Wait a minute and run it again.

## 3. Connect GitHub

Create four environments: `dev-plan`, `dev`, `prod-plan`, `prod`. Add the variables from step 2 to each. In `dev` and `prod`, allow only the branch `main`, and require a reviewer for `prod`. Protect `main`: pull request and green checks needed. Last, set the repository variable `CLOUD_READY` to `true`.

## 4. Foundation and data

From now on a merge does this. For the first time, watch it from your own machine:

```bash
scripts/tf.sh dev 1-foundation apply
for s in grafana-admin vllm-api-key; do openssl rand -hex 24 | tr -d '\n' | gcloud secrets versions add $s --data-file=-; done
scripts/tf.sh dev 2-data apply
```

## 5. Connect Dataform

Dataform expects its settings file at the top of a repository, and here it is in `data/dataform`. So that folder is copied to a second, small repository. This repository stays the place where people edit and review.

```bash
git subtree push --prefix data/dataform https://github.com/<owner>/enterprise-ai-platform-sql.git main
```

Create a GitHub token that can only read that second repository. The next command waits for input: paste the token, press Enter, then Ctrl+D.

```bash
tr -d '\n' | gcloud secrets versions add dataform-git-token --data-file=-
```

Then set `dataform_git` in `2-data.tfvars` and apply.

## 6. Check

```bash
bq ls && gcloud storage ls && gcloud pubsub topics list
gcloud compute instances list                         # empty: nothing with an hourly price is running
```

## Remove everything

```bash
scripts/tf.sh dev 3-ai destroy; scripts/tf.sh dev 2-data destroy; scripts/tf.sh dev 1-foundation destroy
gcloud projects delete <dev-project>                  # also ends the state bucket, and all billing
```

Next: [GKE and models](install-gke.md).
