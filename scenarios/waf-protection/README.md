# Scenario 6: AWS WAF Protection

Single-region lab (`ap-southeast-1`) demonstrating **Layer 7 protection with AWS WAFv2** attached to the **Internal Dashboard ALB**, while keeping the Public NLB at Layer 4 and preserving real client IP addresses end to end.

## Architecture
![WAF Protection Architecture](../../assets/waf-protection.png)

## What This Scenario Solves
- **Why WAF sits on the Internal ALB (not the Public NLB):** AWS WAF operates at Layer 7 (HTTP/HTTPS) and attaches to an Application Load Balancer, CloudFront, API Gateway, or AppSync — not a Layer 4 Network Load Balancer.
- **Client IP preservation through NLB:** When a Public NLB forwards TCP traffic to an `alb`-type target group, AWS automatically preserves the real client IPv4 address. The Internal ALB sees your real IP (not only the NLB private IP), so **per-IP rate limiting** and **WAF logs** track each user accurately.
- **Layer 7 inspection:** Blocks SQL injection (`SQLi`), Cross-Site Scripting (`XSS`), path traversal (`LFI`), bad-bot scanners (`nikto`), Log4j/Java RCE patterns, and HTTP request floods before they ever reach the Dashboard EC2 instance.
- **Built-in Live 4-Rule WAF Monitor:** The Dashboard UI (`enable_waf_monitor = true`) polls `/health/waf-monitor` every 4 seconds (exempted from `RateLimitPerIP` via `waf_rate_limit_exempt_uri_prefix = "/health"`), combining `wafv2:GetSampledRequests` with KMS-encrypted CloudWatch Logs (`aws-waf-logs-*`) so you can watch all 4 rule counters, recent events, and 1-click attack tests live.

## WAF Web ACL Rules & What Each Rule Protects
The reusable [waf-regional](../../modules/waf-regional/) module creates a Regional Web ACL (`default_action = Allow`) using **1,102 / 5,000 WCUs**:

| Priority | Rule | WCUs | Action (`count_mode_only = false`) | Purpose |
| :---: | :--- | :---: | :--- | :--- |
| `10` | `RateLimitPerIP` | `2` | `Block` (`HTTP 429`) | Throttles HTTP floods over `50` requests per `60s` per client IP |
| `20` | `AWSManagedRulesCommonRuleSet` | `700` | Group actions (`Block`) | OWASP baseline: XSS, LFI/RFI, SSRF, bad-bot User-Agents |
| `30` | `AWSManagedRulesKnownBadInputsRuleSet` | `200` | Group actions (`Block`) | Log4j RCE, Java deserialization RCE, `Host: localhost`, `/WEB-INF` |
| `40` | `AWSManagedRulesSQLiRuleSet` | `200` | Group actions (`Block`) | SQL injection in query strings, URI paths, bodies, and headers |

- **`RateLimitPerIP` (`Priority 10`, `2 WCUs`):** Counts requests per preserved client IP over a `60`-second sliding window. When a single IP sends more than `50` requests in `60` seconds, AWS WAF throttles excess traffic with **`HTTP 429` (Too Many Requests)** to protect the backend from HTTP floods and brute-force bursts (`/health*` is exempted so health checks and the live monitor stay online).
- **`AWSManagedRulesCommonRuleSet` (`Priority 20`, `700 WCUs`):** AWS's core OWASP baseline rule group. Blocks Cross-Site Scripting (`XSS`), Local/Remote File Inclusion and path traversal (`../../etc/passwd`), SSRF attempts against EC2 instance metadata (`169.254.169.254`), oversized request bodies/headers, missing `User-Agent` headers, and known vulnerability scanner bots (`nikto`, `nmap`) with **`HTTP 403`**.
- **`AWSManagedRulesKnownBadInputsRuleSet` (`Priority 30`, `200 WCUs`):** Virtual-patches known exploit signatures and dangerous inputs before requests reach your app — including **Log4Shell (`Log4JRCE`)**, Java/Spring deserialization RCE payloads, `Host: localhost` header spoofing, and sensitive server paths such as `/WEB-INF/web.xml` with **`HTTP 403`**.
- **`AWSManagedRulesSQLiRuleSet` (`Priority 40`, `200 WCUs`):** Inspects query strings, URI paths, request bodies, cookies, and headers for SQL injection payloads (such as `' OR '1'='1` or `UNION SELECT`) and blocks database extraction or authentication-bypass attempts with **`HTTP 403`**.

## Least-Privilege Security Group Matrix
Every VPC locks down its default Security Group (`aws_default_security_group` with zero rules) and uses standalone `aws_vpc_security_group_*_rule` resources:

