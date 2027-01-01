# Pre-deployment assessment

> Read-only check before any change, as on a customer site. 2026-12-17, times are UTC+7.

**Conclusion: go.** Both agents are registered and can reach the manager on the event port. Two findings to keep in mind: enrolment of new agents is blocked, and the endpoints do not synchronise their clocks.

## Manager

| Check | Result |
|---|---|
| Version | Wazuh 4.14.11 |
| Services | manager, indexer, dashboard and Filebeat active |
| Listening ports | 1514 events, 1515 enrolment, 55000 API, 443 dashboard; 9200 on localhost only |
| Firewall on the tunnel | TCP 22, 443, 1514 and UDP 5514 accepted, the rest rejected |
| Resources | 74 GB disk free; 9.9 GB memory, 3.8 GB available |

## Endpoints

| Check | win-assets-01 (agent 002) | ubuntu-endpoint (agent 001) |
|---|---|---|
| Zone and address | USER, 10.10.50.30 | APP_SERVER, 10.10.30.20 |
| Service | running, automatic start | active, enabled at boot |
| Manager address | 10.99.0.1 | 10.99.0.1 |
| TCP 1514, events | open | open |
| TCP 1515, enrolment | closed | closed |
| Local firewall blocking | none | none |
| Registered with the manager | yes | yes |
| Clock | local clock, no successful sync recorded | not synchronised |

Both agents were offline when the manager list was taken. They were online and in sync with their groups on 20 December ([check](../TELEMETRY/TELEMETRY-manager-20261220-group-config-sync.txt)).

## Findings

| # | Finding | Impact | Recommendation |
|---|---|---|---|
| 1 | TCP 1515 is listening on the manager but not accepted by its firewall on the tunnel | Existing agents work. A new agent could not enrol | Open 1515 on the tunnel only while enrolling ([network requirements](../../deployment/NETWORK-REQUIREMENTS.md)) |
| 2 | Neither endpoint synchronises its clock | Timelines across hosts can drift | Use one time source; compare clocks before measuring detection time |
| 3 | `tracert` and `tracepath` show nothing beyond the firewall | Looks like a network fault, but ICMP is simply filtered | Judge the path by the TCP test, not by ping |

## Evidence

[Manager](BASELINE-manager-20261217-baseline.txt) · [Windows endpoint](BASELINE-win-assets-01-20261217-1149-connectivity.txt) · [Linux endpoint](BASELINE-ubuntu-endpoint-20261217-1203-connectivity.txt)
