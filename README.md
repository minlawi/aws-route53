# Dashboard ↔ Counting over Transit Gateway (Terraform)

## Traffic flow
```
User ─► NLB (public, TCP/80) ─► ALB (internal, HTTP/80) ─► Dashboard App :9002
Dashboard App ─► http://counting.internal.helloklaus.xyz:9001
             ─► (TGW) ─► Counting ALB (internal, HTTP/9001) ─► Counting App :9001
Counting VPC internet egress ─► TGW ─► Dashboard VPC ─► NAT GW ─► IGW
```

## Structure
| Path | Purpose |
|---|---|
| `modules/iam-ssm/` | Shared EC2 IAM role + instance profile for SSM Session Manager |
| `modules/dashboard-stack/` | Dashboard VPC, public/private subnets, IGW, NAT, Public NLB → Internal ALB → Dashboard EC2, optional public DNS |
| `modules/counting-stack/` | Counting VPC, private subnets, internal ALB → Counting EC2, optional DynamoDB Gateway VPC Endpoint |
| `modules/transit-gateway/` | Transit Gateway, VPC attachments, custom TGW route table, centralized NAT egress routes |
| `modules/tgw-peering/` | Inter-Region Transit Gateway peering attachment + accepter + cross-region static routes |
| `modules/dynamodb-global-table/` | Multi-region DynamoDB Global Table (`PAY_PER_REQUEST`) + EC2 IAM read/write policy attachment |
| `scenarios/simple-routing/` | **Phase 1:** Single-region baseline (Dashboard + Counting v1 + Route 53 Simple Alias) |
| `scenarios/weighted-routing/` | **Phase 2:** Multi-region Weighted Routing (Singapore v1 + Tokyo v2 via TGW Peering + DynamoDB Global Table) |

## Usage
Each scenario has its own isolated Terraform state and `terraform.tfvars`. Pick one scenario to deploy:

```powershell
cd c:\Users\Lawi\Desktop\aws\terraform\scenarios\simple-routing   # or weighted-routing
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars (set aws_profile and required variables)
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```
Open the `dashboard_url` output (wait 2–4 minutes for targets to become healthy). See each scenario's `README.md` for verification and cleanup steps.

## Notes
- Deviation from diagram: Dashboard App SG has an extra **egress TCP/443 to 0.0.0.0/0** so the
  instance can download the app, reach package repos and SSM through the NAT gateway.
- Single NAT gateway / single public subnet matches the diagram. For production add a second
  public subnet (and NAT per AZ) to `dashboard_public_subnet_cidrs`.
- Instances are managed via SSM Session Manager – no SSH key or bastion required.

### Why NLB, TGW and Route 53?
| Service | Problem it solves | Benefit |
|---|---|---|
| **NLB** (in front of ALB) | ALB IPs change; clients/firewalls needing fixed IPs can't allowlist an ALB. | Static IP per AZ (or Elastic IP), ultra-low latency L4, millions of req/s, while the ALB still does L7 routing. |
| **Transit Gateway** | VPC peering is 1:1 and non-transitive – N VPCs need N×(N-1)/2 peerings, and no shared egress. | Hub-and-spoke: one attachment per VPC, central route tables, centralized NAT egress (Counting VPC needs no NAT/IGW → lower cost, smaller attack surface). |
| **Route 53 Private Hosted Zone** | ALB DNS names are long, AWS-generated, and change if the ALB is recreated; hardcoding them couples services. | Stable internal name (`counting.internal.helloklaus.xyz`), Alias to ALB (free queries, health-aware), only resolvable inside associated VPCs. |

### Lab coverage vs. JD – L3 Network & Firewall Engineer
| JD domain / responsibility | Done in this lab | Status |
|---|---|---|
| **VPC, subnets, routing** | 2 VPCs, public/private tiers across AZs, per-tier route tables (local / IGW / NAT / TGW). | ✅ |
| **Transit Gateway** | Custom TGW route table (default assoc/propagation disabled), static routes, **centralized egress** (Counting → TGW → Dashboard NAT) incl. return route in public RT. | ✅ |
| **Security Groups** | 5 least-privilege SGs, SG-to-SG reference (NLB → ALB), one rule per resource (`aws_vpc_security_group_*_rule`). | ✅ |
| **Policy / rule review** | Reviewed diagram rules; identified gap (app needs 443 egress for bootstrap/SSM) and documented the deviation. | ✅ |
| **ALB / NLB** | Public NLB (TCP/80) → ALB-type target group → internal ALB (HTTP/80) → app; internal ALB across TGW; health checks tuned. | ✅ |
| **Route 53** | Private hosted zone associated with 2 VPCs, Alias A record (simple routing) to internal ALB. | ✅ |
| **L3 troubleshooting / RCA** | `terraform destroy` failed with `ResourceInUse` on ALB listener → root cause: NLB target still draining (300s deregistration delay) → fix: `deregistration_delay = 0` + `time_sleep` destroy ordering. | ✅ |
| **Controlled change** | IaC with pinned providers, `plan` before `apply`, remote state + locking option, documented backout (`destroy`). | ✅ |
| **Documentation** | Architecture diagram, traffic flow, SG/route tables, this README. | ✅ |
| **Security hardening** | IMDSv2, encrypted EBS, default SG locked down, SSM instead of SSH, no public IPs on instances. | ✅ |
| **NACLs** | Not yet (default NACL). | ⬜ Next |
| **VPN** (Site-to-Site, BGP/static to TGW) | Not yet. | ⬜ Next |
| **AWS Network Firewall** (inspection VPC on TGW) | Not yet. | ⬜ Next |
| **WAF** (on ALB) | Not yet. | ⬜ Next |
| **GWLB** + **Palo Alto** VM-Series | Not yet. | ⬜ Next |
| **Squid** proxy (egress filtering) | Not yet. | ⬜ Next |
| **Network optimisation / observability** | Not yet (VPC Flow Logs, TGW Flow Logs, Reachability Analyzer). | ⬜ Next |