| Security Group | Inbound Allowed | Outbound Allowed |
| :--- | :--- | :--- |
| **Dashboard NLB SG** | `TCP/80` from `nlb_allowed_ingress_cidrs` | `TCP/80` to **Dashboard Internal ALB SG** only |
| **Dashboard Internal ALB SG** | `TCP/80` from **Dashboard NLB SG** only | `TCP/9002` to **Dashboard App SG** only |
| **Dashboard App SG** | `TCP/9002` from **Dashboard Internal ALB SG** only | `TCP/9001` to Counting private `/24` subnets; `TCP/443` to `0.0.0.0/0` (bootstrap & SSM) |
| **Counting Internal ALB SG** | `TCP/9001` from Dashboard private `/24` subnets only | `TCP/9001` to **Counting App SG** only |
| **Counting App SG** | `TCP/9001` from **Counting Internal ALB SG** only | `TCP/443` only (no all-traffic `-1` egress) |

## Live Monitor IAM Permissions (Least Privilege)
When `enable_waf_monitor = true`, a scoped inline IAM policy (`aws_iam_role_policy`) is attached to the Dashboard EC2 role so the live monitor can read WAF telemetry over `TCP/443`:
- `wafv2:GetSampledRequests`, `wafv2:GetWebACL` on the Phase 6 Web ACL ARN only.
- `logs:FilterLogEvents`, `logs:DescribeLogStreams` on `aws-waf-logs-<name>:*` only.
- `kms:Decrypt`, `kms:DescribeKey` on the Phase 6 WAF Logs KMS key ARN only.

## Key Takeaways
- **Count-first tuning:** Set `waf_count_mode_only = true` in `terraform.tfvars` if you want to observe matches safely first. To silence a single false positive without disabling a whole rule group, add its rule name to `waf_common_rule_set_count_overrides`.
- **Encrypted & redacted logging:** WAF logs require the `aws-waf-logs-` CloudWatch Log Group prefix. This module encrypts the log group with a dedicated customer-managed KMS key (auto-rotation enabled) and redacts `authorization` and `cookie` headers before storage.
- **Rate-limit exemption (`/health*`):** `RateLimitPerIP` uses a `scope_down_statement` (`waf_rate_limit_exempt_uri_prefix = "/health"`) so NLB/ALB `/health` probes and the browser's `/health/waf-monitor` auto-refresh keep returning `200 OK` even while your client IP is throttled (`HTTP 429`) on `/`.
- **Resetting `HTTP 429` rate-limit blocks:** AWS WAF clears throttled IPs automatically ~60–90 seconds after requests to `/` drop below `50` per `60s` (click **`Reset Counters`** on the Dashboard UI to reset the display window to `0`). For instant unblocking in the AWS Console, either temporarily switch `RateLimitPerIP` to `Count` or place a Priority `1` trusted `IP set` `Allow` rule above `RateLimitPerIP`.
- **Gzipped EC2 `user_data` (`base64gzip`):** Because EC2 limits raw `user_data` to `16,384` bytes, `modules/dashboard-stack` passes `waf-monitor-userdata.sh.tftpl` via `user_data_base64 = base64gzip(...)` (~8 KB compressed), which Amazon Linux 2023 `cloud-init` decompresses automatically on boot.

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

## Verify from Dashboard URL
Allow 2–3 minutes after `terraform apply` for EC2 bootstrap (`python3-boto3`) and target health checks, then open `dashboard_url` (`terraform output dashboard_url`) in your browser:

1. Confirm the top card shows **Counting: Connected**, a live incrementing counter, and your preserved **Client IP**.
2. Use the built-in **1-Click WAF Rule Tester (Browser)** bar directly on the Dashboard page to test every rule and watch the **Live AWS WAFv2 Rule Monitor** scoreboard and **Recent WAF Events** table update automatically every 4 seconds:
   - **`Normal Request (200)`** -> Allowed (`HTTP 200`), increments the **Allowed** count.
   - **`SQL Injection (403)`** -> Blocked (`HTTP 403`) by **`AWSManagedRulesSQLiRuleSet`**.
   - **`Path Traversal (403)`** -> Blocked (`HTTP 403`) by **`AWSManagedRulesCommonRuleSet`**.
   - **`/WEB-INF (403)`** -> Blocked (`HTTP 403`) by **`AWSManagedRulesKnownBadInputsRuleSet`**.
   - **`Flood x55 (429)`** -> Sends 55 rapid requests and triggers **`HTTP 429`** via **`RateLimitPerIP`** once your IP crosses `50` requests in `60s`, while the live monitor continues updating via `/health/waf-monitor`.
3. Rate-limited IPs automatically recover after ~60–90 seconds without requests to `/`. Click **`Reset Counters`** on the Dashboard UI to clear the monitor window back to `0` (logs are also viewable in CloudWatch Logs under `aws-waf-logs-demo-waf` with `authorization` and `cookie` headers redacted).

## Cleanup
```powershell
terraform destroy
```
