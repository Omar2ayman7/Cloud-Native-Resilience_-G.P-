# Validation record — 21 December 2026

Status: **implementation prepared; not yet certified deployment-ready**. No AWS credentials/account-specific values were supplied, no live AWS plan was performed, no `terraform apply` ran, and no AWS resources were created.

## Completed checks

| Check | Result |
|---|---|
| All9 Draw.io pages, labels and relationships inspected | Completed before code writing; mapped in architecture.md |
| GitHub/current repository comparison | Baseline commit `aee59a55cc0aa65a9701e85a505054fbab9a6783`; no existing `.tf` files in that repo |
| Earlier Terraform comparison | Read/extracted `FreshCart_Terraform_Foundation.zip`; moved addresses and intentional replacements documented |
| `terraform fmt -recursive -check` | Passed; HCL parses/formats |
| `terraform init -backend=false` | Passed for bootstrap and demo, including test module discovery; AWS6.50.0 downloaded with HashiCorp signature verification and committed lock files |
| Pinned Helm chart rendering | Passed: monitoring110 resources, Loki15, Alloy6 |
| AWS Kustomize rendering | Passed: FreshCart26 resources, monitoring additions5 |
| Kubernetes built-in schema validation | kubeconform0.8.0, strict, Kubernetes1.37.0: **162 total;118 valid;0 invalid;0 errors;44 skipped** because external custom-resource schemas were not installed |
| Architecture checks on actual rendered YAML | Passed: seven promoted digest images,7 HPAs1–3/70%, scoped app secrets, Traefik routes, mock payment, private services, Loki5Gi/local-path/72h, ephemeral metrics, Alloy RBAC, alerts and4 Argo apps |
| Pinned K3s storage/Traefik manifests | Additional12 resources passed strict built-in schema validation; Traefik ServiceLB renders only80 with NodePort allocation disabled; retained local-path class is created with Retain |
| Bash syntax | Passed for bootstrap/operations scripts and rendered edge user-data |
| ShellCheck0.12.0 | Passed, including rendered edge and node boot scripts |
| Existing frontend tests | **29 tests passed in28 files** |
| Angular production build | Passed; existing-style warnings: initial bundle511.90kB vs500kB warning threshold, CSS import ordering/selector warnings |
| Git whitespace check | Passed |
| Official release verification | Terraform/Helm/kubectl checksums verified; K3s binary/installer and Argo manifest version hashes pinned; ShellCheck/kubeconform release asset digests verified |
| Regional price review | Official Frankfurt Linux/shared On-Demand rows reproduce the architecture's normalized core estimate; see costs.md |

## Environment-blocked checks

`terraform validate` and `terraform test` were attempted. The workspace disallows Unix-domain sockets, so the official AWS provider cannot start its local RPC listener:

```text
listen unix /tmp/plugin...: socket: operation not permitted
```

This happens before provider schema validation or mocked tests can run. **Do not interpret initialization or `fmt` success as a successful `validate`, and do not report the mocked tests as passed.** The tests include7 demo runs (integrated plan, invalid trial, network, security, compute, operations, identity) and1 bootstrap state test; they still need to run in normal WSL/Linux or the included GitHub Actions workflow. No attempt was made to weaken the execution environment's restrictions.

The credentials-free workflow `.github/workflows/terraform-validate.yml` runs `init -backend=false`, `validate`, `test`, Helm/Kustomize contract checks and Bash syntax checks. It contains no AWS credential configuration and no apply job. It has been prepared locally, not remotely executed or pushed in this task.

## Required deployment gates

1. Run the full credentials-free workflow successfully. Fix provider/schema/mock-plan findings before making any deployment-ready claim.
2. Supply real required variables and backend settings. Confirm the role's trust/permissions, account ID, region/AZ capacity and EC2 quota, current AMI, trial dates and credit eligibility.
3. Run and review genuine bootstrap and demo plans under the deployment role. Inspect any existing state migration and all deletes/replacements.
4. Review/merge the source change and obtain a newly tested/promoted frontend image through existing CI; old image digests retain the former localhost URL.
5. After a separately approved deployment, validate cloud-init/NAT/SSM, actual data-volume mounting, K3s/Argo readiness, private API access, secrets and all4 apps.
6. Confirm DNS, issue/renew TLS, confirm SNS emails, test a public mock checkout, metrics/logs/Discord/absent-target/disk alarms, nightly shutdowns and at least one quiesced recovery exercise.

Unverified runtime points include instance/AMI availability and quotas, IAM/SCP/key-policy behavior, external registry access, Helm hook execution in K3s, live PVC binding, observed memory/log volume, certificate issuance and external Supabase/Discord credentials. Those cannot be proved by an offline plan or manifest render.
