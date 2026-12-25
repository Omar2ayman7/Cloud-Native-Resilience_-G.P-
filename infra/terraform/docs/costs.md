# One-month cost model and credit limits

Rate checks: **21 December 2026**, Frankfurt Linux/shared On-Demand, using the official AWS regional price-list CSV (EC2 and EBS) and VPC pricing (IPv4). The selected EC2 price rows are retained in `pricing-evidence.json`. Prices are estimates in USD before taxes; recheck at deployment. Promotional-credit eligibility, expiry, account plan and available balance were not accessible and have not been assumed.

## Planned operating pattern

31 days maximum. Node09:00–21:00 =372 running hours. Edge08:55–21:10 =379.75 running hours. The EIP and all44GiB EBS remain allocated overnight.

| Item | Verified rate | Modeled quantity | Estimate |
|---|---:|---:|---:|
| `m7i-flex.large` node | $0.11471/hour | 372h | $42.67 |
| `t3.micro` edge, Standard credits | $0.012/hour | 379.75h | $4.56 |
| 8+24+12GiB single-AZ gp3 | $0.0952/GiB-month | 44GiB | $4.19 per normalized month |
| One public IPv4/EIP | $0.005/hour | 744h | $3.72 |
| **Architecture's core estimate** | | | **$55.14** |

The drawing's $55.14 is reproduced with one normalized EBS month. Conservatively prorating31days against30days puts core usage at approximately **$55.28**. AWS bills EBS by provisioned storage/time, and an actual trial crossing months may prorate differently. Reserve the drawing's **$10 usage allowance** on top: approximately **$65.3** before taxes and unmodeled usage. The allowance is a planning buffer, not a guarantee.

**Running both hosts24h/day for31days costs about $102.3 for core resources alone**, before snapshots, alarms, S3, transfer and taxes. Daily stops are essential to the credit model. Neither an $80 budget nor a schedule expiry is a hard spending cap.

## Charges outside the core model

- **EBS snapshots:** charged for stored snapshot data and retained incremental blocks. Operator-created protected snapshots are not deleted by Terraform. Avoid an unbounded snapshot chain; keep only explicitly required, tested recovery points.
- **CloudWatch:** two standard EC2 status alarms. No EC2 detailed monitoring, custom metric agent or CloudWatch Logs ingestion is introduced. Existing account alarms/logs still count toward the gross budget.
- **SNS:** email notification usage; actual eligibility/free allowances depend on the account.
- **S3:** state objects, lock requests, stored noncurrent versions and requests. Every retained state version remains stored until explicitly deleted. SSE-S3 avoids a new customer-managed KMS key charge.
- **Data transfer:** internet egress and service-specific transfer may be billable. Same-AZ layout avoids deliberate cross-AZ traffic, but does not eliminate internet transfer. Image downloads, application responses and repeated rebuilds should be measured. Do not assume all advertised free allowances remain unused on this account.
- **Scheduler/Budgets:** scheduled invocations and billing features follow their service pricing/free allowances. This design uses two daily schedules and one ordinary cost budget, not paid automated budget actions.
- **Parameter Store/KMS:** use Standard SecureStrings and the AWS-managed SSM key. Advanced parameters, high-throughput API options or a customer-managed key would change costs and are not enabled.
- **Taxes, support plans, untagged/shared services, existing resources and resources in other regions** can exhaust the balance. Credits may not cover all charges. The budget is intentionally account-wide and includes tax/support while excluding credits/refunds.
- **External services:** DuckDNS, Let's Encrypt, GitHub Actions/GHCR and Supabase have their own terms/limits. Any paid usage there is **outside AWS promotional credits**.

## Cost controls actually implemented

1. Exactly two hosts in one AZ; fixed diagram sizes. No EKS control plane, NAT Gateway, ALB, RDS, Route53 zone, VPC endpoints or in-AWS build runner.
2. Edge T3 **Standard** CPU credits: no Unlimited surplus-credit charges. Sustained edge load can throttle; it is not a high-throughput NAT appliance.
3. Native K3s/Argo/local-path; three modest gp3 volumes with baseline performance. No extra provisioned IOPS/throughput or CSI-backed volume per service.
4. Two UTC-expiring schedules evaluated in `Africa/Cairo`, fixed windows off; node21:00 then edge21:10. Manual starts only. Verify actual stops and do not start after trial expiry.
5. Monthly **$80 gross account-wide budget**, absolute ACTUAL notices at **$40,$64,$80**, with supplied email recipients.
6. Loki72h retention and5GiB requested PVC; ephemeral Prometheus/Grafana history; bounded component resources and disk alerts.
7. Explicit teardown/retained-artifact inventory in the operations guide. Stopped EC2 still leaves EBS and EIP charges.

## Team spending rule

Review gross costs and remaining credit **before every start**. Sum spend across the entire trial even if it crosses two calendar months. At $80, stop new starts and investigate; notifications can lag. Verify the final stop before schedule expiry. Delete only reviewed resources after exporting evidence/state, then audit all regions and retained EIPs, volumes, snapshots and bucket versions. Do not extend the trial merely by editing dates without a new budget/credit review.

Sources:
- https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/eu-central-1/index.csv
- https://aws.amazon.com/ec2/pricing/on-demand/
- https://aws.amazon.com/ebs/pricing/
- https://aws.amazon.com/vpc/pricing/
- https://aws.amazon.com/cloudwatch/pricing/
- https://aws.amazon.com/sns/pricing/
- https://aws.amazon.com/s3/pricing/
- https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_budgets_CostTypes.html
