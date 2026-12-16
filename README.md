# AWS Route 53 & Transit Gateway Networking Labs (Terraform)

A modular, scenario-based AWS networking lab built with Terraform. Each scenario is kept independent so you can deploy, test, and destroy one routing or security pattern at a time without creating unrelated resources.

## Traffic Flow (Current Baseline)
```text
User ─► Public NLB (TCP/80) ─► Internal ALB (HTTP/80) ─► Dashboard App :9002
Dashboard App ─► http://counting.internal.example.com:9001
             ─► Transit Gateway ─► Counting Internal ALB (HTTP/9001) ─► Counting App :9001
Counting VPC internet egress ─► Transit Gateway ─► Dashboard VPC ─► NAT Gateway ─► IGW
```

---

## Folder Structure
```text
terraform/
├── assets/
│   ├── failover-routing.png     # Architecture diagram for Phase 3
│   ├── geolocation-routing.png  # Architecture diagram for Phase 5
│   ├── latency-routing.png      # Architecture diagram for Phase 4
│   ├── simple-routing.png       # Architecture diagram for Phase 1
│   ├── squid-egress.png         # Architecture diagram for Phase 7
│   ├── waf-protection.png       # Architecture diagram for Phase 6
│   └── weighted-routing.png     # Architecture diagram for Phase 2
├── modules/
│   ├── counting-stack/          # Counting VPC, private subnets, internal ALB, EC2, optional DynamoDB endpoint
│   ├── dashboard-stack/         # Dashboard VPC, public/private subnets, IGW, NAT GW, Public NLB -> Internal ALB -> EC2 (+ optional WAF monitor UI)
│   ├── dynamodb-global-table/   # Multi-region DynamoDB Global Table + EC2 IAM read/write policy
│   ├── iam-ssm/                 # Shared IAM role and instance profile for SSM Session Manager
│   ├── public-dns/              # Route 53 Public Hosted Zone + automated Cloudflare NS delegation
│   ├── squid-proxy/             # Squid forward proxy EC2, Internal NLB (TCP/3128), and domain allowlist
│   ├── tgw-peering/             # Inter-Region Transit Gateway peering + cross-region static routes
│   ├── transit-gateway/         # Regional Transit Gateway, VPC attachments, custom route table, egress routes
│   └── waf-regional/            # Regional AWS WAFv2 Web ACL, ALB association, and KMS-encrypted CloudWatch logs
├── scenarios/
│   ├── failover-routing/        # Phase 3: Cross-region Route 53 Failover Routing lab
│   ├── geolocation-routing/     # Phase 5: Multi-region Route 53 Geolocation Routing lab
│   ├── latency-routing/         # Phase 4: Multi-region Route 53 Latency-Based Routing lab
│   ├── simple-routing/          # Phase 1: Single-region Route 53 Simple Routing lab
│   ├── squid-egress-proxy/      # Phase 7: Centralized Squid outbound Layer 7 domain filtering lab
│   ├── waf-protection/          # Phase 6: Regional AWS WAFv2 protection on Internal Dashboard ALB
│   └── weighted-routing/        # Phase 2: Cross-region Route 53 Weighted Routing lab
├── .gitignore                   # Ignores local state, tfvars, lock files, plans, keys, and binaries
└── README.md                    # Lab overview, architecture, and scenario roadmap
```

- **`assets/`**: Architecture diagrams displayed in the scenario READMEs.
- **`modules/`**: Reusable Terraform building blocks shared across scenarios. Each module contains `variables.tf`, `outputs.tf`, `versions.tf`, resource `.tf` files, and `templates/` for EC2 startup scripts where needed.
- **`scenarios/`**: Independent, deployable lab scenarios. Each scenario folder holds its own `main.tf`, `dns.tf`, `variables.tf`, `outputs.tf`, `providers.tf`, `versions.tf`, `terraform.tfvars.example`, `.gitignore`, `README.md`, and isolated Terraform state.
- **Root `README.md` & `.gitignore`**: Lab documentation, roadmap, and ignore rules protecting local `terraform.tfvars`, `*.tfstate*`, `.terraform/`, `.terraform.lock.hcl`, plan files, keys, and `terraform.exe`.

---

## Lab Resources and Architecture

