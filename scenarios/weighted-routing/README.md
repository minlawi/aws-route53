# Scenario 2: Cross-Region Route 53 Weighted Routing

Tests **Route 53 Weighted Routing** across two AWS Regions (`ap-southeast-1` 80% / `ap-northeast-1` 20%) connected via **Inter-Region Transit Gateway Peering**, with DynamoDB counter sync and strict **least-privilege Security Groups** across every tier.

## Architecture
![Weighted Routing Architecture](../../assets/weighted-routing.png)

- [Interactive Traffic Flow Diagram (Excalidraw)](https://app.excalidraw.com/s/1GkvF5YK7dJ/9pcBXYW6hiX)

## What This Scenario Solves
- **Safe traffic splitting (80/20):** Splits traffic between Singapore (`counting-v1`, weight `80`) and Tokyo (`counting-v2`, weight `20`) in DNS with zero app changes.
- **Instant traffic drain (`weight = 0`):** Setting `counting_v2_weight = 0` shifts 100% of traffic back to Singapore while keeping Tokyo warm. *(Note: never set **all** records to `0`, or Route 53 splits traffic equally across them.)*
- **Internal health checks without public probes:** `evaluate_target_health = true` checks internal ALB health directly (public Route 53 probes cannot reach `10.x` private IPs).
- **Synced counter across Regions:** Uses a `PAY_PER_REQUEST` DynamoDB Global Table via free Gateway VPC Endpoints so both Regions return a consistent, incrementing count.

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** | `TCP/80` from `nlb_allowed_ingress_cidrs` (your `/32` IP recommended) | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting v1 ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting v1 App SG** only |
| **Counting v1 App SG** | `TCP/9001` from **Counting v1 ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |
| **Counting v2 ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting v2 App SG** only |
| **Counting v2 App SG** | `TCP/9001` from **Counting v2 ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Key Fixes in This Lab
- **Synced counter + `/health` endpoint:** Replaced the in-memory demo binary with a stateless Python + DynamoDB Global Table service so counts stay synced across Regions and ALB health checks don't increment the counter.
- **Free DynamoDB Gateway VPC Endpoint:** Keeps EC2-to-DynamoDB traffic local and private off the NAT Gateway; AWS replicates cross-region privately over the AWS Backbone.
- **Greenfield plan fix (`attach_to_role`):** Added a static boolean in `modules/dynamodb-global-table` so `count` resolves cleanly at plan time before IAM roles exist.
- **Faster failover detection:** Tuned ALB health checks to `5s` interval / `2s` timeout / `2` thresholds (10s detection, ~40–70s total with Route 53's 60s ELB Alias TTL).
- **AWS SG description & first-time IAM notes:** Avoided `<` and `>` in SG rule descriptions and noted the one-time propagation delay on `AWSServiceRoleForDynamoDBReplication`.

## Usage
```powershell
cd scenarios/weighted-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, private_zone_name, Owner, weights, etc.)
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

## Verify
1. Open `dashboard_url` in your browser (allow 3–4 minutes for Tokyo cross-region bootstrap and target health).
2. Connect to Dashboard via `ssm_session_commands.dashboard` and query over multiple TTL windows (60s Alias TTL):
   ```bash
   for i in $(seq 1 20); do
     curl -s http://counting.internal.example.com:9001 | tr -d '\n'
     echo ""
     sleep 1
   done
   ```
3. **Failover & sync test:** Run `terraform output testing_commands` (formatted with single quotes `'commands=...'` for clean copy-paste in Windows PowerShell) to stop/start `counting_v1` or `counting_v2`, and verify the dashboard continues reading the synced DynamoDB counter.
4. **Canary drain test:** Set `counting_v2_weight = 0` in `terraform.tfvars` and run `terraform apply`.

## Cleanup
```powershell
terraform destroy
```
