#!/usr/bin/env bash
# Manual starts only; trial expiry is checked before starting either host.
set -Eeuo pipefail
edge=${1:?Usage: start-demo.sh EDGE_ID NODE_ID TRIAL_END_UTC}
node=${2:?Missing node ID}
end=${3:?Missing trial end}
[[ $edge =~ ^i-[0-9a-f]+$ && $node =~ ^i-[0-9a-f]+$ ]] || exit 2
(( $(date -u +%s) < $(date -u -d "$end" +%s) )) || { echo 'Trial expired; starts are blocked.' >&2; exit 1; }
cairo=$(TZ=Africa/Cairo date +%H%M)
(( 10#$cairo >= 900 && 10#$cairo < 2055 )) || { echo 'This start helper operates 09:00-20:54 Cairo; never race the nightly stops.' >&2; exit 1; }
echo 'Before continuing, inspect gross account spend across the full trial; do not start at or above USD 80.'
read -r -p 'Type START after checking the budget and current Cairo operating window: ' answer
[[ $answer == START ]] || exit 1
aws ec2 start-instances --region eu-central-1 --instance-ids "$edge" >/dev/null
aws ec2 wait instance-status-ok --region eu-central-1 --instance-ids "$edge"
# Expand sysctl on the remote edge, not on the workstation.
# shellcheck disable=SC2016
command_id=$(aws ssm send-command --region eu-central-1 --instance-ids "$edge" --document-name AWS-RunShellScript --parameters 'commands=["systemctl is-active freshcart-nat && test $(sysctl -n net.ipv4.ip_forward) = 1 && curl -fsSI https://github.com >/dev/null"]' --query Command.CommandId --output text)
aws ssm wait command-executed --region eu-central-1 --command-id "$command_id" --instance-id "$edge"
aws ec2 start-instances --region eu-central-1 --instance-ids "$node" >/dev/null
aws ec2 wait instance-status-ok --region eu-central-1 --instance-ids "$node"
echo 'Hosts started. Verify K3s, PVC, four Argo applications, HTTPS and a mock checkout.'
