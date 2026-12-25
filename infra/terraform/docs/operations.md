# Deployment handoff, daily operation and recovery

These are **future operator steps**, after a separately approved AWS deployment. None was executed while preparing this package. Use the scoped `freshcart-operator` role with temporary credentials for sessions, parameters, starts/stops and snapshots. Use the existing deployment role only for Terraform changes.

## Publish the configuration first

Review and merge this implementation into the intended Git repository before bootstrap. Argo follows `main`; local files alone cannot be reconciled. Let the existing seven-image CI complete and promote a consistent release. Confirm `deploy/release.json` and `k8s/*.yaml` agree and the frontend digest belongs to a build containing the same-origin URL fix. Do not guess digests or manually promote a partly tested release.

The default domain in both Terraform and AWS GitOps files is `freshcart-store.duckdns.org`. If it changes later, change `domain_name` in Terraform **and** the host/origin in `deploy/aws/freshcart/{kustomization.yaml,configmap-patch.yaml}`, then review/commit. The manifest check intentionally enforces the current agreed domain.

## 1. Confirm the hosts and DNS

From the demo root after an authorized deployment:

```bash
terraform output instance_ids
terraform output edge_public_ip
terraform output data_volume_id
terraform output operator_role_arn
```

Check both hosts are managed by SSM and `cloud-init status --long` completes. Through an edge Session Manager session, check:

```bash
sudo systemctl status freshcart-nat nginx
sysctl net.ipv4.ip_forward
sudo iptables -t nat -S
curl -I https://github.com
```

In DuckDNS, set `freshcart-store`'s **current IP** to the Terraform EIP output. Do not keep the home/WSL address from the earlier screenshot. Remove a stale IPv6/AAAA record if one exists; this architecture is IPv4-only. Resolve from outside AWS and confirm the A answer equals the EIP. No DuckDNS token is embedded in Terraform, Git or user data; a static EIP needs no periodic dynamic-DNS updater.

## 2. Bootstrap K3s and Argo over SSM

From the operator workstation, after the edge NAT and retained EBS attachment are ready:

```bash
bash infra/terraform/scripts/bootstrap-via-ssm.sh NODE_INSTANCE_ID DATA_VOLUME_ID REVIEWED_40_CHARACTER_COMMIT_SHA
```

Inspect the returned command ID with `aws ssm get-command-invocation`. This command contains no secret values. It checks out that exact commit, mounts the volume by EBS serial, refuses to format an existing/unrecognized filesystem, verifies release hashes, installs pinned K3s/Argo and waits for readiness. Re-running does not re-apply the Argo install manifest to an existing installation. Do not use this script for an unreviewed K3s upgrade; a repeated different version can change the datastore.

On the node through an interactive Session Manager session:

```bash
sudo mountpoint /srv/freshcart
sudo mountpoint /var/lib/rancher/k3s/server
sudo k3s kubectl get nodes -o wide
sudo k3s kubectl get ingressclass
sudo k3s kubectl -n kube-system get svc traefik -o yaml
sudo k3s kubectl get storageclass local-path -o yaml
```

Expected: hostname `freshcart-node`, node private IP `10.0.2.10`, Traefik ingress class, ServiceLB port80, no allocated NodePorts, local-path reclaim policy `Retain`. The stock K3s local-storage addon is disabled; a pinned copy with `Retain` is installed as a separate K3s addon, because that StorageClass field is immutable. The Kubernetes API is not opened in the AWS SG.

## 3. Private Kubernetes access and manual secrets

Obtain `/etc/rancher/k3s/k3s.yaml` through your authorized **interactive** Session Manager session and store the administrative kubeconfig privately on your operator workstation (`chmod 600`, outside Git). Do not put it into Run Command output or Terraform. Preserve the CA/client credentials and change only its server URL to `https://127.0.0.1:16443`.

Keep this workstation tunnel running:

```bash
aws ssm start-session --region eu-central-1 --target NODE_INSTANCE_ID \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["6443"],"localPortNumber":["16443"]}'
```

In another terminal:

```bash
export KUBECONFIG=/YOUR/PRIVATE/PATH/freshcart-kubeconfig
kubectl get nodes
```