> **Note:** The components below are **implemented in this repository** for Phases 1–7 (deployed per scenario in your own AWS account). Phases 8–9 in the roadmap are **planned** and have not been created yet.

| Component | What it is | Why it is used | How it interacts |
| :--- | :--- | :--- | :--- |
| **Terraform (`>= 1.10.0`)** (`hashicorp/aws ~> 6.75`, `hashicorp/time ~> 0.14`, `cloudflare/cloudflare ~> 5.30`) | Infrastructure as Code tool | Builds, updates, and destroys each lab scenario cleanly and repeatably | Composes shared `modules/` inside each independent `scenarios/` folder |
| **Amazon VPC, Subnets, Route Tables, IGW & NAT Gateway** | Isolated virtual networks | Separates public entry (Dashboard) from private workloads (Counting) | Dashboard VPC hosts the IGW and single NAT Gateway; Counting VPCs use private subnets only and send internet traffic to Dashboard's NAT Gateway (or Squid Proxy in Phase 7) |
| **AWS Security Groups** | Stateful instance/LB firewalls | Enforces least-privilege access using standalone ingress/egress rules | Uses strict SG-to-SG references (`strict_sg_references = true`), `/24` cross-TGW subnet rules, and `TCP/443`-only private EC2 egress across Phases 1–7 (`TCP/3128` proxy-only egress in Phase 7) |
| **Public Network Load Balancer (NLB)** | Layer 4 public load balancer (`TCP/80`) | Provides a stable public entry point per AZ | Forwards TCP traffic to the internal Dashboard ALB (`ALB`-type target group) |
| **Internal Application Load Balancers (ALBs)** | Layer 7 internal load balancers | Handles HTTP routing and health checks (`HTTP/80` Dashboard, `HTTP/9001` Counting) | **All ALBs stay internal-facing across every scenario**; Dashboard ALB sits behind the Public NLB, and Counting ALBs sit behind Transit Gateway |
| **AWS Transit Gateway (TGW) & TGW Peering** | Central network hub | Connects VPCs without mesh peering and centralizes outbound NAT | Connects Dashboard and Counting VPCs in Phases 1, 6, and 7; peers primary and secondary Regions over the AWS backbone in Phases 2–5 |
| **Amazon Route 53 (Private & Public Zones + Cloudflare NS Delegation)** | Internal and delegated public DNS | Gives internal services a clean DNS name and routes internet users to the best regional Public NLB | Private zone resolves `counting.<private_zone_name>` (Phases 1–7) and `proxy.<private_zone_name>` (Phase 7); `modules/public-dns` delegates `lat.` (Phase 4) and `geo.` (Phase 5) subdomains from Cloudflare to Route 53 |
| **Amazon EC2 (Amazon Linux 2023) & `.tftpl` User Data** | Private `t3.micro` compute instances | Runs the Dashboard (`:9002`) and Counting (`:9001`) services | Configured with IMDSv2, encrypted `gp3` volumes, and startup scripts (HashiCorp binaries, synced `boto3` service in Phases 2–3, latency/region UI in Phases 4–5, live WAF monitor UI in Phase 6, or WAF + Squid live monitor UI in Phase 7) |
| **AWS WAFv2 & KMS-Encrypted CloudWatch Logs** *(Phases 6–7)* | Regional Layer 7 web application firewall | Blocks SQLi, XSS, path traversal, bad bots, known exploits, and per-IP HTTP floods | Attached to the Internal Dashboard ALB (client IPs preserved by the Public NLB); writes header-redacted logs to a KMS-encrypted `aws-waf-logs-*` log group |
| **Squid Forward Proxy & Internal NLB (`TCP/3128`)** *(Phase 7)* | Layer 7 outbound domain-filtering proxy | Forces all private EC2 outbound internet traffic through a domain allowlist | Internal NLB (`TCP/3128`) forwards proxy traffic from Dashboard and Counting VPCs to the Squid EC2 instance; live stats and rule updates run on `TCP/3129` |
| **Amazon DynamoDB Global Table & Gateway VPC Endpoints** *(Phases 2–3)* | Serverless multi-region NoSQL table + private VPC endpoint | Keeps the counter value synced across Regions without routing DB traffic through NAT | Counting EC2s read/write locally via DynamoDB Gateway VPC Endpoints; AWS replicates updates privately across Regions |
| **AWS IAM & SSM Session Manager** | Instance roles + remote shell service | Lets you connect and run test commands without SSH keys, public IPs, or bastion hosts | Attached to every EC2 instance; adds scoped DynamoDB access in Phases 2–3 and scoped read-only WAF/CloudWatch Logs/KMS access for the live monitor UI in Phases 6–7 |

