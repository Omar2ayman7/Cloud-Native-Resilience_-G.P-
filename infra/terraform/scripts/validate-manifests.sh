#!/usr/bin/env bash
# Render and inspect only. No kubeconfig, cluster or AWS credentials are required.
set -Eeuo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)
cd "$repo"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update >/dev/null
helm repo add grafana-community https://grafana-community.github.io/helm-charts --force-update >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts --force-update >/dev/null
helm template monitoring prometheus-community/kube-prometheus-stack --version 96.6.0 --namespace monitoring --kube-version 1.37.4 -f k8s/monitoring/values.yaml -f deploy/aws/monitoring-values.yaml > "$work/monitoring.yaml"
helm template loki grafana-community/loki --version 21.6.5 --namespace logging --kube-version 1.37.4 -f logging/loki-values.yaml -f deploy/aws/loki-values.yaml > "$work/loki.yaml"
helm template alloy grafana/alloy --version 1.16.0 --namespace logging --kube-version 1.37.4 -f logging/alloy-values.yaml > "$work/alloy.yaml"
kubectl kustomize deploy/aws/freshcart > "$work/freshcart.yaml"
kubectl kustomize deploy/aws/monitoring > "$work/monitoring-extra.yaml"
python infra/terraform/tests/check-manifests.py "$work"
