#!/usr/bin/env bash
# Operator workstation only, with operator-role AWS credentials and a private SSM
# tunnel to K3s. Values never enter Terraform, Git, shell history or Run Command.
set -Eeuo pipefail
set +x
umask 077
: "${KUBECONFIG:?Point KUBECONFIG to your private, mode-600 tunneled kubeconfig}"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
kubectl get namespace freshcart >/dev/null 2>&1 || kubectl create namespace freshcart
kubectl get namespace monitoring >/dev/null 2>&1 || kubectl create namespace monitoring
for key in JWT_SECRET SUPABASE_SERVICE_ROLE_KEY; do
  aws ssm get-parameter --region eu-central-1 --name "/freshcart/demo/$key" --with-decryption --output json | jq -erj '.Parameter.Value' >"$work/$key"
  test -s "$work/$key"
done
aws ssm get-parameter --region eu-central-1 --name /freshcart/demo/DISCORD_WEBHOOK_URL --with-decryption --output json | jq -erj '.Parameter.Value' >"$work/webhook-url"
test -s "$work/webhook-url"
# Secret values are sent directly through the tunnel, not printed or persisted as YAML.
kubectl -n freshcart create secret generic freshcart-secrets --from-file="JWT_SECRET=$work/JWT_SECRET" --from-file="SUPABASE_SERVICE_ROLE_KEY=$work/SUPABASE_SERVICE_ROLE_KEY" --dry-run=client -o yaml | kubectl apply --server-side --field-manager=freshcart-secret-operator -f -
kubectl -n monitoring create secret generic discord-webhook --from-file="webhook-url=$work/webhook-url" --dry-run=client -o yaml | kubectl apply --server-side --field-manager=freshcart-secret-operator -f -
printf '%s\n' 'Secrets provisioned. Restart affected workloads after a later secret rotation.'