### Why NLB, Transit Gateway, and Route 53?
| Service | Problem it solves | Benefit |
| :--- | :--- | :--- |
| **NLB** (in front of ALB) | ALB IP addresses change over time, so firewalls needing fixed IPs cannot allowlist an ALB directly. | Provides static IPs per AZ at Layer 4 while the internal ALB still handles Layer 7 HTTP routing. |
| **Transit Gateway** | VPC peering is 1:1, does not transit traffic, and does not share NAT gateways easily. | Uses a hub-and-spoke design with one attachment per VPC and centralized NAT egress (Counting VPCs need no NAT or IGW). |
| **Route 53 Private Hosted Zone** | AWS-generated ALB DNS names are long and change if recreated. | Provides one clean internal name (`counting.internal.example.com`) with health-aware Alias queries, visible only inside attached VPCs. |

---

## Scenario Progress Roadmap

### Status Key
- **Completed**: Implemented in the repository and verified.
- **In-Progress**: Currently being built or partially implemented.
- **Planned**: Scheduled for a future phase; not yet implemented.

| Phase | Scenario | Description | Status | Scenario Folder |
| :---: | :--- | :--- | :---: | :--- |
| Phase&nbsp;1 | Simple Routing | Single-region baseline with Public NLB, Internal ALBs, Transit Gateway, and Route 53 Simple Alias routing | Completed | [simple&#8209;routing](scenarios/simple-routing/) |
| Phase&nbsp;2 | Weighted Routing | Cross-region weighted traffic splitting over TGW Peering with DynamoDB Global Table sync and Gateway VPC Endpoints | Completed | [weighted&#8209;routing](scenarios/weighted-routing/) |
| Phase&nbsp;3 | Failover Routing | Active-passive cross-region failover (`PRIMARY` to `SECONDARY`) over TGW Peering with strict least-privilege Security Groups | Completed | [failover&#8209;routing](scenarios/failover-routing/) |
| Phase&nbsp;4 | Latency-Based Routing | Multi-region public Route 53 Latency routing (Cloudflare NS delegation) to regional Public NLBs sharing one Counting VPC over TGW Peering | Completed | [latency&#8209;routing](scenarios/latency-routing/) |
| Phase&nbsp;5 | Geolocation Routing | Multi-region public Route 53 Geolocation routing (`SG`, `US`, and `*` Default) to regional Public NLBs sharing one Counting VPC over TGW Peering | Completed | [geolocation&#8209;routing](scenarios/geolocation-routing/) |
| Phase&nbsp;6 | AWS WAF Protection | Regional AWS WAFv2 Web ACL on Internal ALB (Managed Rules, per-IP rate limiting, KMS-encrypted logs, live 4-rule UI monitor) | Completed | [waf&#8209;protection](scenarios/waf-protection/) |
| Phase&nbsp;7 | Squid Egress Proxy | Inbound AWS WAFv2 + centralized outbound Layer 7 domain allowlisting via Squid behind an Internal NLB (`TCP/3128`) over TGW, with a live Dashboard UI monitor and rule manager | Completed | [squid&#8209;egress&#8209;proxy](scenarios/squid-egress-proxy/) |
| Phase&nbsp;8 | GWLB + Suricata IDS/IPS | Single-region full 3-way inline inspection (Ingress, East-West, Egress) via GWLB, Ubuntu Suricata, shared Inspection NAT GW, and CloudWatch Logs | Planned | TBD |
| Phase&nbsp;9 | GWLB + gwlbtun Firewall | Extends Phase 8 with `gwlbtun` GENEVE decapsulation for per-GWLBE virtual interfaces, inner-packet `iptables` filtering, and TCP RST rejection | Planned | TBD |

### Upcoming Phases (Planned)
- **Phase 8 — GWLB + Suricata IDS/IPS** (`scenarios/gwlb-suricata-ids-ips/`, *Planned*): Single-region centralized Inspection VPC using **AWS Gateway Load Balancer (GWLB)** and open-source **Suricata** on **Ubuntu** (inline GENEVE + `iptables` NFQUEUE IDS/IPS). Uses **Pattern B (2 GWLB Endpoints)** for full 3-way inspection: **Ingress** (Internet → Dashboard IGW Edge Route Table → Dashboard GWLBE → Suricata → Public NLB), **East-West** (`Dashboard ↔ Counting` via TGW with `appliance_mode_support = "enable"`), and **Egress** (Dashboard and Counting → Internet). Moves the single shared NAT Gateway into the Inspection VPC (disabling Dashboard's NAT GW for Phase 8 only) and ships Suricata alerts and flow logs (`eve.json`) to **Amazon CloudWatch Logs**.
  - *Test 1 (Inbound Ingress Block):* Send an HTTP request matching a Suricata rule (e.g., blocked test path or User-Agent) to the Public NLB and confirm it is dropped before reaching Dashboard and logged in CloudWatch Logs.
  - *Test 2 (East-West IPS Drop):* Ping Counting (`10.30.x.x`) from Dashboard (`10.10.x.x`) over TGW and confirm Suricata drops ICMP while normal `TCP/9001` app traffic still works.
  - *Test 3 (Outbound TLS SNI Block):* Run `curl -v https://example.com` from Dashboard or Counting and confirm Suricata blocks it mid-TLS handshake via `tls.sni` (no TLS decryption needed) and logs the alert in CloudWatch Logs.
- **Phase 9 — GWLB + `gwlbtun` Firewall** (`scenarios/gwlb-gwlbtun-firewall/`, *Planned*): Builds on Phase 8 by running `gwlbtun` (`aws-gateway-load-balancer-tunnel-handler`) on the Ubuntu appliance to unwrap GENEVE (`UDP/6081`) into separate plain virtual interfaces (`gwi-<vpce-id>` / `gwo-<vpce-id>`) per GWLB Endpoint, enabling standard Linux `iptables`/`nftables` filtering, per-endpoint policies, and packet modification.
  - *Test 1 (Per-GWLBE Policy Separation):* Confirm `gwlbtun` creates separate virtual interfaces for the Dashboard Ingress GWLBE and Inspection Egress/East-West GWLBE, and apply an `iptables` block rule to only one endpoint without affecting the other.
  - *Test 2 (Inner-Packet `iptables` Filtering + TCP RST):* Block a test port on the decapsulated interface using `iptables` with `--reject-with tcp-reset` so the client receives an immediate reset instead of a silent timeout.
  - *Test 3 (Plain Inner-Packet Inspection):* Run `tcpdump` on a `gwi-*` interface via SSM to verify plain, un-encapsulated inner traffic (`10.10.x.x ↔ 10.30.x.x`) before `gwlbtun` re-encapsulates it back to GWLB.

---

## Scenario Design Approach
- **One scenario at a time:** Each scenario deploys only the resources needed for that specific test.
- **Isolated state:** Each folder under `scenarios/` manages its own `terraform.tfstate` and `terraform.tfvars`.
- **Shared modules:** Common infrastructure lives in `modules/` so scenarios stay short and easy to read.
- **Internal ALBs everywhere:** Public entry always passes through a Public NLB first; ALBs remain internal-facing.

---

## Getting Started
Pick one scenario folder, copy the example variables file, and replace the placeholders with your own AWS profile, domain, and tags:

```powershell
cd scenarios/simple-routing   # or weighted-routing / failover-routing / latency-routing / geolocation-routing / waf-protection / squid-egress-proxy
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, private_zone_name, tags, etc.)
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

Open the `dashboard_url` (or `public_url` in Phases 4–5) output in your browser (allow 2–4 minutes for instance bootstrap and target health checks). See each scenario's `README.md` for verification steps and `terraform destroy` cleanup instructions.

## Notes
- **Outbound HTTPS on Dashboard:** Dashboard App SG includes egress `TCP/443 -> 0.0.0.0/0` so EC2 instances can download app packages and register with AWS SSM through the NAT Gateway.
- **Single NAT Gateway:** Lab scenarios use one public subnet and one NAT Gateway for simplicity. For production, deploy NAT Gateways across multiple Availability Zones.
- **No SSH keys required:** Instances have no public IPs and are managed via AWS SSM Session Manager.
