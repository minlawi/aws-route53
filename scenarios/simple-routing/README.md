# Scenario 1: Route 53 Simple Routing

Minimal single-region baseline (`ap-southeast-1`) for testing **Route 53 Simple Routing** over a Private Hosted Zone and Transit Gateway, with strict **least-privilege Security Groups** across every tier.

## Architecture
![Simple Routing Architecture](../../assets/simple-routing.png)

## What This Scenario Solves
- **No hardcoded AWS ALB names:** Dashboard calls one clean name (`counting.internal.example.com`) instead of long, changing ALB DNS names (`internal-demo-sim-cnt-alb-....elb.amazonaws.com`).
- **Auto-updates & health-aware:** Alias `A` (`evaluate_target_health = true`) tracks ALB IP changes automatically.
- **Private only:** `internal.example.com` resolves only inside the Dashboard and Counting VPCs—invisible from the internet.

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** | `TCP/80` from `nlb_allowed_ingress_cidrs` | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting Internal ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting App SG** only |
| **Counting App SG** | `TCP/9001` from **Counting Internal ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Key Fixes in This Lab
- **`terraform destroy` failed (`ResourceInUse` on Dashboard ALB listener):** NLB keeps draining the ALB target for 300s by default, blocking listener deletion. *Fix:* set `deregistration_delay = 0` + a 30s destroy `time_sleep` before deleting the listener.
- **Dashboard App couldn't bootstrap or join SSM:** Missing outbound HTTPS rule. *Fix:* added `TCP/443 -> 0.0.0.0/0` egress via the NAT Gateway.
- **Counting EC2 booting before TGW routes converged:** `dnf` / `curl` could fail on first boot. *Fix:* added a pre-`dnf` egress-readiness wait loop in `user_data`.

## Usage
```powershell
cd scenarios/simple-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, region, tags, etc.)
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

## Verify
1. Open the `dashboard_url` output in your browser (allow 2–3 minutes for bootstrap & health checks).
2. Optional DNS/SSM check:
   ```bash
   dig +short counting.internal.example.com
   curl -s http://counting.internal.example.com:9001
   ```

## Cleanup
```powershell
terraform destroy
```
