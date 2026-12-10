# Scenario 2: Cross-Region Route 53 Weighted Routing

Tests **Route 53 Weighted Routing** across two AWS Regions (`ap-southeast-1` 80% / `ap-northeast-1` 20%) connected via **Inter-Region Transit Gateway Peering**, with centralized NAT egress through the primary region.

## Architecture
```text
User ─► Public NLB (TCP/80) ─► Internal ALB (HTTP/80) ─► Dashboard App (:9002, ap-southeast-1)
Dashboard App ─► http://counting.internal.helloklaus.xyz:9001 (Weighted Alias A)
  ├── Weight 80 (80%) ─► SG TGW (ASN 64512) ─► Counting v1 ALB (:9001) ─► EC2 (10.30.0.0/16)
  └── Weight 20 (20%) ─► SG TGW ══(Inter-Region Peering)══► TYO TGW (ASN 64513)
                                                               ─► Counting v2 ALB (:9001) ─► EC2 (10.40.0.0/16)
Centralized Egress:
  Counting v1 & v2 (0.0.0.0/0) ─► TGW (Peering) ─► Dashboard NAT GW ─► IGW
```

## What This Scenario Solves & Real Fixes
**What Weighted Routing + TGW Peering solves (simple):**
- **Safe traffic splitting (80/20):** Splits traffic between Singapore (`counting-v1`, weight `80`) and Tokyo (`counting-v2`, weight `20`) in DNS with zero app changes—ideal for canary or cross-region migration.
- **Instant rollback (`weight = 0`):** Setting `counting_v2_weight = 0` drains Tokyo immediately while keeping it warm. *(Gotcha: never set **all** records to `0`, or Route 53 splits traffic equally across all of them.)*
- **Internal health checks without public probes:** `evaluate_target_health = true` checks internal ALB health directly (public Route 53 probes cannot reach `10.x` private IPs).
- **1 TGW per Region + Peering (instead of AWS RAM):** TGW is Regional and RAM only shares within the same Region; peering connects Singapore (`64512`) and Tokyo (`64513`) over the encrypted AWS backbone while sharing Singapore's single NAT Gateway.

**Real issues we hit & fixed in this lab:**
- **Unsynced counter across Regions:** Local RAM counter jumped between Singapore and Tokyo values. *Fix:* replaced the demo binary with a stateless Python service + `PAY_PER_REQUEST` **DynamoDB Global Table** (~\$0 lab cost) + a dedicated `/health` endpoint so ALB checks don't increment the counter.
- **EC2 → DynamoDB traffic traversing NAT GW:** Without a VPC endpoint, Counting EC2 API calls to `dynamodb.<region>.amazonaws.com` routed out via the NAT Gateway (and Tokyo hairpinned back to Singapore). *Fix:* added a free **DynamoDB Gateway VPC Endpoint** (`pl-xxxx -> vpce-xxxx` in each Counting Private RT) so EC2 → DynamoDB stays local and private, while cross-region Global Table replication runs privately over the AWS Global Backbone via `AWSServiceRoleForDynamoDBReplication`.
- **Greenfield `Invalid count argument` on `terraform plan`:** `count = var.attach_to_role_name != null ? 1 : 0` in `modules/dynamodb-global-table` depended on a role name only known after apply. *Fix:* added static boolean `attach_to_role` (`default = false`, set `true` in this scenario) so `count` resolves at plan time.
- **Slow ALB failover detection (~102s total recovery):** Default ALB health check (`15s` interval × `3` unhealthy = 45s detection) plus Route 53's fixed `60s` ELB Alias TTL delayed failover. *Fix:* tuned ALB health checks to `5s` interval / `2s` timeout / `2` thresholds (10s detection), cutting typical failover to ~40s (~70s worst case).
- **SG `InvalidParameterValue` on apply:** AWS forbids `<` and `>` in Security Group rule descriptions. *Fix:* removed `->` from rule descriptions.
- **First-time Global Table `AccessDeniedException`:** One-time IAM propagation delay on the auto-created `AWSServiceRoleForDynamoDBReplication` role. *Fix:* re-running `terraform apply` succeeded once the role propagated (never recurs once the role exists).

## Traffic Flow Diagram
- [Phase 1 & Phase 2 Traffic Flow (Excalidraw)](https://app.excalidraw.com/s/1GkvF5YK7dJ/9pcBXYW6hiX)

## Usage
```powershell
cd c:\Users\Lawi\Desktop\aws\terraform\scenarios\weighted-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, regions, weights, etc.)
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

## Verify
1. Open `dashboard_url` in your browser (allow 3–4 minutes for Tokyo cross-region bootstrap & target health).
2. Connect to Dashboard via `ssm_session_commands.dashboard` and query over multiple TTL windows (60s Alias TTL):
   ```bash
   for i in $(seq 1 20); do
     curl -s http://counting.internal.helloklaus.xyz:9001 | tr -d '\n'
     echo ""
     sleep 1
   done
   ```
3. **Failover & sync test:** Run `terraform output testing_commands` to get ready-to-run SSM stop/start commands for `counting_v1` and `counting_v2`, then verify the dashboard continues reading the synced DynamoDB counter.
4. **Canary drain test:** Set `counting_v2_weight = 0` in `terraform.tfvars` and run `terraform apply`.

## Cleanup
```powershell
terraform destroy
```
