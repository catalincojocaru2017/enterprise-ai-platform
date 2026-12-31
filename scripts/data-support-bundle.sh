#!/usr/bin/env bash
# Collect evidence about the data platform. Read-only. No table rows and no secret values are read.
# Usage: scripts/data-support-bundle.sh <project> [region] [output-dir]
set -uo pipefail
project=${1:?project}; region=${2:-europe-west4}; out=${3:-evidence/data-$(date -u +%Y%m%dT%H%M%SZ)}
mkdir -p "$out"
g() { gcloud --project "$project" --quiet "$@"; }
save() { local f=$1; shift; timeout 90 "$@" > "$out/$f" 2>&1 || echo "(command failed: $*)" >> "$out/$f"; }
q() { bq --project_id="$project" --location="$region" query --quiet --use_legacy_sql=false --format=pretty --max_rows=50 "$1"; }
jobs="\`region-$region\`.INFORMATION_SCHEMA.JOBS_BY_PROJECT"
echo "collected (UTC): $(date -u +%FT%TZ)" > "$out/README.txt"

save bq-failed-jobs.txt q "SELECT creation_time, user_email, job_id, error_result.reason, SUBSTR(error_result.message, 1, 300) AS message FROM $jobs WHERE creation_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR) AND error_result IS NOT NULL ORDER BY creation_time DESC LIMIT 50" &
save bq-big-jobs.txt q "SELECT creation_time, user_email, job_id, ROUND(total_bytes_billed / POW(1024, 3), 2) AS gib_billed, total_slot_ms, TIMESTAMP_DIFF(end_time, start_time, SECOND) AS seconds FROM $jobs WHERE creation_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR) ORDER BY total_bytes_billed DESC LIMIT 20" &
save dataflow-jobs.txt g dataflow jobs list --region "$region" --created-after=-P2D &
save dataflow-errors.txt g logging read 'resource.type="dataflow_step" AND severity>=ERROR' --freshness=1d --limit=50 --format='value(timestamp,jsonPayload.message)' &
wait
save pubsub-subscriptions.yaml g pubsub subscriptions list &
save datastream-streams.yaml g datastream streams list --location "$region" --format=yaml &
save datastream-errors.txt g logging read 'resource.type="datastream.googleapis.com/Stream" AND severity>=WARNING' --freshness=1d --limit=50 --format='value(timestamp,jsonPayload.message)' &
save airflow.yaml g composer environments list --locations "$region" --format=yaml &
wait
save airflow-errors.txt g logging read 'resource.type="cloud_composer_environment" AND severity>=ERROR' --freshness=1d --limit=80 --format='value(timestamp,labels.workflow,labels."task-id",textPayload)' &
save dataform-errors.txt g logging read 'resource.type="dataform.googleapis.com/Repository" AND severity>=ERROR' --freshness=1d --limit=50 &
save quality-scans.txt g dataplex datascans list --location "$region" &
save iam-changes.txt g logging read 'logName:"cloudaudit.googleapis.com%2Factivity" AND protoPayload.methodName:"SetIamPolicy"' --freshness=2d --limit=50 --format='value(timestamp,protoPayload.methodName,protoPayload.resourceName)' &
wait
echo "wrote $out. Read it before you share it: it holds names of tables, jobs and accounts."
