#!/usr/bin/env bash
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive
hostnamectl set-hostname freshcart-node
swapoff -a
sed -i '/\sswap\s/s/^/#/' /etc/fstab
# NAT boot completes independently; retry instead of installing K3s prematurely.
for _attempt in $(seq 1 90); do
  if apt-get update && apt-get install -y curl ca-certificates jq git iptables conntrack socat; then break; fi
  sleep 10
done
command -v jq
if snap list amazon-ssm-agent >/dev/null 2>&1; then
  snap start amazon-ssm-agent
else
  curl --fail --retry 10 --retry-all-errors -o /tmp/ssm.deb https://s3.eu-central-1.amazonaws.com/amazon-ssm-eu-central-1/latest/debian_amd64/amazon-ssm-agent.deb
  dpkg -i /tmp/ssm.deb
  systemctl enable --now amazon-ssm-agent
  rm -f /tmp/ssm.deb
fi
# Bootstrap is an explicit, operator-run SSM step after the EBS attachment exists.
