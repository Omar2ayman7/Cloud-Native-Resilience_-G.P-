# FreshCart Monitoring Stack

Prometheus, Grafana and Alertmanager are deployed by the Argo CD Application
in `argocd/monitoring-app.yaml`. It pins kube-prometheus-stack 96.6.0 with
release name `monitoring` and namespace `monitoring`.

## Deploy with Argo CD

After the files are merged into main, bootstrap the Application once:

```bash
kubectl apply -f argocd/monitoring-app.yaml
kubectl get application monitoring -n argocd -w
```

The Application uses `k8s/monitoring/values.yaml` and includes these manifests:
- `loki-datasource.yaml`
- `servicemonitor.yaml`
- `alerts.yaml`
- `freshcart-dashboard-cm.yaml`

Later changes to those files are synchronized from main automatically. Changes
to the Application definition itself require applying that file again.

Do not also install or upgrade the same stack with Helm on a cluster where
Argo CD owns it. A separate cluster can use its own deployment process.

## Service discovery

The ServiceMonitor matches Service metadata labels (not Service names):
`api-gateway`, `auth`, `product`, `cart`, `order`, and `payment`.
Each Service exposes a port named `http`; metrics are scraped at `/metrics`.

Loki is provisioned only through `loki-datasource.yaml` at
`http://loki-gateway.logging.svc.cluster.local:80`. The logging stack must
exist on the same cluster.

## Access and verify Grafana

```bash
kubectl get secret -n monitoring monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d
printf '\n'
kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80
```

Open http://localhost:3000 and use the password locally.

In Explore, select Prometheus and run as an instant table:
`min by (service) (up{namespace="freshcart"})`.
Expect six services, all with value 1. Missing rows indicate discovery problems;
a value of 0 indicates a failed scrape. Check the target error in Prometheus.

Select Loki and query `{namespace="freshcart"}`, then open the dashboard
`FreshCart Microservices Overview`.

The CI container smoke test checks backend `/health`, `/metrics`, and positive
HTTP request/duration metrics for a completed health request. It does not
replace validation of live targets, dashboards, or alert delivery.

## Local resource note

The development Minikube container needed a memory limit increase from 4 GiB
to 6 GiB under this combined workload. Size it for the host; a local Docker
resource change does not update the Git manifests or Minikube profile defaults.