Enter the following **Standard SecureString** parameters under `/freshcart/demo/`, using the AWS-managed `alias/aws/ssm` key. Use SSM console secure entry or `aws ssm put-parameter --type SecureString --key-id alias/aws/ssm --value file:///PRIVATE/VALUE_FILE ...`; do not put values in shell arguments/history. Existing values must only be overwritten deliberately.

| Parameter suffix | Source | Kubernetes destination |
|---|---|---|
| `JWT_SECRET` | Existing project's JWT secret; preserve it on recovery | `freshcart/freshcart-secrets:JWT_SECRET` |
| `SUPABASE_SERVICE_ROLE_KEY` | Existing Supabase project's server-side service role key | `freshcart/freshcart-secrets:SUPABASE_SERVICE_ROLE_KEY` |
| `DISCORD_WEBHOOK_URL` | Team's existing Discord webhook | `monitoring/discord-webhook:webhook-url` |

The nonsecret Supabase URL is inherited from the existing `k8s/configmap.yaml`; verify it belongs to that key's project. No Stripe parameter is required. Instance profiles cannot read these parameters.

Then, from the operator workstation with the tunnel and operator-role AWS credentials:

```bash
bash infra/terraform/scripts/provision-secrets.sh
kubectl apply -f deploy/aws/argocd/
kubectl -n argocd get applications
```

This is the explicit handoff to Argo. Expect four apps: `freshcart`, `monitoring`, `loki`, `alloy`. All self-heal, none automatically prune. Allow CRDs and namespaces to become ready before assessing initial sync retries. The user workload's secret must exist before its pods can start; the Discord secret must exist before Alertmanager mounts it.

## 4. TLS on the edge

Once DNS resolves to the EIP and inbound80 works, run `scripts/issue-certificate.sh DOMAIN CERTBOT_EMAIL` as root **on the edge** through Session Manager (use the reviewed script from this repository). It enrolls through Certbot, configures HTTPS/HTTP redirect and tests renewal. Alternatively, the equivalent commands are:

```bash
sudo certbot --nginx --non-interactive --agree-tos --redirect \
  --email YOUR_CERTBOT_EMAIL -d freshcart-store.duckdns.org
sudo nginx -t
sudo systemctl enable --now certbot.timer
sudo certbot renew --dry-run
```

NGINX forwards the unchanged URL and trusted forwarded headers to private Traefik80. `/api/v1/...` continues to gateway3000; `/` reaches frontend4000. Certificate private keys stay on the edge root; after an edge replacement either securely restore them or reissue, observing Let's Encrypt issuance limits. The EIP and ENI survive replacement.

## 5. Functional acceptance

- Confirm SNS subscription emails; unconfirmed subscriptions do not deliver alarms. Confirm all three budget notifications list the intended recipients.
- Check `kubectl -n freshcart get deploy,pods,svc,ingress,hpa`, all seven deployments ready and mock payment configured.
- Check `kubectl -n logging get pods,pvc,pv` (PVs are cluster-scoped; use `kubectl get pv` if the client warns). Loki's `storage-loki-0` claim must bind to local-path on the retained mount.
- Check six Prometheus targets scrape at 15 seconds and the absent-target/disk rules load. Generate traffic and logs; query Loki in Grafana. Test Discord with a temporary rule, then remove it deliberately because prune is disabled.
- From outside AWS: HTTP redirects to HTTPS, a valid certificate is served, login/products/cart/order/mock payment work, and browser requests never target localhost. Also inspect the frontend response separately; host status alarms do not check application availability.
- Demonstrate one HPA at a time. Record actual CPU/memory, node allocatable space and `df -h / /srv/freshcart` before increasing load. Verify both root and retained-disk alert series appear.

For Grafana, use the Kubernetes API tunnel above, then:

```bash
kubectl -n monitoring port-forward --address 127.0.0.1 svc/monitoring-grafana 3000:80
```

Use the chart-generated admin credential from its Kubernetes Secret privately. The datasource/dashboard are provisioned from Git. Argo UI can similarly use `kubectl -n argocd port-forward --address 127.0.0.1 svc/argocd-server 8443:443`; its initial password is in `argocd-initial-admin-secret`. Rotate it after first login. No dashboard ingress, public NodePort or public API is required.

