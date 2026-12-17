# Support ticket workflow (ITSM)

How support requests for the agent are handled, modelled on ITIL practices and run in the lab with
Jira Service Management (Free plan) or GitHub Issues.

## Ticket types

| Type | Meaning | Example |
|---|---|---|
| **Incident** | Something that worked is broken | Agent on 30 endpoints shows Disconnected |
| **Service request** | A standard, pre-approved request | Open TCP 1514 for a new subnet; create a viewer account |
| **Problem** | Root cause behind repeated incidents | Agents disconnect every night because of a backup job's firewall profile |
| **Change** | Planned modification with risk | Upgrade all agents to a new version |

## Priority = impact × urgency

| | Urgency high (blocks work now) | Urgency medium | Urgency low |
|---|---|---|---|
| **Impact high** (many endpoints, servers, protection off) | P1 | P2 | P3 |
| **Impact medium** (a team, some endpoints) | P2 | P3 | P4 |
| **Impact low** (one endpoint) | P3 | P4 | P4 |

## Service targets used in the lab

| Priority | First response | Workaround or fix target |
|---|---|---|
| P1 | 15 min | 4 h |
| P2 | 1 h | 8 h |
| P3 | 4 h | 3 working days |
| P4 | 1 working day | Planned |

## Lifecycle

`New → Assigned → In progress → Waiting for customer → Resolved → Closed`
A resolved ticket closes after confirmation from the requester (or after 3 working days without reply).

## Escalation levels

| Level | Who | Handles |
|---|---|---|
| L1 | Support / deployment engineer | Guided installs, connectivity, accounts, known errors in the playbook |
| L2 | Senior engineer / SOC L2 | Config and rule issues, performance, unknown errors, security events |
| L3 | Vendor / product developers | Defects in the agent (file a defect with diagnostics) |

Escalate when: the playbook does not fix it, the cause looks like a product defect, or the priority is P1.

## What every ticket must contain

- Requester, affected hosts (count and names), OS, agent version
- Exact symptom and when it started; what changed recently
- Checker output and diagnostics archive
- Steps taken, with timestamps
- Resolution and root cause on closure; link to a knowledge-base article if one was written

## Message templates

**Acknowledge (within first-response target)**
> We have received your request about <symptom> on <hosts>. Priority <P>. We are checking <first step> and will update you by <time>.

**Need information**
> To continue we need <item>. Please run `Test-AgentConnectivity.ps1` on one affected machine and attach the output.

**Resolved**
> The issue was caused by <root cause>. We <fix>. Please confirm the agents show Active on your console; the ticket closes automatically in 3 working days.

## Lab exercises

Each fault-injection case in [TC-OPS](../test-cases/TC-OPS-operations-support.csv) is also handled as a ticket from start to close. The tickets (exported or screenshotted) are the evidence that the workflow was practised, not only described.
