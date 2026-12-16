# Scenario 8: GWLB + Suricata Hybrid IDS/IPS + WAF + Squid

Single-region lab (`ap-southeast-1`) combining:
- **Gateway Load Balancer (GWLB) + Ubuntu Suricata** (native GENEVE `NFQUEUE` + lightweight `UDP/6081` reflector, no `gwlbtun`) in a dedicated **Inspection VPC (`10.30.0.0/16`)**
- **Per-AZ `/28` GWLB Endpoints** in both Dashboard and Inspection VPCs + **Transit Gateway Appliance Mode** for symmetric traffic
- **1 Regional NAT Gateway** (`availability_mode = "regional"`) in the Inspection VPC (no NAT Gateway in Dashboard VPC)
- **Inbound AWS WAFv2** on the Internal Dashboard ALB
- **Outbound Squid Proxy (`TCP/3128`)** as the primary outbound HTTP/HTTPS domain allowlist control
- **3-in-1 Dashboard UI** with **Authenticated Suricata IDS vs. IPS Testing**, WAFv2 Monitor, and Squid Egress Monitor

## Architecture
![GWLB Suricata Architecture](../../assets/suricata-ips-ids.png)

## What This Scenario Solves
- **Full 3-way network inspection in one place:** Inspects **North-South Ingress** (Internet -> Dashboard), **East-West** (Dashboard <-> Counting), and **North-South Egress** (Squid -> Internet) through one centralized Inspection VPC (`10.30.0.0/16`) running GWLB + Ubuntu Suricata (native GENEVE `NFQUEUE`, no `gwlbtun`).
- **Clear separation of duties:**
  - **AWS WAFv2** blocks inbound Layer 7 HTTP attacks (SQLi, LFI, `/WEB-INF`, floods).
  - **Squid Proxy** controls outbound HTTP/HTTPS domains (`TCP/3128` allowlist/blocklist).
  - **Suricata (Option A Hybrid)** inspects all 3 paths with IDS alerts and proves inline IPS dropping without disrupting normal app or Squid traffic.
- **Symmetric routing with zero bypass:** Per-AZ `/28` GWLB Endpoints, Transit Gateway **Appliance Mode**, and 1 **Regional NAT Gateway** in the Inspection VPC ensure both directions of every session always hit the same inspection path.
- **Simple, repeatable UI verification:** Authenticated IDS and IPS test buttons on the Dashboard UI run real probes and show real CloudWatch Logs events from Suricata.

## VPC & Subnet Allocation
| VPC | Subnet | CIDR | AZ | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **Dashboard (`10.10.0.0/16`)** | `public-a` / `public-b` | `10.10.1.0/26`, `10.10.1.64/26` | `az-a`, `az-b` | Public NLB |
| | `gwlbe-ingress-a` / `b` | **`10.10.20.0/28`**, **`10.10.20.16/28`** | `az-a`, `az-b` | Per-AZ Ingress GWLBE (`/28`) |
| | `private-a` / `private-b` | `10.10.11.0/25`, `10.10.12.0/25` | `az-a`, `az-b` | Internal ALB + WAF, Dashboard EC2, Squid NLB/EC2, TGW |
| **Counting (`10.20.0.0/16`)** | `private-a` / `private-b` | `10.20.11.0/25`, `10.20.12.0/25` | `az-a`, `az-b` | Counting Internal ALB, Counting EC2, TGW |
| **Inspection (`10.30.0.0/16`)** | `gwlbe-central-a` / `b` | **`10.30.10.0/28`**, **`10.30.10.16/28`** | `az-a`, `az-b` | Per-AZ Central GWLBE (`/28`) |
| | `tgw-attach-a` / `b` | `10.30.20.0/28`, `10.30.20.16/28` | `az-a`, `az-b` | Dedicated TGW Attachment subnets |
| | `appliance-a` / `b` | `10.30.30.0/26`, `10.30.30.64/26` | `az-a`, `az-b` | GWLB + Ubuntu Suricata EC2 |

> **NAT Gateway Mode:** Uses `nat_gateway_mode = "regional"` (1 Regional NAT Gateway in `10.30.0.0/16`). To expand to per-AZ Zonal NAT Gateways later, set `nat_gateway_mode = "zonal"` and `suricata_az_count = 2`.

## Traffic Flows (Option A — Hybrid Inspection)
1. **North-South Ingress:** `User -> Dashboard IGW (Edge RT) -> Ingress GWLBE (same AZ) -> GWLB -> Suricata -> Ingress GWLBE -> Public NLB -> Internal ALB + WAFv2 -> Dashboard EC2` (return traffic follows the exact same AZ GWLBE back to IGW).
2. **East-West:** `Dashboard EC2 -> TGW (Spoke RT, Appliance Mode ON) -> Inspection TGW Subnet -> Central GWLBE (same AZ) -> GWLB -> Suricata -> Central GWLBE -> TGW (Inspection RT) -> Counting ALB -> Counting EC2`.
3. **North-South Egress:** `Counting/Dashboard EC2 -> Squid Internal NLB (:3128) -> Squid EC2 -> TGW -> Inspection TGW Subnet -> Central GWLBE (az-a) -> Suricata (IDS Alert Only) -> Regional NAT GW -> Inspection IGW -> Internet` (return traffic from Regional NAT GW routes back through `Central GWLBE (az-a)` -> Suricata -> TGW -> Squid).

