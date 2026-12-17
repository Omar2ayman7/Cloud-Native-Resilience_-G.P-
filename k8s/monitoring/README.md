# FreshCart Monitoring Stack

This folder contains the Prometheus, Grafana, Alertmanager, and Loki integration setup for FreshCart on Kubernetes.

## Install Monitoring Stack

```bash
kubectl create namespace monitoring
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm install monitoring prometheus-community/kube-prometheus-stack -n monitoring -f k8s/monitoring/values.yaml
```

## Apply Loki Data Source, ServiceMonitor, Alerts, and Dashboard

```bash
kubectl apply -f k8s/monitoring/loki-datasource.yaml
kubectl apply -f k8s/monitoring/servicemonitor.yaml
kubectl apply -f k8s/monitoring/alerts.yaml
kubectl apply -f k8s/monitoring/freshcart-dashboard-cm.yaml
```

## Access Grafana

```bash
# Get admin password
kubectl get secret -n monitoring monitoring-grafana -o jsonpath="{.data.admin-password}" | base64 -d ; echo

# Port-forward Grafana to localhost:3000
kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80
```