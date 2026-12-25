#!/usr/bin/env bash
# Explicit post-apply operation. This script is never invoked by Terraform or CI.
set -Eeuo pipefail
node=${1:?Usage: bootstrap-via-ssm.sh INSTANCE_ID VOLUME_ID REVIEWED_COMMIT_SHA}
volume=${2:?Missing retained data volume ID}
revision=${3:?Missing reviewed commit SHA containing this implementation}
[[ $node =~ ^i-[0-9a-f]+$ && $volume =~ ^vol-[0-9a-f]+$ && $revision =~ ^[0-9a-f]{40}$ ]] || exit 2
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cat >"$work/command.sh" <<COMMAND
set -eu
cloud-init status --wait >/dev/null
mkdir -p /opt/freshcart-bootstrap
cd /opt/freshcart-bootstrap
if [ ! -d .git ]; then git init; git remote add origin https://github.com/Omar2ayman7/Cloud-Native-Resilience_-G.P-.git; fi
git fetch --depth=1 origin '$revision'
git checkout --detach '$revision'
bash infra/terraform/scripts/bootstrap-node.sh '$volume'
COMMAND
jq -n --rawfile command "$work/command.sh" '{commands:[$command],executionTimeout:["1800"]}' >"$work/parameters.json"
command_id=$(aws ssm send-command --region eu-central-1 --instance-ids "$node" --document-name AWS-RunShellScript --parameters "file://$work/parameters.json" --comment 'FreshCart reviewed pinned bootstrap' --query Command.CommandId --output text)
printf 'Bootstrap command ID: %s\nInspect with: aws ssm get-command-invocation --region eu-central-1 --command-id %s --instance-id %s\n' "$command_id" "$command_id" "$node"
