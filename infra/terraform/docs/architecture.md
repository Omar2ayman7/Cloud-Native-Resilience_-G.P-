# Nine-page implementation map and comparison

Authoritative attachment: `FreshCart-Complete-Editable(1).drawio`, all nine pages inspected before implementation. Repository baseline: `aee59a55cc0aa65a9701e85a505054fbab9a6783`. Earlier Terraform baseline: `FreshCart_Terraform_Foundation.zip` (the repository itself contained no `.tf` files at that commit).

| Page | Requirement | Implementation |
|---|---|---|
| 01 FreshCart on AWS | Single AZ, two hosts, NAT instance/edge TLS, private Traefik80, external Supabase | Network, security, compute modules; edge user-data; K3s bootstrap; AWS FreshCart overlay |
| 02 Delivery and privileged access | GitHub/GHCR, separate IAM profiles, SSM, manual Parameter Store secrets, S3 locked state | Identity module; bootstrap state; existing CI; secret provisioning script; private API tunnel |
| 03 Observability and recovery | Six metric targets, seven log sources, Loki5Gi/72h, Grafana, Discord, independent host alarms | Existing pinned charts plus AWS overrides, scoped Alloy, additional rules, CloudWatch/SNS, recovery runbook |
| Detail01 Full architecture | Fixed IPs, roots8/24Gi, retained12Gi, managed KMS key for SecureString, mock payment | Compute storage/ENIs; manual `alias/aws/ssm` parameters; payment overlay removes Stripe secret dependencies |
| Detail02 Security connections | No public SSH, no host application-secret access, manual provisioning, Certbot | Custom SSM agent policy with explicit application-parameter deny; operator role; SGs; TLS script |
| Detail03 CI/CD infrastructure automation | Seven tested digest images, complete-release promotion, four Argo apps, pinned bootstrap, Git rollback | Existing CI/promote scripts preserved; AWS Applications consume the same promoted base manifests; pinned/checksummed K3s and Argo; validation-only workflow |
| Detail04 Kubernetes persistent data | Traefik private80 without public NodePorts, same-origin API, 7 HPAs1–3/70%, scoped secrets, retained SQLite/token/Loki | Kustomize overlay, production frontend fix, preserved HPA/probes, server-state bind mount and retained local-path |
| Detail05 Monitoring logging incidents | 15s ServiceMonitors, absent-target/disk alerts, private dashboards, manual host recovery | Existing metrics monitor plus 6 absent-target and 2 disk/inode rules; SSM tunnel runbook; two EC2 alarms with non-breaching missing data |
| Detail06 Trial operations recovery | $80 gross budget,40/64/80 notices, max31days, Cairo stops21:00/21:10, manual starts, protected recovery, teardown | Operations module; trial validation; guarded start/snapshot scripts; cost/recovery/cleanup docs |

Attachment SHA-256: `fd6c871879f8a505104a425482ca195b2e06cb2a5ee177fac4ebf976bfef904e`.

## Changes from the old foundation

- Replace the local demo backend with private versioned S3 + native `.tflock`. Bootstrap is a separate root to break the backend creation dependency.
- Move existing VPC/subnets/routes/SGs/roles/profiles into modules with explicit `moved` blocks. The old public and private subnet resources remain distinct.
- Replace private NodePort32380 ingress with TCP80 from the edge SG. Remove the extra edge-to-32380 rule. Preserve public80/443 and outbound80/443.
- Replace `AmazonSSMManagedInstanceCore` attachments with narrower agent policies. The managed policy includes parameter reads; the new roles explicitly deny `/freshcart/*` secret retrieval.
- Add the previously deferred hosts, EIP/ENIs, NAT route, retained encrypted disk, operations and recovery.
- The previous rule to defer monitoring/recovery has been superseded by the final nine-page design and the user's request to implement all layers.

## Changes from the current repository

- Base Minikube ingress and logging values remain available. The AWS overlay selects Traefik, a public host, HTTPS application origins, `local-path` persistence and mock-only payment secrets.
- Add Kustomize base files so the AWS overlays inherit future digest promotions from `k8s/*.yaml`.
- Fix production Angular API calls from `http://localhost:3000/api/v1/` to `/api/v1/`; checkout callbacks use the browser's current origin. Development environment settings remain local.
- Preserve the seven existing digest references, probes, service ports, HPA rules and Git promotion gating. **Rebuild/promote the frontend through existing CI before public use**; a source edit cannot change an already published image.
- Argo apps still follow `main`, `selfHeal: true`, `prune: false`; AWS paths and overlay values are supplied by the four AWS Application definitions.
- Do not add EKS, managed NAT Gateways, ALBs, RDS, Route 53 zones, EBS CSI, multi-AZ hosts, Secrets Manager, live Stripe or an in-AWS CI runner. None is required by the final architecture.

## Capacity and durability limits

K3s server state (`server/`: SQLite, token, certificates and secret encryption config) is bind-mounted from the retained disk. Containerd images remain on the 24 GiB root. The local-path directory is also on the retained disk. This shares 12 GiB between K3s and Loki; a 5 GiB local-path PVC is a requested capacity, not an enforced ext4 quota. Retention and disk alerts must be tested against actual log rates.

The pinned local-path StorageClass is created with reclaim policy `Retain`, and Loki's PVC auto-deletion is disabled. A deleted PVC is not automatically reattached just because its files survive; recover the existing datastore/PV objects or perform a deliberate PV reclaim procedure.

Seven HPAs do not create compute capacity. Base application requests total approximately 700m CPU / 1 GiB memory; Argo, K3s and observability consume additional capacity. Only demonstrate scaling one service at a time, inspect allocatable resources and Pending pods, and do not promise that all seven services can run three replicas on two vCPUs.

## Decisions deliberately left to deployment inputs

Account IDs, role/principal ARNs, notification and Certbot emails, trial dates, globally unique state bucket and a pinned AMI are required inputs. No real account data or credentials are guessed. Restore snapshot ID is optional and only used in a reviewed disaster recovery plan. Supabase URL comes from the existing application ConfigMap; its service key/JWT and Discord webhook remain external manual parameters.
