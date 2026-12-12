# Scenario 4: Multi-Region Route 53 Latency-Based Routing

Tests **Public Route 53 Latency-Based Routing** across two distant AWS Regions (`ap-southeast-1` Singapore and `us-east-1` N. Virginia) using **automated Cloudflare `NS` subdomain delegation**, with both regional Dashboards sharing one **Counting VPC** (`10.30.0.0/16`) over **Inter-Region Transit Gateway Peering**.

## Architecture
![Latency-Based Routing Architecture](../../assets/latency-routing.png)

- **All ALBs remain strictly internal-facing** (`Public NLB -> Internal ALB -> Private EC2`).
- **Shared Counting backend:** Both regional Dashboards resolve `counting.<private_zone_name>` via the Private Hosted Zone and reach the shared Counting ALB over TGW / TGW Peering.
- **Built-in Latency Dashboard UI:** Displays the served AWS Region/AZ, live Counter + Counting hostname, **Browser → Dashboard latency (`ms`)**, and **Dashboard → Counting TGW latency (`ms`)**.

## What This Scenario Solves
- **Lowest-latency user routing:** Route 53 automatically sends users in Asia to Singapore (`ap-southeast-1`) and users in North America to US East (`us-east-1`).
- **Clean subdomain delegation:** Keeps your root domain on Cloudflare while delegating only `lat.<parent_domain>` to Route 53 via 4 automated `NS` records.
- **Built-in health failover:** `evaluate_target_health = true` checks each regional Public NLB → Internal ALB → EC2 chain; if your nearest region goes down, Route 53 shifts you to the healthy region.
- **Real-world latency takeaway:** Route 53 Latency optimizes **Browser → Regional Public NLB**, while the **Dashboard → Counting (`ms`)** metric shows that a single-region backend still adds cross-region TGW Peering latency for distant users (solved in production by also replicating the backend + DynamoDB Global Tables as in Phases 2–3).

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources across all 3 VPCs:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** *(both Regions)* | `TCP/80` from `nlb_allowed_ingress_cidrs` | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** *(both Regions)* | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** *(both Regions)* | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting Internal ALB SG** *(Primary Region)* | `TCP/9001` from Primary & Secondary Dashboard private `/24` subnets only | `TCP/9001` to **Counting App SG** only |
| **Counting App SG** *(Primary Region)* | `TCP/9001` from **Counting Internal ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Key Fixes in This Lab
- **Tuned NLB/ALB health checks (`5s × 2` on `/health`):** Reduced failover detection from 90s (`30s × 3`) to 10s and prevented health probes from hitting `/` and incrementing the live counter.
- **AWS NLB Fail Open vs. Route 53 failover:** Raw NLB DNS fails open (`502`/`503`) when all targets are unhealthy, while Route 53 automatically shifts `dashboard.lat.<parent_domain>` to the healthy Region.

## Usage
1. Export your Cloudflare API token (needs `Zone:DNS:Edit` permission for `parent_domain`):
   ```powershell
   $env:CLOUDFLARE_API_TOKEN = "<your-cloudflare-api-token>"
   ```
2. Copy and edit `terraform.tfvars`:
   ```powershell
   cd scenarios/latency-routing
   Copy-Item terraform.tfvars.example terraform.tfvars
   # Edit terraform.tfvars: set aws_profile, parent_domain, cloudflare_zone_id, Owner
   terraform init
   terraform validate
   terraform plan -out tfplan
   terraform apply tfplan
   ```

## Verify
1. **Browser check:** Open `public_url` (`http://dashboard.lat.<parent_domain>`). Allow 3–4 minutes for bootstrap, TGW peering, and health checks. Confirm the Dashboard UI shows your nearest Region (`Singapore (ap-southeast-1)`), a low **Browser → Dashboard** latency (`ms`), a low **Dashboard → Counting** latency (`ms`), and a live incrementing counter.
2. **Global latency check:** Enter `dashboard.lat.<parent_domain>` on [dnschecker.org](https://dnschecker.org) (`A` record) — Asian resolvers return Singapore's NLB IP while US resolvers return `us-east-1`'s NLB IP. You can also open `regional_nlb_urls.secondary` directly to compare the higher Browser & TGW `ms` latency from US East.
3. **Health failover test:** Run `terraform output testing_commands` and execute `stop_primary_app` in PowerShell:
   - NLB/ALB health checks are tuned to `5s × 2` (`10s` detection on `/health`), and Route 53 uses a 60s ELB Alias TTL. Wait ~60–75 seconds, run `ipconfig /flushdns` (if testing from Windows), and open `public_url` in an Incognito/Private window to avoid stale browser DNS/keep-alive cache — traffic shifts automatically to the Secondary Dashboard (`us-east-1`), which continues talking to the shared Counting backend over TGW Peering.
   - Run `start_primary_app` to restore your nearest Region.

## Cleanup
```powershell
terraform destroy
```
