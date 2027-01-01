# Live response and hunting

Velociraptor 0.77.6 runs next to the Wazuh manager and covers both endpoints. The two tools have separate jobs:

| Job | Tool |
|---|---|
| Detection around the clock, central log storage, host isolation | Wazuh |
| Deep look at one host, fleet-wide hunts, evidence packages | Velociraptor |

| Report | Question | Result |
|---|---|---|
| [HUNT-01](HUNT-01-inc01-iocs.md) | Does any host still carry traces of INC-01? | 2 of 2 hosts answered, no leftovers |
| [LR-01](LR-01-live-response-drill.md) | Can a suspicious process be found, explained and removed remotely? | Found and explained; file removed remotely, confirmed by Wazuh |

Hunt artifact: [Custom.INC01.IOCHunt.yaml](artifacts/Custom.INC01.IOCHunt.yaml), one file for Windows and Linux.

## How the server is protected

The Velociraptor client runs as `SYSTEM` on Windows and `root` on Linux, so whoever controls the server controls every endpoint.

- The client port 8000 listens on the WireGuard address only, and the web console on `127.0.0.1` only, reached through SSH ([listening ports](../evidence/LR-01/LR-01-manager-20261230-1130-velociraptor-install.txt)).
- The server runs in a container as an unprivileged user, with a read-only root file system, no Linux capabilities and a memory limit.
- The server configuration (it holds the CA private key), the client installers and the evidence packages are never committed.
