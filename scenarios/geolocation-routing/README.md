# Scenario 5: Multi-Region Route 53 Geolocation Routing

Tests **Public Route 53 Geolocation Routing** across two AWS Regions (`ap-southeast-1` for `SG`, `us-east-1` for `US`, plus the mandatory `*` Default record) using **automated Cloudflare `NS` subdomain delegation** (`geo.<parent_domain>`), with both regional Dashboards sharing one **Counting VPC** (`10.30.0.0/16`) over **Inter-Region Transit Gateway Peering**.

## Architecture
```text
Internet User ─► Cloudflare (parent_domain) ─(4 NS records)─► AWS Route 53 (geo.<parent_domain>)
                                                                 │
                     ┌──── Geolocation Policy ───────────────────┴─────────────────────────────┐
                     │ Country = SG                              │ Country = US & * (Default)  │
                     ▼                                           ▼                             │
        [Primary: ap-southeast-1]                   [Secondary: us-east-1]
        Public NLB (TCP/80)                         Public NLB (TCP/80)
          └─► Internal ALB (:80) ─► Dashboard (:9002) └─► Internal ALB (:80) ─► Dashboard (:9002)
                                       │                                              │
                                       ▼                                              ▼
                                 [Primary TGW (64512)] ◄══════(TGW Peering)══════► [Secondary TGW (64513)]
                                       │
                                       ▼
                        [Counting VPC (10.30.0.0/16, ap-southeast-1)]
                        Internal ALB (:9001) ─► Counting EC2 (:9001)
```

- **All ALBs remain strictly internal-facing** (`Public NLB -> Internal ALB -> Private EC2`).
- **Shared Counting backend:** Both regional Dashboards resolve `counting.<private_zone_name>` via the Private Hosted Zone and reach the shared Counting ALB over TGW / TGW Peering.

## What This Scenario Solves
- **Country-level routing control:** Strictly routes users by country (`SG` → Singapore, `US` → US East) for compliance, localization, or regional content rules.
- **Mandatory `*` Default record:** Ensures users from any unlisted country still get a valid DNS answer instead of `NXDOMAIN` ("domain not found").
- **Hierarchy fallback:** When a country-specific record (`SG`) becomes unhealthy (`evaluate_target_health = true`), Route 53 automatically falls back up the hierarchy to the `*` Default record (`us-east-1`).
- **Built-in Region & latency UI:** Each EC2 displays the served Country/Region, AZ, live Counter, Browser RTT (`ms`), and Backend TGW RTT (`ms`).

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources across all 3 VPCs:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** *(both Regions)* | `TCP/80` from `nlb_allowed_ingress_cidrs` | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** *(both Regions)* | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** *(both Regions)* | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting Internal ALB SG** *(Primary Region)* | `TCP/9001` from Primary & Secondary Dashboard private `/24` subnets only | `TCP/9001` to **Counting App SG** only |
| **Counting App SG** *(Primary Region)* | `TCP/9001` from **Counting Internal ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Key Takeaways
- **DNS Steering vs. Layer 7 Geo-Blocking:** Route 53 Geolocation routing only controls which regional endpoint DNS returns — any user can still connect directly to a regional NLB IP/URL if they know it. Strict country-level blocking belongs at Layer 7 in **AWS WAF** (Phase 6), attached to the Internal Dashboard ALB.
- **Fast Hierarchy Fallback (`5s × 2` `/health`):** Tuned target group health checks (`interval = 5`, `healthy_threshold = 2`, `unhealthy_threshold = 2`) combined with `evaluate_target_health = true` allow an unhealthy country record (`SG`) to fall back to `*` Default (`us-east-1`) smoothly without returning `NXDOMAIN`.

## Usage
1. Ensure your Cloudflare API token is set (`Zone:DNS:Edit` permission for `parent_domain`):
   ```powershell
   $env:CLOUDFLARE_API_TOKEN = "<your-cloudflare-api-token>"
   ```
2. Copy and edit `terraform.tfvars`:
   ```powershell
   cd scenarios/geolocation-routing
   Copy-Item terraform.tfvars.example terraform.tfvars
   # Edit terraform.tfvars: set aws_profile, parent_domain, cloudflare_zone_id, Owner
   terraform init
   terraform validate
   terraform plan -out tfplan
   terraform apply tfplan
   ```

## Verify (2 Simple Test Cases)

### Test Case 1 — Country-Based Geolocation Steering (`SG` vs. `US` vs. `*` Default)
1. Open `public_url` (`http://dashboard.geo.<parent_domain>`) from your browser (allow 3–4 minutes for bootstrap, TGW peering, and health checks). Confirm it serves **`Singapore (SG - ap-southeast-1)`** with a live incrementing counter.
2. Enter `dashboard.geo.<parent_domain>` on [dnschecker.org](https://dnschecker.org) (`A` record) and compare against `regional_nlb_urls`:
   - **Singapore** resolvers return **Singapore NLB** IP.
   - **United States** resolvers return **US East NLB** IP.
   - **Other countries** (e.g., Europe, Japan, Australia) match the `*` Default record and return **US East NLB** IP (instead of failing with `NXDOMAIN`).
3. *(Optional, without a VPN)* You can also verify country answers directly in the **Route 53 Console** using **Test record** (`EDNS0 client subnet IP`) or via AWS CLI:
   ```powershell
   aws route53 test-dns-answer --hosted-zone-id <zone_id> --record-name dashboard.geo.<parent_domain> --record-type A --edns0-client-subnet-ip <country-ip>
   ```

### Test Case 2 — Geolocation Hierarchy Fallback (`Country SG` → `*` Default)
1. Run `terraform output testing_commands` and execute `stop_primary_app` in PowerShell.
2. Wait ~60–75 seconds (NLB/ALB `5s × 2` `/health` probes + 60s Route 53 Alias TTL), run `ipconfig /flushdns`, and open `public_url` in an Incognito/Private window:
   - Route 53 detects `country = SG` is unhealthy and falls back up the hierarchy to `country = *` (**`United States (US - us-east-1)`**), while still reading the shared Counting backend over TGW Peering.
3. Run `start_primary_app` to bring Singapore back online; within ~60–75 seconds, `SG` traffic returns to Singapore.

## Cleanup
```powershell
terraform destroy
```
