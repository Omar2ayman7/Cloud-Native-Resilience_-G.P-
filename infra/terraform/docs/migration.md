# Migrating the old foundation

Do this only if the earlier foundation was actually applied. If it never created resources, start with empty state; there is nothing to migrate.

1. Freeze changes from the old directory. Record its workspace/backend and run `terraform state list` there. Securely back up `terraform state pull` output outside Git. Do not run two state roots against the same resources.
2. Confirm the account, Frankfurt region, AZ, resource names and CIDRs match this package. The supplied moved blocks cover the exact addresses from `FreshCart_Terraform_Foundation.zip`; inspect any locally added resources separately.
3. Create the backend in a later authorized bootstrap deployment or supply an already approved private bucket with equivalent controls. Never point a fresh empty state at already-managed infrastructure.
4. For a local old state, securely place that state as `environments/demo/terraform.tfstate` before initializing the new S3 backend, and run `terraform init -migrate-state -backend-config=backend.hcl` in the demo root. Answer the state-copy prompt only after checking source and destination. For a pre-existing remote backend, use Terraform's backend migration from its recorded backend configuration instead of copying arbitrary files.
5. Run `terraform plan` and inspect all actions. Moved resources should show address moves rather than create/destroy. Expected policy changes are removal of the two old managed SSM policy attachments, creation of custom agent policies, port32380 removal and private80 ingress addition.
6. Existing compute/storage that is absent from the baseline must be imported to the correct addresses and reviewed. Do not destroy or replace a host/data disk merely to fit this package.
7. Keep the old state backup until migration and recovery are verified. Never apply the old directory again.

Representative moves (all are included in `environments/demo/moved.tf`):

| Old address | New address |
|---|---|
| `aws_vpc.freshcart` | `module.network.aws_vpc.freshcart` |
| `aws_subnet.public` / `private` | `module.network.aws_subnet.public` / `private` |
| `aws_route.public_internet` | `module.network.aws_route.public_internet` |
| `aws_security_group.public` / `private` | `module.security.aws_security_group.public` / `private` |
| `aws_iam_role.public_ec2` | `module.identity.aws_iam_role.host["public"]` |
| `aws_iam_instance_profile.private_ec2` | `module.identity.aws_iam_instance_profile.host["private"]` |

The old attachment addresses intentionally have no move: the new inline policies are different resource types and replace the old broad permissions.

## Existing Minikube workloads and PVCs

Do not patch a bound Minikube Loki PVC from `standard` to `local-path`: its storage class is immutable. The AWS cluster has its own empty state and a new local-path PVC on the retained volume. If historical Minikube logs are needed, export/backup and restore them with Loki stopped as a separate reviewed migration. Nothing in this package silently copies local data or Supabase tables.
