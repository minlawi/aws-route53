# Scenario 7: Squid Egress Proxy

Single-region lab (`ap-southeast-1`) combining **Inbound Layer 7 protection (AWS WAFv2)** on the Internal Dashboard ALB with **Outbound Layer 7 domain filtering (Squid forward proxy)** behind an Internal NLB (`TCP/3128`) over Transit Gateway, plus a **Live WAF + Squid Egress Monitor** on the Dashboard UI.

## Architecture
![Squid Egress Architecture](../../assets/squid-egress.png)

## What This Scenario Solves
- **3-layer outbound defense in depth:**
  1. **Routing:** Counting VPC has **no** `0.0.0.0/0` route (only `10.10.0.0/16 -> TGW`), and the TGW route table has no default egress route.
  2. **Security Groups:** Counting App SG allows outbound **`TCP/3128` to Dashboard private `/24` subnets only** (no `TCP/443 -> 0.0.0.0/0`).
  3. **Squid Allowlist:** Squid resolves allowed destination domains itself and drops any unapproved domain with `HTTP 403 Forbidden` (`TCP_DENIED/403`).
- **No broad `.amazonaws.com` wildcard:** Only the specific Amazon Linux 2023 repo regex (`^al2023-repos-.*\.amazonaws\.com$`) and regional SSM endpoints are permitted, preventing unapproved S3 or external data exfiltration.

## Approved Domains
| Purpose | Domain / Pattern |
| :--- | :--- |
| Download `counting-service` binary | `github.com`, `.githubusercontent.com` |
| Dashboard bootstrap HTTPS check | `aws.amazon.com` |
| Dashboard Live WAF Monitor (`GetSampledRequests` & CloudWatch Logs) | `wafv2.<region>.amazonaws.com`, `logs.<region>.amazonaws.com` |
| AL2023 package updates (`dnf`) | `^al2023-repos-.*\.amazonaws\.com$` |
| AWS SSM Session Manager | `ssm.<region>.amazonaws.com`, `ssmmessages.<region>.amazonaws.com`, `ec2messages.<region>.amazonaws.com` |

> **Squid domain matching note:** A plain hostname like `google.com` matches only `google.com`, whereas a leading dot like `.google.com` matches `google.com` and all subdomains (such as `www.google.com`).

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** | `TCP/80` from `nlb_allowed_ingress_cidrs` | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/3128` to **Squid Internal NLB SG**; `TCP/3129` to **Squid Proxy EC2 SG** |
| **Squid Internal NLB SG** | `TCP/3128` from Counting & Dashboard private `/24` subnets only | `TCP/3128` to **Squid Proxy EC2 SG** only |
| **Squid Proxy EC2 SG** | `TCP/3128` from **Squid Internal NLB SG**; `TCP/3129` from **Dashboard App SG** | `TCP/443` and `TCP/80` to `0.0.0.0/0` (filtered by Squid ACLs) |
| **Counting Internal ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting App SG** only |
| **Counting App SG** | `TCP/9001` from **Counting Internal ALB SG** only | **`TCP/3128` to Dashboard private `/24` subnets only** |

## Usage
```powershell
cd scenarios/squid-egress-proxy
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, private_zone_name, tags, etc.)
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

## Verify from Dashboard URL
Allow 3–4 minutes after `terraform apply` for Squid bootstrap, Dashboard/Counting proxy registration, and health checks.

1. Run `terraform output dashboard_url` and open the URL in your browser.
2. Confirm the top card shows **Counting: Connected**, the live counter, latency stats, and your preserved **Client IP**.

### 1. Outbound Squid Egress Tests (Dashboard UI)
In **Outbound Protection: Live Squid Egress Proxy Monitor (:3128)**:
- **1-Click Squid Egress Tester:**
  - Click **`Test github.com`** -> returns `ALLOWED` and increments **Allowed Hits** with Status `Allowed`.
  - Click **`Test example.com`** or **`Test google.com`** -> returns `DENIED (403)` and increments **Denied Hits (403)** with Status `Blocked`.
  - Type any custom domain in the box and click **`Test Domain`** to test it through Squid (`TCP/3128`).
- **Live Squid Rules Manager (Allowed / Blocked):**
  - Type a domain (for example `.example.com` or `.google.com`) and click **`+ Add Allowed`** or **`+ Add Blocked`** (blocked rules override allowed rules). Squid reloads live with zero downtime (`squid -k reconfigure`).
  - Re-run the test button to confirm the result flips immediately and Status updates to reflect the latest decision (`Allowed` or `Blocked`). Click **`x`** on any domain chip to remove that rule.
- **Optional SSM Direct-Bypass Check:** Connect to the Counting EC2 instance via SSM Session Manager (`terraform output -raw ssm_session_commands`) and run `testing_commands["3_direct_bypass_blocked"]` (`curl -sI --noproxy '*' --max-time 5 https://github.com`) to confirm direct internet egress times out (no `0.0.0.0/0` route and no `TCP/443` SG rule).

### 2. Inbound AWS WAFv2 Tests (Dashboard UI)
In **Inbound Protection: AWS WAFv2 Rule Monitor**:
- Click the **1-Click WAF Rule Tester** buttons: **`Normal Request (200)`**, **`SQL Injection (403)`**, **`Path Traversal (403)`**, **`/WEB-INF (403)`**, and **`Flood x55 (429)`**.
- Watch the 4-rule WAF scoreboard and **Recent WAF Events** table update live.

### Reset Counters
- Click **`Reset Counters`** near the top of the Inbound Protection card to clear both the WAF and Squid monitor windows back to `0`.

## Cleanup
```powershell
terraform destroy
```
