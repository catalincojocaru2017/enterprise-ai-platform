#!/usr/bin/env bash
# Build the Dataflow template. Usage: scripts/build-template.sh <project> <region> <version>
set -euo pipefail
cd "$(dirname "$0")/.."
project=${1:?project}; region=${2:?region}; version=${3:?version}
image="$region-docker.pkg.dev/$project/platform/ticket-events:$version"
template="gs://$project-work/templates/ticket-events-$version.json"
docker_dir=data/streaming
if command -v docker >/dev/null && docker info >/dev/null 2>&1; then
  gcloud auth configure-docker "$region-docker.pkg.dev" --quiet >&2
  docker build --platform linux/amd64 -t "$image" "$docker_dir" >&2 && docker push "$image" >&2
else
  gcloud builds submit "$docker_dir" --project "$project" --region "$region" --tag "$image" >&2
fi
gcloud dataflow flex-template build "$template" --project "$project" --image "$image" \
  --sdk-language PYTHON --metadata-file data/streaming/metadata.json >&2
echo "streaming_template = \"$template\""
