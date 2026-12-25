# FreshCart AWS trial infrastructure

This implementation follows **all nine pages** of `FreshCart-Complete-Editable(1).drawio`, reviewed against repository commit `aee59a55cc0aa65a9701e85a505054fbab9a6783` and the earlier `FreshCart_Terraform_Foundation.zip`.

**No AWS resources have been created. No `terraform apply` has been run.** See [validation.md](docs/validation.md) for the exact checks and remaining gates. Do not treat an offline render or mocked plan as a successful AWS deployment.

A complete file inventory is in [project-structure.txt](docs/project-structure.txt).

## Layout

| Location | Responsibility |
|---|---|
| `bootstrap/` | Private, encrypted, versioned S3 state bucket; initially local bootstrap state |
| `environments/demo/` | Required inputs, S3 native locking, provider role assumption, module wiring, outputs, legacy address moves |
| `modules/network/` | VPC, independent subnets, IGW, route tables |
| `modules/security/` | Edge HTTP/HTTPS; private HTTP only from edge SG; no SSH/API/NodePorts |
| `modules/identity/` | Separate SSM instance roles and a scoped federated operator role |
| `modules/compute/` | Preserved ENIs/EIP, two EC2 hosts, encrypted roots and retained 12 GiB data volume |
| `modules/operations/` | Two status alarms, SNS email, two expiring Cairo stop schedules, $80 gross budget |
| `scripts/` | Explicit SSM bootstrap, manual secret provisioning, TLS enrollment, start and snapshot procedures |
| `../../deploy/aws/` | Four Argo Applications, Kustomize overlays, Helm overrides, alert additions |
| `docs/` | Architecture mapping, migration, IAM prerequisites, cost model, operations and validation |
| `.github/workflows/terraform-validate.yml` at repository root | Credentials-free validation; no AWS deployment |

Terraform owns AWS infrastructure. The pinned, operator-run bootstrap installs K3s and Argo CD. After handoff, **Argo CD owns applications and observability**, matching Detail 03. Terraform does not connect a Kubernetes provider to a private API during planning and does not run provisioning commands as side effects.

## Fixed architecture

Frankfurt `eu-central-1`, AZ `eu-central-1a`; VPC `10.0.0.0/16`; public `10.0.1.0/24`; private `10.0.2.0/24`.

- Edge: `t3.micro`, **Standard** CPU credits, `10.0.1.10`, 8 GiB gp3; NGINX, Certbot and NAT on the same host.
- Node: `m7i-flex.large`, `10.0.2.10`, hostname `freshcart-node`, 24 GiB gp3 root; single-node K3s with **Traefik + ServiceLB on private port 80**.
- Data: retained encrypted 12 GiB gp3; K3s server state and local-path storage. Loki requests 5 GiB / 72 hours. Prometheus and Grafana history is ephemeral.
- External Supabase HTTPS Data API; mock payments. Seven digest-pinned images / seven HPAs, six metrics endpoints.
- Default domain: `freshcart-store.duckdns.org`. External DuckDNS is not an AWS Route 53 zone; no hosted zone or NAT Gateway is introduced.
- Stop node 21:00, edge 21:10 `Africa/Cairo`. **No scheduled starts**. Schedules expire at the supplied trial end.

Both hosts use a pinned Canonical Ubuntu 24.04 amd64 AMI. The final drawing explicitly specifies Ubuntu on the node; the same image on the edge is an implementation choice that keeps package/bootstrap behavior consistent. The AMI ID remains required and is checked against Canonical ownership/name/architecture.

## Tools

Use Terraform 1.17.3 (configuration supports >=1.11,<2), AWS provider **6.50.0** with committed lock files, AWS CLI v2, Session Manager plugin, Bash, Git, jq, kubectl 1.37.4, Helm 4.3.3. Python + PyYAML 6.0.3 are needed only for the offline manifest contract checks. WSL Ubuntu is suitable.

Pinned runtime versions/checksums are in `scripts/versions.env`: K3s `v1.37.4+k3s1`, Argo CD `v3.6.7`. The three chart versions are the exact versions already in the repository: kube-prometheus-stack `96.6.0`, Loki `21.6.5`, Alloy `1.16.0`.

## 1. Fill deployment inputs later

Copy each `.example` file to the matching untracked file. Never put AWS access keys in any file here.

```bash
cd infra/terraform
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
cp environments/demo/terraform.tfvars.example environments/demo/terraform.tfvars
cp environments/demo/backend.hcl.example environments/demo/backend.hcl
```

