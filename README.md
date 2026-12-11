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
│   ├── simple-routing.png       # Architecture diagram for Phase 1
│   └── weighted-routing.png     # Architecture diagram for Phase 2
├── modules/
│   ├── counting-stack/          # Counting VPC, private subnets, internal ALB, EC2, optional DynamoDB endpoint
│   ├── dashboard-stack/         # Dashboard VPC, public/private subnets, IGW, NAT GW, Public NLB -> Internal ALB -> EC2
│   ├── dynamodb-global-table/   # Multi-region DynamoDB Global Table + EC2 IAM read/write policy
│   ├── iam-ssm/                 # Shared IAM role and instance profile for SSM Session Manager
│   ├── tgw-peering/             # Inter-Region Transit Gateway peering + cross-region static routes
│   └── transit-gateway/         # Regional Transit Gateway, VPC attachments, custom route table, egress routes
├── scenarios/
│   ├── failover-routing/        # Phase 3: Cross-region Route 53 Failover Routing lab
│   ├── simple-routing/          # Phase 1: Single-region Route 53 Simple Routing lab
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

> **Note:** The components below are **implemented in this repository** for Phases 1–3 (deployed per scenario in your own AWS account). Phases 4–7 in the roadmap are **planned** and have not been created yet.

| Component | What it is | Why it is used | How it interacts |
| :--- | :--- | :--- | :--- |
| **Terraform (`>= 1.10.0`)** (`hashicorp/aws ~> 6.75`, `hashicorp/time ~> 0.14`) | Infrastructure as Code tool | Builds, updates, and destroys each lab scenario cleanly and repeatably | Composes shared `modules/` inside each independent `scenarios/` folder |
| **Amazon VPC, Subnets, Route Tables, IGW & NAT Gateway** | Isolated virtual networks | Separates public entry (Dashboard) from private workloads (Counting) | Dashboard VPC hosts the IGW and single NAT Gateway; Counting VPCs use private subnets only and send internet traffic to Dashboard's NAT Gateway |
| **AWS Security Groups** | Stateful instance/LB firewalls | Enforces least-privilege access using standalone ingress/egress rules | Uses strict SG-to-SG references (`strict_sg_references = true`), `/24` cross-TGW subnet rules, and `TCP/443`-only private EC2 egress across Phases 1–3 |
| **Public Network Load Balancer (NLB)** | Layer 4 public load balancer (`TCP/80`) | Provides a stable public entry point per AZ | Forwards TCP traffic to the internal Dashboard ALB (`ALB`-type target group) |
| **Internal Application Load Balancers (ALBs)** | Layer 7 internal load balancers | Handles HTTP routing and health checks (`HTTP/80` Dashboard, `HTTP/9001` Counting) | **All ALBs stay internal-facing across every scenario**; Dashboard ALB sits behind the Public NLB, and Counting ALBs sit behind Transit Gateway |
| **AWS Transit Gateway (TGW) & TGW Peering** | Central network hub | Connects VPCs without mesh peering and centralizes outbound NAT | Connects Dashboard and Counting VPCs in Phase 1; peers primary and secondary Regions over the AWS backbone in Phases 2–3 |
| **Amazon Route 53 Private Hosted Zone** | Internal DNS zone (`internal.example.com`) | Gives Dashboard a clean, stable DNS name instead of changing ALB DNS names | Resolves `counting.<private_zone_name>` inside attached VPCs using health-aware Alias `A` records |
| **Amazon EC2 (Amazon Linux 2023) & `.tftpl` User Data** | Private `t3.micro` compute instances | Runs the Dashboard (`:9002`) and Counting (`:9001`) services | Configured with IMDSv2, encrypted `gp3` volumes, and startup scripts (HashiCorp demo binaries in Phase 1; synced Python/`boto3` service in Phases 2–3) |
| **Amazon DynamoDB Global Table & Gateway VPC Endpoints** *(Phases 2–3)* | Serverless multi-region NoSQL table + private VPC endpoint | Keeps the counter value synced across Regions at near-zero cost without routing DB traffic through NAT | Counting EC2s read/write locally via free DynamoDB Gateway VPC Endpoints; AWS replicates updates privately across Regions |
| **AWS IAM & SSM Session Manager** | Instance roles + remote shell service | Lets you connect and run test commands without SSH keys, public IPs, or bastion hosts | Attached to every EC2 instance; outputs ready-to-use `aws ssm` commands |

