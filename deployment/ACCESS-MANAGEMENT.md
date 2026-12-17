# Access management: console accounts and roles

Who can see alerts, who can change policy, who can trigger response actions. Least privilege applies to the security tool itself: a compromised admin account on an EDR console can disable protection everywhere.

## Role model used in the lab

| Role | Can | Cannot | Typical holder |
|---|---|---|---|
| `soc-viewer` | View agents, alerts, dashboards | Change anything, run response | SOC L1 analyst, auditor |
| `soc-responder` | Viewer rights + trigger response actions (isolate, kill, quarantine) | Change policy, manage users | SOC L2 |
| `edr-operator` | Manage agents and groups, deploy configuration | Manage users, run response | Deployment / support engineer |
| `edr-admin` | Everything, including users and roles | | Two named people only |

Wazuh implements this with its RBAC model (users, roles, policies, rules) on the API and dashboard. Exact menus and policy names depend on the version; check the RBAC section of the documentation for yours.

## Account lifecycle

| Event | Action | Evidence |
|---|---|---|
| New staff | Ticket with manager approval → create named account → assign the minimum role | Ticket ID, account creation entry |
| Role change | Ticket → change role → remove old rights the same day | Before/after role list |
| Leaver | Disable account on the last working day; remove within 30 days | Disabled date |
| Quarterly review | Export users and roles; owners confirm each account | Signed review |

Rules: no shared accounts; the built-in admin account gets a long random password stored in a vault and is used only for emergencies; every change goes through a ticket.

## Verification checklist (run after each change)

- [ ] Log in as the account and confirm it sees what it should
- [ ] Try one action outside its role (for example a viewer triggers isolation) and confirm it is refused
- [ ] The change appears in the server's audit trail
- [ ] The ticket is updated with the result

## In a domain

In companies the four roles are mapped to **Active Directory security groups** (for example `GG-EDR-Viewer`, `GG-EDR-Responder`, `GG-EDR-Operator`, `GG-EDR-Admin`) and the console reads group membership through LDAP or SSO. Joining or leaving a group is then the only change needed when people join, move or leave. In the lab, create these groups on `dc01` and document how they would map to the console roles; if the console version in use supports LDAP/SSO mapping, connect it and test OPS-09 with domain accounts.