## Least-Privilege Network Security
- **Route Tables:** Spoke TGW route table sends `0.0.0.0/0` to Inspection only (zero direct spoke-to-spoke routes). Counting VPC has no `0.0.0.0/0` route (only `10.10.0.0/16 -> TGW`). Dashboard IGW Edge RT and per-AZ Public RTs pin Ingress traffic symmetrically to the local AZ GWLBE.
- **Security Groups:** Default SGs locked down in all 3 VPCs. Suricata SG allows `UDP/6081` and `TCP/80` from `10.30.30.0/26` and `10.30.30.64/26` only. Dashboard and Counting EC2 SGs have zero direct `TCP/443 -> 0.0.0.0/0` rules.
- **Network ACLs:** Stateless NACLs on Inspection Appliance subnets and Counting Private subnets restrict traffic to required VPC CIDRs, ports (`6081`, `80`, `443`, `3128`, `9001`), and ephemeral return ports (`1024-65535`).

## Usage
```powershell
cd scenarios/gwlb-suricata-ids-ips
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, private_zone_name, tags, etc.)
.\terraform.exe init
.\terraform.exe validate
.\terraform.exe plan -out tfplan
.\terraform.exe apply tfplan
```

## Verify from Dashboard URL
Allow 4–5 minutes after `.\terraform.exe apply` for Ubuntu Suricata, Squid, Dashboard, and Counting bootstrap.

1. Run `.\terraform.exe output -raw dashboard_url` and open the URL in your browser.
2. Confirm the top card shows **Counting: Connected**, the live counter, latency stats, and your preserved **Client IP**.
3. Run `.\terraform.exe output -raw suricata_test_token` to copy your authentication token for the Suricata tests.

### 1. Suricata Rules (`9000001` to `9000005`) Acceptance Tests
Click **`Reset Counters`** in the **Network Inspection: Suricata IDS/IPS Monitor** card before starting, then run each test and wait ~5–10 seconds for CloudWatch Logs to update:

- **Test Case 1 — `SID 9000001`: East-West IDS Detection (Alert + Allow)**
  - **Action:** Paste `suricata_test_token` into the token box -> click **`Run IDS Test (Alert + Allow)`**.
  - **Expected:** Result box reports `Allowed through inspection path (HTTP 200)` and **Recent Suricata Events** displays **`IDS ALERT`**, Direction **`East-West`**, `SID 9000001`, Signature **`LAB IDS Detection Test (Allowed)`**.

- **Test Case 2 — `SID 9000002`: East-West IPS Prevention (Inline Drop)**
  - **Action:** With `suricata_test_token` entered -> click **`Run IPS Test (Inline Drop)`**.
  - **Expected:** Suricata drops the packet inline via `NFQUEUE`. Result box reports `Blocked inline / Timed out`, **Recent Suricata Events** displays **`IPS DROP`**, Direction **`East-West`**, `SID 9000002`, Signature **`LAB IPS Prevention Test (Blocked)`**, and **Counting: Connected** stays healthy for normal traffic.

- **Test Case 3 — `SID 9000003`: North-South Ingress Header Alert**
  - **Action:** Run in PowerShell:
    ```powershell
    $url = .\terraform.exe output -raw dashboard_url
    curl.exe -s -o NUL -w "HTTP %{http_code}`n" -H "X-Suricata-Ingress-Test: 1" "$url/"
    ```
  - **Expected:** PowerShell prints `HTTP 200`, and **Recent Suricata Events** displays **`IDS ALERT`**, Direction **`Ingress`**, `SID 9000003`, Signature **`LAB Ingress Inspection Alert`**.

- **Test Case 4 — `SID 9000004`: North-South Egress TLS SNI Visibility**
  - **Action:** In the **Outbound Protection: Live Squid Proxy (:3128)** card on the Dashboard UI, type **`aws.amazon.com`** in `custom domain` and click **`Test Domain`**.
  - **Expected:** Squid returns `aws.amazon.com -> ALLOWED (HTTP 200)` (Squid enforces outbound policy; Suricata does not block egress), and **Recent Suricata Events** displays **`IDS ALERT`**, Direction **`Egress`**, `SID 9000004`, Proto/SNI **`TCP / aws.amazon.com`**, Signature **`LAB Outbound TLS SNI Observed`**.

- **Test Case 5 — `SID 9000005`: North-South Ingress ICMP Alert**
  - **Action:** Run in PowerShell:
    ```powershell
    $hostName = (.\terraform.exe output -raw dashboard_url) -replace '^http://',''
    ping -n 2 $hostName
    ```
  - **Expected:** `ping` times out (Public NLB drops ICMP at the NLB SG), **and** Suricata inspects the packet at the IGW Edge Route Table, displaying **`IDS ALERT`**, Direction **`Ingress`**, `SID 9000005`, Proto/SNI **`ICMP / -`**, Signature **`LAB ICMP Echo Observed`**.

### 2. Inbound AWS WAFv2 & Outbound Squid Tests (Dashboard UI)
- **Inbound AWS WAFv2:** Click **`Normal (200)`**, **`SQLi (403)`**, **`Path Traversal (403)`**, **`/WEB-INF (403)`**, and **`Flood x55 (429)`** and watch the 4-rule WAF scoreboard and **Recent WAF Events** update live.
- **Outbound Squid Proxy:** Click **`Test github.com`** (`ALLOWED`), **`Test example.com`** (`DENIED (403)`), and use **`+ Add Allowed`** / **`+ Add Blocked`** to reload Squid live (`squid -k reconfigure`).
- **Optional SSM Direct-Bypass Check:** Connect to Counting EC2 via `.\terraform.exe output -json ssm_session_commands` and run `curl -sI --noproxy '*' --max-time 5 https://github.com || echo DIRECT_EGRESS_BLOCKED` to confirm direct internet egress is blocked.

## Cleanup
```powershell
.\terraform.exe destroy
```
