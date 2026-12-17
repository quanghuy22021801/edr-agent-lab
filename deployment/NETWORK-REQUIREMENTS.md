# Network requirements

What has to be open, resolvable and reachable before an agent can work. This is the first thing a deployment engineer confirms with the customer's network team.

## Port matrix

| Source | Destination | Port / protocol | Purpose | Required |
|---|---|---|---|---|
| Endpoint (agent) | Manager | TCP 1514 | Event data and commands (encrypted) | Yes |
| Endpoint (agent) | Manager | TCP 1515 | Enrollment (registration), only during first connection | Yes, at install |
| Admin workstation | Dashboard | TCP 443 | Web console | Yes |
| Admin / scripts | Manager API | TCP 55000 | REST API (automation, response actions) | For automation |
| Manager | Indexer | TCP 9200 | Alert storage and search | Server side |
| Endpoint | Package repository or file share | TCP 443 / SMB 445 | Downloading the installer | During rollout |
| Endpoint | NTP server | UDP 123 | Time sync (wrong time breaks correlation) | Yes |
| Endpoint | DNS server | UDP/TCP 53 | Resolve the manager name, if an FQDN is used | If FQDN |

Values are Wazuh 4.x defaults; confirm them against the server configuration you deploy against.

## Firewall rules to request

Request rules in this form, so the network team can apply them without guessing:

| # | Source | Destination | Service | Action | Reason |
|---|---|---|---|---|---|
| 1 | Endpoint subnets (for example 10.10.20.0/24) | Manager 10.10.10.10 | TCP 1514, 1515 | Allow | EDR agent communication |
| 2 | Admin subnet 192.168.210.0/24 | Dashboard 10.10.10.10 | TCP 443 | Allow | EDR console |
| 3 | Any | Manager | Any other | Deny, log | Least privilege |

Lab implementations:

```powershell
# Windows endpoint: verify outbound is not blocked by a local rule
Get-NetFirewallRule -Direction Outbound -Action Block -Enabled True | Get-NetFirewallPortFilter | Where-Object RemotePort -in 1514, 1515
```

```bash
# Linux manager: allow agents from the endpoint subnet
sudo iptables -A INPUT -p tcp -s 10.10.20.0/24 -m multiport --dports 1514,1515 -j ACCEPT
```

On pfSense: a pass rule on the endpoint VLAN interface, source endpoint net, destination manager host, ports 1514–1515.

## Name resolution

- Prefer an FQDN for the manager (for example `edr.lab.local`) so the server can move without reconfiguring every endpoint.
- Every endpoint must resolve it to the same address: check with `Resolve-DnsName edr.lab.local` or `dig +short edr.lab.local`.
- A wrong or stale DNS record is one of the most common causes of "agent never connects".

## Proxies and NAT

- Agent traffic on 1514/1515 is raw TCP with its own encryption, **not HTTP**. A web proxy cannot carry it; endpoints behind a mandatory web proxy need a direct firewall path or a TCP forwarder.
- Behind NAT, all agents may appear to come from one address. The server must accept enrollment and data from that address, and agent names must stay unique.
- The installer download (HTTPS) may go through the proxy; agent traffic does not.

## Pre-deployment checklist

- [ ] Ports 1514 and 1515 reachable from a sample endpoint in every subnet (`Test-AgentConnectivity.ps1` / `check_agent_connectivity.sh`)
- [ ] Manager name resolves correctly everywhere
- [ ] Endpoint clocks within 1 minute of the server
- [ ] Local antivirus exclusions agreed for the agent folder, if the customer requires them
- [ ] Installer reachable from endpoints (share or repository)
- [ ] Admin accounts and roles prepared ([ACCESS-MANAGEMENT.md](ACCESS-MANAGEMENT.md))
