# Scenario 6: AWS WAF Protection

Single-region lab (`ap-southeast-1`) demonstrating **Layer 7 protection with AWS WAFv2** attached to the **Internal Dashboard ALB**, while keeping the Public NLB at Layer 4 and preserving real client IP addresses end to end.

## Architecture
```text
Internet User
  │
  ▼ (TCP/80 - client IP preserved)
Public NLB (10.10.1.0/24)
  │
  ▼ (HTTP/80 inspected by Regional AWS WAFv2 Web ACL)
Internal Dashboard ALB (10.10.11.0/24, 10.10.12.0/24) ──► KMS-Encrypted CloudWatch Logs (aws-waf-logs-*)
  │
  ▼ (Allowed requests only, HTTP/9002)
Dashboard App EC2 (:9002) ──► Transit Gateway ──► Counting Internal ALB (:9001) ──► Counting App EC2 (:9001)
```

## What This Scenario Solves
- **Why WAF sits on the Internal ALB (not the Public NLB):** AWS WAF operates at Layer 7 (HTTP/HTTPS) and attaches to an Application Load Balancer, CloudFront, API Gateway, or AppSync — not a Layer 4 Network Load Balancer.
- **Client IP preservation through NLB:** When a Public NLB forwards TCP traffic to an `alb`-type target group, AWS automatically preserves the real client IPv4 address. The Internal ALB sees your real IP (not only the NLB private IP), so **per-IP rate limiting** and **WAF logs** track each user accurately.
- **Layer 7 inspection:** Blocks SQL injection (`SQLi`), Cross-Site Scripting (`XSS`), path traversal (`LFI`), bad-bot scanners (`nikto`), Log4j/Java RCE patterns, and HTTP request floods before they ever reach the Dashboard EC2 instance.
- **Built-in Live 4-Rule WAF Monitor:** The Dashboard UI (`enable_waf_monitor = true`) polls `/health/waf-monitor` every 4 seconds (exempted from `RateLimitPerIP` via `waf_rate_limit_exempt_uri_prefix = "/health"`), combining `wafv2:GetSampledRequests` with KMS-encrypted CloudWatch Logs (`aws-waf-logs-*`) so you can watch all 4 rule counters, recent events, and 1-click attack tests live.

## WAF Web ACL Rules & WCU Summary
The reusable [waf-regional](../../modules/waf-regional/) module creates a Regional Web ACL (`default_action = Allow`) using **1,102 / 5,000 WCUs**:

| Priority | Rule | WCUs | Action (`count_mode_only = false`) | Purpose |
| :---: | :--- | :---: | :--- | :--- |
| `10` | `RateLimitPerIP` | `2` | `Block` (`HTTP 429`) | Throttles HTTP floods over `50` requests per `60s` per client IP |
| `20` | `AWSManagedRulesCommonRuleSet` | `700` | Group actions (`Block`) | OWASP baseline: XSS, LFI/RFI, SSRF, bad-bot User-Agents |
| `30` | `AWSManagedRulesKnownBadInputsRuleSet` | `200` | Group actions (`Block`) | Log4j RCE, Java deserialization RCE, `Host: localhost`, `/WEB-INF` |
| `40` | `AWSManagedRulesSQLiRuleSet` | `200` | Group actions (`Block`) | SQL injection in query strings, URI paths, bodies, and headers |

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** | `TCP/80` from `nlb_allowed_ingress_cidrs` | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting Internal ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting App SG** only |
| **Counting App SG** | `TCP/9001` from **Counting Internal ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Key Takeaways
- **Count-first tuning:** Set `waf_count_mode_only = true` in `terraform.tfvars` if you want to observe matches safely first. To silence a single false positive without disabling a whole rule group, add its rule name to `waf_common_rule_set_count_overrides`.
- **Encrypted & redacted logging:** WAF logs require the `aws-waf-logs-` CloudWatch Log Group prefix. This module encrypts the log group with a dedicated customer-managed KMS key (auto-rotation enabled) and redacts `authorization` and `cookie` headers before storage.

## Usage
```powershell
cd scenarios/waf-protection
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, private_zone_name, tags, etc.)
terraform init
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

## Verify (3 Simple Test Cases)
Allow 2–3 minutes after `terraform apply` for EC2 bootstrap (`python3-boto3`) and target health checks. You can run these tests either with the **1-Click WAF Rule Tester** buttons directly on `dashboard_url` (watching the live 4-rule table update every 4 seconds) or via PowerShell `curl.exe`:

### Test Case 1 — Managed Rules Exploit Blocking (`HTTP 403`)
1. Open `dashboard_url` in your browser (or run `testing_commands["1_normal_request_200"]`) and confirm **`HTTP 200 OK`** with a live incrementing counter and your Client IP.
2. Run the exploit tests from `terraform output testing_commands`:
   - **SQL Injection:** `curl.exe -i "http://<nlb-dns>/?id=1'%20OR%20'1'='1"` -> **`403 Forbidden`**
   - **Path Traversal (LFI):** `curl.exe -i "http://<nlb-dns>/?file=../../etc/passwd"` -> **`403 Forbidden`**
   - **Bad Bot Scanner:** `curl.exe -i -A "nikto" "http://<nlb-dns>/"` -> **`403 Forbidden`**

### Test Case 2 — Per-Client-IP Rate Limiting (`HTTP 429`)
1. Run `testing_commands["5_rate_limit_flood_429"]` in PowerShell (60 rapid requests):
   ```powershell
   1..60 | ForEach-Object { curl.exe -s -o NUL -w "%{http_code} " "http://<nlb-dns>/" }
   ```
2. Confirm initial requests return `200` and once your client IP crosses `50` requests in `60s`, AWS WAF returns **`429`** (Too Many Requests). Wait ~60 seconds and confirm `200` recovers automatically.

### Test Case 3 — KMS-Encrypted WAF Logs & Header Redaction
1. Send one blocked request with dummy sensitive headers:
   ```powershell
   curl.exe -i -H "Authorization: Bearer secret-token" -H "Cookie: session=abc123" "http://<nlb-dns>/?id=1'%20OR%20'1'='1"
   ```
2. Run `testing_commands["6_view_waf_blocked_logs"]` (or open `waf_summary.console_url` -> **Logging and metrics** -> **Sampled requests**) and confirm:
   - `"action": "BLOCK"` and `"terminatingRuleId"` show which rule blocked the request.
   - `authorization` and `cookie` header values appear as **`REDACTED`** in the log event.

## Cleanup
```powershell
terraform destroy
```
