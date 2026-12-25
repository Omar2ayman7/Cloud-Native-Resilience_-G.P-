# Role-based access prerequisites

No IAM users or long-lived access keys are created. The deployment role already exists and its ARN is required in the bootstrap/demo inputs. An account administrator must configure its trust for the team's existing SSO/federated principals. The user's request to defer account-specific values is preserved.

## Roles created by Terraform

| Role | Trust / permissions |
|---|---|
| `freshcart-public-ec2-role` | EC2 trust, SSM agent/control-channel permissions; explicit deny on application parameter reads |
| `freshcart-private-ec2-role` | Independent EC2 trust/profile, same narrow agent permissions and deny |
| `freshcart-operator` | Only supplied operator principal ARNs; 1h sessions; tagged demo host sessions/commands/start/stop, three parameter paths under `/freshcart/demo/*`, SSM-context KMS operations, tagged protected snapshot creation, read-only status/billing |
| `freshcart-scheduler-stop` | Scheduler service + source-account/group restriction; only `ec2:StopInstances` on the two instance ARNs |

The operator role is an administrator of the two demo hosts and Kubernetes through SSM. It has no general IAM administration, no instance termination, no snapshot deletion and no Terraform state access. AWS service APIs that do not support resource-level permissions (agent channels, describe/list/billing) use `Resource: "*"`; other statements are constrained by ARNs/tags/context. Trust does not itself grant the caller `sts:AssumeRole`; the caller's existing federated permission set must also allow the target operator/deployment role.

The instance roles intentionally do not attach `AmazonSSMManagedInstanceCore`, whose policy includes `ssm:GetParameter`/`GetParameters`. Custom core agent actions suffice for the session/Run Command flows here; unrelated Patch Manager/Distributor/S3-output workflows are not provisioned.

## Existing deployment role: administrator review

The deployment role is powerful enough to provision infrastructure, but it should be scoped to the listed FreshCart resources. Do not give the CI workflow AWS credentials: the GitHub workflow only builds/promotes images and validates offline. Use short-lived operator authentication for Terraform.

Provide the administrator this list together with the reviewed Terraform plan; use resource ARNs and project/environment tags where each AWS API supports them. Creating/tagging resources and describe/list APIs have different resource-level authorization rules, so do not attach one indiscriminate `Action: "*"` policy.

| Service | Required capabilities and scope |
|---|---|
| EC2/VPC | Read AMIs, instances, types/offerings, networks, volumes, tags; create/manage this VPC, two subnets, IGW, two route tables/routes/associations, two SGs, two ENIs, one EIP, two instances and their EBS volumes/attachment; `eu-central-1` only; tag new resources `Project=FreshCart`, `Environment=demo` |
| IAM | Create/get/update/delete/inline-policy management for the four named roles above; two `freshcart-*-ec2-profile` instance profiles; legacy SSM attachment removal during migration; restrict to those role/profile ARNs |
| PassRole | Only the two EC2 roles with `iam:PassedToService=ec2.amazonaws.com`, and the scheduler role with `iam:PassedToService=scheduler.amazonaws.com`; **not** arbitrary account roles |
| S3 bootstrap | Create/configure/get the single named state bucket's versioning, encryption, ownership controls, public-access block, policy and tags; no broad account-wide object access |
| S3 state | `ListBucket` scoped to `freshcart/*`; `GetObject`/`PutObject` for bootstrap/demo state and lock paths; `DeleteObject` only for `.tflock` objects. Bootstrap outputs an exact bucket-specific policy. Backend and provider authentication are separate |
| SNS | Manage only `freshcart-operations` and its email subscriptions/topic policy |
| CloudWatch | Manage the two `freshcart-*-status-check` alarms; describe/list needed by the provider |
| Scheduler | Manage `freshcart-trial` group and its two `freshcart-stop-*` schedules; read/tag as needed |
| Budgets | Manage/read `freshcart-monthly-gross` and its three notifications; account owner may need to enable billing IAM access |

AWS policy evaluation, SCPs, permission boundaries and quotas can only be confirmed in the real account. Before applying, run the genuine plan under the intended role and have the administrator resolve denied actions without widening unrelated access. Preserve a separate controlled recovery/cleanup path for intentional retirement of retained volumes/snapshots/state versions.

## Parameter and KMS handling

The operator manually creates Standard SecureStrings using AWS-managed `alias/aws/ssm`. Terraform neither reads nor writes their plaintext and does not create a billable customer-managed KMS key. The operator KMS statement restricts use through regional SSM with `/freshcart/demo/*` encryption context. The managed key's account-level access semantics are not a replacement for parameter IAM scoping.

Official references:
- https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonSSMManagedInstanceCore.html
- https://developer.hashicorp.com/terraform/language/backend/s3
- https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_passrole.html
- https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-sessions-start.html
