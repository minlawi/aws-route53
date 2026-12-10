# Scenario 1: Route 53 Simple Routing

Minimal single-region baseline (`ap-southeast-1`) for testing **Route 53 Simple Routing** over a Private Hosted Zone and Transit Gateway.

## Architecture
```text
User ─► Public NLB (TCP/80) ─► Internal ALB (HTTP/80) ─► Dashboard App (:9002)
Dashboard App ─► http://counting.internal.helloklaus.xyz:9001 (Simple Alias A)
              ─► TGW ─► Counting Internal ALB (HTTP/9001) ─► Counting App (:9001)
Counting egress ─► TGW ─► Dashboard NAT GW ─► IGW
```

## What This Scenario Solves & Real Fixes
**What Route 53 solves (simple):**
- **No hardcoded AWS ALB names:** Dashboard calls one clean name (`counting.internal.helloklaus.xyz`) instead of long, changing ALB DNS names (`internal-demo-sim-cnt-alb-....elb.amazonaws.com`).
- **Auto-updates & health-aware:** Alias `A` (`evaluate_target_health = true`) tracks ALB IP changes automatically and costs \$0 for queries to AWS ELBs.
- **Private only:** `internal.helloklaus.xyz` resolves only inside the Dashboard and Counting VPCs—invisible from the internet.

**Real issues we hit & fixed in this lab:**
- **`terraform destroy` failed (`ResourceInUse` on Dashboard ALB listener):** NLB keeps draining the ALB target for 300s by default, blocking listener deletion. *Fix:* set `deregistration_delay = 0` + a 30s destroy `time_sleep` before deleting the listener.
- **Dashboard App couldn't bootstrap or join SSM:** Missing outbound HTTPS rule. *Fix:* added `TCP/443 -> 0.0.0.0/0` egress via the NAT Gateway.
- **Counting EC2 booting before TGW routes converged:** `dnf` / `curl` could fail on first boot. *Fix:* added a pre-`dnf` egress-readiness wait loop in `user_data`.

## Usage
```powershell
cd c:\Users\Lawi\Desktop\aws\terraform\scenarios\simple-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, region, tags, etc.)
..\..\terraform.exe init
..\..\terraform.exe validate
..\..\terraform.exe plan -out tfplan
..\..\terraform.exe apply tfplan
```

## Verify
1. Open the `dashboard_url` output in your browser (allow 2–3 minutes for bootstrap & health checks).
2. Optional DNS/SSM check:
   ```bash
   dig +short counting.internal.helloklaus.xyz
   curl -s http://counting.internal.helloklaus.xyz:9001
   ```

## Cleanup
```powershell
..\..\terraform.exe destroy
```
