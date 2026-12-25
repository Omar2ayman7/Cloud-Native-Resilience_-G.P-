#!/usr/bin/env bash
# Operator-run recovery checkpoint, intentionally not an automatic live snapshot.
set -Eeuo pipefail
node=${1:?Usage: protect-snapshot.sh NODE_ID DATA_VOLUME_ID}
volume=${2:?Missing data volume ID}
[[ $node =~ ^i-[0-9a-f]+$ && $volume =~ ^vol-[0-9a-f]+$ ]] || exit 2
state=$(aws ec2 describe-instances --region eu-central-1 --instance-ids "$node" --query 'Reservations[0].Instances[0].State.Name' --output text)
[[ $state == stopped ]] || { echo 'Quiesce K3s, sync, stop the node and wait until stopped before snapshotting.' >&2; exit 1; }
attachment=$(aws ec2 describe-volumes --region eu-central-1 --volume-ids "$volume" --query 'Volumes[0].Attachments[0].InstanceId' --output text)
[[ $attachment == "$node" ]] || { echo 'Data volume does not belong to the stopped node.' >&2; exit 1; }
snapshot=$(aws ec2 create-snapshot --region eu-central-1 --volume-id "$volume" --description 'FreshCart quiesced retained K3s state and Loki recovery point' --tag-specifications 'ResourceType=snapshot,Tags=[{Key=Project,Value=FreshCart},{Key=Environment,Value=demo},{Key=Protected,Value=true}]' --query SnapshotId --output text)
printf 'Snapshot: %s\n' "$snapshot"
aws ec2 wait snapshot-completed --region eu-central-1 --snapshot-ids "$snapshot"
echo 'Snapshot complete. Record its ID and matching K3s version. Start edge first, then node, only within the trial window.'