| Required value | Where to provide it | How to obtain it |
|---|---|---|
| Account ID | Both `terraform.tfvars` files | `aws sts get-caller-identity --query Account --output text` after SSO login |
| Existing deployment role ARN | Both tfvars files AND `environments/demo/backend.hcl` | Account administrator; permissions and trust requirements in [iam.md](docs/iam.md) |
| Yasser/Khaled trusted principal ARNs | Demo `operator_principal_arns` | Existing federated IAM role ARNs; IAM users are not created |
| Notification emails | Demo `notification_emails` | Team/account-owner addresses; confirm SNS email subscriptions later |
| Certbot email | Demo `certbot_email` | Team contact for certificate registration |
| Start / end | Demo `trial_start`, `trial_end` | UTC RFC3339 ending `Z`; positive period <=31 days; end after the final Cairo 21:10 shutdown |
| Pinned Ubuntu AMI | Demo `ubuntu_ami_id` | Read-only lookup below |
| Unique state bucket | Bootstrap `state_bucket_name`, then backend `bucket` | Lowercase name unique globally, normally including account ID |

Use temporary credentials from IAM Identity Center/SSO or another approved federated login. The AWS provider assumes `deployment_role_arn`; the S3 backend separately assumes the role in `backend.hcl`.

Read-only AMI lookup (select and record the returned ID, do not use a moving “latest” AMI in Terraform):

```bash
aws ec2 describe-images --region eu-central-1 --owners 099720109477 \
  --filters 'Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*' \
            'Name=architecture,Values=x86_64' 'Name=state,Values=available' \
  --query 'sort_by(Images,&CreationDate)[-1].{Id:ImageId,Name:Name,Created:CreationDate}'
```

Check `m7i-flex.large` availability, vCPU quota, credit expiration/eligible services and the account's gross current spend before deployment. These are account-specific checks, not facts established by offline validation.

## 2. Offline initialization and validation — no AWS credentials

From repository root:

```bash
terraform fmt -recursive -check infra/terraform
terraform -chdir=infra/terraform/bootstrap init -backend=false
terraform -chdir=infra/terraform/bootstrap validate
terraform -chdir=infra/terraform/bootstrap test
terraform -chdir=infra/terraform/environments/demo init -backend=false
terraform -chdir=infra/terraform/environments/demo validate
terraform -chdir=infra/terraform/environments/demo test
bash infra/terraform/scripts/validate-manifests.sh
```

Tests use `mock_provider "aws"` and `command = plan`, with fake IDs in test fixtures only. They do not create AWS resources. The checked-in CI workflow runs these same checks without AWS credentials.

## 3. Real bootstrap plan — read-only AWS access

Only after replacing the bootstrap placeholders:

```bash
aws sso login --profile YOUR_SSO_PROFILE
export AWS_PROFILE=YOUR_SSO_PROFILE
terraform -chdir=infra/terraform/bootstrap init -reconfigure
terraform -chdir=infra/terraform/bootstrap validate
terraform -chdir=infra/terraform/bootstrap plan -input=false -out=bootstrap.tfplan
terraform -chdir=infra/terraform/bootstrap show -no-color bootstrap.tfplan
```

Stop for review. The S3 bucket must exist before the demo's S3 backend can initialize. This project does not automatically apply the bootstrap plan. An authorized operator must create it in a later, separately approved deployment step.

Keep bootstrap state private. After the bucket exists, replace its `backend "local"` block with the following and use `terraform init -migrate-state` for **that root only**:

```hcl
backend "s3" {
  bucket       = "YOUR_CREATED_STATE_BUCKET"
  key          = "freshcart/bootstrap/terraform.tfstate"
  region       = "eu-central-1"
  encrypt      = true
  use_lockfile = true
  assume_role = {
    role_arn = "YOUR_EXISTING_DEPLOYMENT_ROLE_ARN"
  }
}
```

Never upload state into Git. No secret parameter values are managed by Terraform, but state still contains infrastructure identifiers and must remain private. State bucket versions are retained; they must be explicitly retired at trial cleanup.

## 4. Real demo plan — no apply

After the state bucket is available and backend access is granted:

```bash
terraform -chdir=infra/terraform/environments/demo init -reconfigure -backend-config=backend.hcl
terraform -chdir=infra/terraform/environments/demo validate
terraform -chdir=infra/terraform/environments/demo plan -input=false -out=demo.tfplan
terraform -chdir=infra/terraform/environments/demo show -no-color demo.tfplan
```

If an older foundation was applied, follow [migration.md](docs/migration.md) **before** this step; use migration instead of `-reconfigure` when moving the existing state. A normal plan can read AWS and obtain a state lock, but it does not create the infrastructure. Plan files are private and ignored by Git.

Review instance types, EBS sizes, both preserved ENIs, SG sources, role trust, SNS recipients, trial dates, the budget and all removals/replacements. The protected volume/ENIs/EIP intentionally block accidental destruction.

## 5. After a separately approved deployment

Follow [operations.md](docs/operations.md), in order: inspect host boot and SSM; point DNS to the output EIP; bootstrap K3s/Argo using a reviewed Git commit; establish the private API tunnel; manually provision parameter-backed Kubernetes Secrets; apply the four Argo Applications; issue/renew TLS; confirm SNS subscriptions and test a complete mock checkout, monitoring, logs and recovery.

The frontend code in this change must pass the existing CI and receive a **new promoted image digest** before the public demo. The old checked-in frontend digest was built with a localhost API URL. No new digest is invented, built or published by this offline infrastructure work.