## 6. Daily start/stop and spend review

Use the manual `scripts/start-demo.sh EDGE_ID NODE_ID TRIAL_END_UTC` helper during 09:00–20:54 Cairo. It requires a human budget acknowledgment, rejects expired trials, starts/health-checks the edge and verifies NAT before starting the node. For an earlier edge warm-up, an operator may start the edge at 08:55 and start the node at or after09:00 after NAT verification.

The two EventBridge schedules stop node21:00 and edge21:10. Their role can stop only those two IDs and cannot start them. Check that both hosts actually stopped. SNS status alarms intentionally treat missing metrics during planned stops as non-breaching; they do not detect a failed shutdown schedule.

At $80 **gross cumulative trial spend**, pause starts even if promotional balance remains. AWS Budget alerts are delayed and are not a hard spending cap. Manually sum the whole trial if it crosses a month boundary. The supplied helper does not automatically query billing or enforce the total.

Set trial expiry after the last intended21:10 shutdown in UTC. Expiry disables future scheduled executions; it does not itself stop a running instance. Perform and verify final shutdown before expiry.

## 7. Protected snapshot and recovery

Before a recovery checkpoint, stop application writes and drain deliberately. For example, with the private kubeconfig, cordon/drain the single node using your reviewed pod-disruption allowances. This causes downtime; `--delete-emptydir-data` discards ephemeral metrics history by design.

Then, through the node's interactive SSM session:

```bash
sudo /usr/local/bin/k3s-killall.sh
sudo sync
```

The upstream killall script stops K3s and its containers but preserves the server data. Stop the node with EC2, wait for state `stopped`, and run from the operator workstation:

```bash
bash infra/terraform/scripts/protect-snapshot.sh NODE_ID DATA_VOLUME_ID
```

Record the completed snapshot ID, K3s version, disk ID and node identity. The snapshot includes the K3s server token and encryption config because the entire server directory is retained. The operator role can create snapshots with `Protected=true` but cannot delete them. The tag alone is not a universal deletion lock against account administrators. Test a restore before relying on the checkpoint. Supabase data requires its own independent backup/restore procedure.

For node failure with intact disk: preserve both the data volume and node ENI, stop/terminate only the failed host through a reviewed Terraform replacement, keep AZ/privateIP/hostname, attach the retained volume and rerun the same-version bootstrap. Do not use `create_before_destroy`: the ENI cannot attach to two hosts simultaneously.

For disk loss: restore the protected snapshot to a new12GiB encrypted gp3 volume in the same AZ, import that replacement into `module.compute.aws_ebs_volume.data` after a reviewed state migration, or use `restore_snapshot_id` in a deliberately prepared fresh recovery state. `prevent_destroy` intentionally blocks casual replacement of the old volume; do not bypass it by deleting state without first inventorying the real disk. Update attachment ownership, rerun bootstrap, and verify the existing datastore/PV/node bindings. Uncordon the node if a pre-snapshot drain left it cordoned.

For edge failure: preserve edge ENI/EIP, replace the host, wait for NAT/Nginx boot, restore/reissue TLS, and test private SSM + GHCR/Supabase outbound connectivity. DNS remains on the same EIP.

After either recovery: seven ready deployments, four Healthy/Synced Argo apps, bound Loki PVC and recovered logs, targets/Discord/host alarms, then a test order. Application rollback is a reviewed Git revert of a complete release; it is not an automatic instance rollback.

## 8. End-of-trial cleanup

Freeze writes; export evidence and state securely; quiesce and stop; remove DNS. Review `terraform plan -destroy` for the demo. The preserved ENIs, EIP and data volume block deletion until the team explicitly approves retirement and removes their `prevent_destroy` guards. Do not remove guards as part of routine operations.

After approved teardown, audit running AND stopped EC2, EIP allocations, all root/data volumes, protected snapshots, SNS/alarms/schedules/budget, and retained S3 versions. Snapshots created by the operator script are outside Terraform state and need an explicit administrator cleanup decision. Keep state until every managed resource is gone. Finally archive securely, retire all bucket object versions/delete markers, then explicitly remove the bucket protection and bootstrap resources. Zero running hosts is not zero spend.
