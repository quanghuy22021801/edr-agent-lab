# Comparative run: product B (commercial EDR sensor)

The full suite runs against the Wazuh agent. To show the same method on a commercial EDR with its own
kernel-level sensor, the 33 P1 cases of TC-DET, TC-SP, TC-PERF and TC-OFF are re-run against
**LimaCharlie** (free tier, up to 2 endpoints) and recorded side by side in
[product-b-results.csv](product-b-results.csv).

## Procedure

1. Revert `win11-01` and `ubu2204-01` to `S0`, install the LimaCharlie sensor with an installation key,
   confirm both sensors are online, snapshot `S4-productB`.
2. For each case, adapt only the product-specific parts (console, response command names, service and
   process names) and keep the rest of the steps identical, so results stay comparable.
3. Record `productB_result` and, in `difference_notes`, what behaved differently and why
   (for example: kill blocked by self-protection, isolation available natively, different event delay).
4. Product-specific details (response commands, sensor names, self-protection settings) come from the
   vendor documentation for the version in use; note the version in the evidence.

## What to look for

| Area | Typical differences between a user-mode agent and a kernel-level EDR sensor |
|---|---|
| Self-protection | Kernel callbacks can block service stop, process kill and file tampering even for local admins |
| Response | Isolation and kill are built in and audited in the console |
| Performance | Kernel collection is cheaper per event but adds boot-time and driver-stability risk |
| Offline | Cloud sensors usually buffer to disk; check what survives a reboot |

The point is not to rank products, but to show the same test design and evidence standard applied to both.