### Why NLB, Transit Gateway, and Route 53?
| Service | Problem it solves | Benefit |
| :--- | :--- | :--- |
| **NLB** (in front of ALB) | ALB IP addresses change over time, so firewalls needing fixed IPs cannot allowlist an ALB directly. | Provides static IPs per AZ at Layer 4 while the internal ALB still handles Layer 7 HTTP routing. |
| **Transit Gateway** | VPC peering is 1:1, does not transit traffic, and does not share NAT gateways easily. | Uses a hub-and-spoke design with one attachment per VPC and centralized NAT egress (Counting VPCs need no NAT or IGW). |
| **Route 53 Private Hosted Zone** | AWS-generated ALB DNS names are long and change if recreated. | Provides one clean internal name (`counting.internal.example.com`) with free health-aware Alias queries, visible only inside attached VPCs. |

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
| Phase&nbsp;4 | Latency-Based Routing | Multi-region public Route 53 Latency routing pointing to regional Public NLBs (all ALBs stay internal-facing) | Planned | TBD |
| Phase&nbsp;5 | Geolocation Routing | Multi-region public Route 53 Geolocation routing (`SG`, `US`, and `*` Default) pointing to regional Public NLBs | Planned | TBD |
| Phase&nbsp;6 | AWS WAF Protection | Regional AWS WAFv2 Web ACL attached to the Internal ALB (Managed Rules, rate limiting, SQLi protection, encrypted logs) | Planned | TBD |
| Phase&nbsp;7 | Squid Egress Proxy | Centralized outbound Layer 7 domain filtering via a Squid forward proxy behind an Internal NLB (`TCP/3128`) over Transit Gateway | Planned | TBD |

### Upcoming Phases (Planned)
- **Phase 4 — Latency-Based Routing** (`scenarios/latency-routing/`, *Planned*): Introduces public Route 53 DNS delegation and deploys regional `dashboard-stack` entry points (`Public NLB -> Internal ALB -> EC2`) in two Regions without TGW, routing internet users to the lowest-latency Public NLB.
- **Phase 5 — Geolocation Routing** (`scenarios/geolocation-routing/`, *Planned*): Reuses Phase 4's multi-region Public NLB architecture and public Route 53 delegation to route traffic based on user country/location (`SG`, `US`, and `*` default).
- **Phase 6 — AWS WAF Protection** (`scenarios/waf-protection/`, *Planned*): Adds a reusable `waf-regional` module and attaches an AWS WAFv2 Web ACL to the Internal Dashboard ALB (since AWS WAF attaches to ALB, not NLB, and NLB preserves client IPs) to test Managed Rules, rate limits, and logging.
- **Phase 7 — Squid Egress Proxy** (`scenarios/squid-egress-proxy/`, *Planned*): Extends Phase 1 with a centralized Squid forward proxy behind an Internal NLB (`TCP/3128`) in the Dashboard VPC, restricting Counting VPC outbound traffic over TGW to approved domains only.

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
cd scenarios/simple-routing   # or weighted-routing / failover-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile, private_zone_name, tags, etc.)
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

Open the `dashboard_url` output in your browser (allow 2–4 minutes for instance bootstrap and target health checks). See each scenario's `README.md` for verification steps and `terraform destroy` cleanup instructions.

## Notes
- **Outbound HTTPS on Dashboard:** Dashboard App SG includes egress `TCP/443 -> 0.0.0.0/0` so EC2 instances can download app packages and register with AWS SSM through the NAT Gateway.
- **Single NAT Gateway:** Lab scenarios use one public subnet and one NAT Gateway to keep costs low. For production, deploy NAT Gateways across multiple Availability Zones.
- **No SSH keys required:** Instances have no public IPs and are managed via AWS SSM Session Manager.
