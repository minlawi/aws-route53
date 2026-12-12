# Scenario 3: Cross-Region Route 53 Failover Routing

Tests **Active-Passive Route 53 Failover Routing** across two AWS Regions (`ap-southeast-1` Primary / `ap-northeast-1` Secondary) connected via **Inter-Region Transit Gateway Peering**, with strict **least-privilege Security Groups** across every tier.

## Architecture
![Failover Routing Architecture](../../assets/failover-routing.png)

## What This Scenario Solves
- **100% local performance on normal days:** All traffic stays in the Primary Region (`ap-southeast-1`) while healthy — zero cross-region latency or TGW peering data transfer.
- **Automatic Disaster Recovery (DR):** When the Primary Counting ALB has no healthy targets (`evaluate_target_health = true`), Route 53 automatically switches DNS to the Secondary Counting ALB (`ap-northeast-1`).
- **Automatic Failback:** Once Primary recovers and passes ALB health checks (`5s` interval × `2`), Route 53 automatically routes traffic back to Primary.
- **Synced counter during failover:** Uses a `PAY_PER_REQUEST` DynamoDB Global Table via DynamoDB Gateway VPC Endpoints so the count continues seamlessly when traffic shifts to Secondary.

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources:

| Security Group | Inbound Allowed | Outbound Allowed |
|---|---|---|
| **Dashboard NLB SG** | `TCP/80` from `nlb_allowed_ingress_cidrs` (your `/32` IP recommended) | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting Primary ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting Primary App SG** only |
| **Counting Primary App SG** | `TCP/9001` from **Counting Primary ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |
| **Counting Secondary ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting Secondary App SG** only |
| **Counting Secondary App SG** | `TCP/9001` from **Counting Secondary ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Usage
```powershell
cd scenarios/failover-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars: set aws_profile, private_zone_name, Owner, and nlb_allowed_ingress_cidrs (e.g. ["<your-ip>/32"])
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

## Verify (Failover & Failback Test)
1. Open `dashboard_url` in your browser (allow 3–4 minutes for cross-region bootstrap and target health). Confirm responses come from the **Primary** region (`ap-southeast-1`).
2. Get the ready-to-run SSM stop/start commands (formatted with single quotes `'commands=...'` for clean copy-paste in Windows PowerShell):
   ```powershell
   terraform output testing_commands
   ```
3. **Trigger Failover:** Run `stop_counting_primary` from `testing_commands`.
   - ALB marks the Primary target unhealthy in ~10s (`5s` interval × `2` checks), and Route 53 fails over to **Secondary** (`ap-northeast-1`) within ~40–70s (60s ELB Alias TTL).
   - Confirm the counter keeps incrementing from the synced DynamoDB value.
4. **Trigger Failback:** Run `start_counting_primary` from `testing_commands`.
   - Within ~40–70s after Primary passes 2 health checks, traffic returns to **Primary** (`ap-southeast-1`).

## Cleanup
```powershell
terraform destroy
```
