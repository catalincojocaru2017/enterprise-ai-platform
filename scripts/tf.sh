#!/usr/bin/env bash
# Run Terraform for one stack in one environment, always with the right state and variables.
# Usage: scripts/tf.sh dev|prod 0-bootstrap|1-foundation|2-data|3-ai <terraform command> [arguments]
#        scripts/tf.sh dev 1-foundation plan
#        LOCAL_STATE=1 scripts/tf.sh dev 0-bootstrap apply     (first run only: the state bucket does not exist yet)
set -euo pipefail
cd "$(dirname "$0")/.."
env=${1:?usage: tf.sh <env> <stack> <command>}; stack=${2:?stack is missing}; cmd=${3:?command is missing}; shift 3
dir=infra/gcp/stacks/$stack; vars=$PWD/infra/gcp/envs/$env
[ -d "$dir" ] && [ -f "$vars/platform.tfvars" ] || { echo "unknown stack or environment: $env $stack" >&2; exit 2; }
if grep -hn REPLACE_WITH "$vars/platform.tfvars" "$vars/$stack.tfvars"; then echo "Fill in the values above first, in $vars" >&2; exit 2; fi
project=$(sed -nE 's/^ *project_id *= *"([^"]+)".*/\1/p' "$vars/platform.tfvars")

export TF_DATA_DIR=$PWD/.terraform-data/$env/$stack     # environments never share a backend by accident
override=$dir/local_override.tf
if [ "${LOCAL_STATE:-0}" = 1 ]; then
  [ "$stack" = 0-bootstrap ] || { echo "LOCAL_STATE is only for 0-bootstrap" >&2; exit 2; }
  printf 'terraform {\n  backend "local" { path = "%s/local-%s.tfstate" }\n}\n' "$PWD/.terraform-data" "$env" > "$override"
  terraform -chdir="$dir" init -input=false -reconfigure >/dev/null
elif [ -f "$override" ]; then                            # second run: move the local state into the bucket
  rm "$override"
  terraform -chdir="$dir" init -migrate-state -backend-config="bucket=$project-tfstate" -backend-config="prefix=$stack"
else
  terraform -chdir="$dir" init -input=false -backend-config="bucket=$project-tfstate" -backend-config="prefix=$stack" >/dev/null
fi
case $cmd in
  plan|apply|destroy|import|refresh|console)
    if [ "$cmd" = apply ]; then for a in "$@"; do case $a in -*) ;; *.tfplan) exec terraform -chdir="$dir" apply "$@";; esac; done; fi   # a saved plan carries its variables
    [ "$cmd" = destroy ] && [ "$env" = prod ] && { echo "destroy is blocked for prod; see docs/runbooks/terraform-state.md" >&2; exit 1; }
    exec terraform -chdir="$dir" "$cmd" -var-file="$vars/platform.tfvars" -var-file="$vars/$stack.tfvars" "$@" ;;
  *) exec terraform -chdir="$dir" "$cmd" "$@" ;;
esac
