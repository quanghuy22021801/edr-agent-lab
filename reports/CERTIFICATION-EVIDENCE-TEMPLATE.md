# Certification evidence pack: <agent version>

Security products are often submitted for certification or customer acceptance (national product
certification, AV-TEST/AV-Comparatives style evaluations, or a customer's security review). Reviewers ask
for traceable proof, not claims. This pack maps each required property to the test cases and evidence
that demonstrate it.

| Property claimed | Requirement | Test cases | Result | Evidence (path + SHA-256) |
|---|---|---|---|---|
| Detects known test malware file | REQ-DET-02 | DET-01, DET-02 | | |
| Detects persistence and privilege changes | REQ-DET-03 | DET-03..08 | | |
| Detection latency | REQ-DET-01 | DET-09 | | |
| Response actions available and audited | REQ-RSP-01/02 | DET-11..19 | | |
| Tamper resistance | REQ-SP-01/02 | SP-01..12 | | |
| Resource usage within limits | REQ-PERF-01..03 | PERF-01..07, PERF-11 | | |
| Stability | REQ-STAB-01 | PERF-08..10 | | |
| Works offline without silent data loss | REQ-OFF-01..03 | OFF-01..10 | | |
| Clean install, upgrade, rollback, removal | REQ-INST-01 | INST-01..13 | | |
| Supported platforms and coexistence | REQ-COMP-01/02 | COMP-01..11 | | |
| Deployable and supportable at scale | REQ-OPS-01..05 | OPS-01..12 | | |

## Integrity

- Evidence files are listed in [evidence/](../evidence/README.md) with SHA-256 hashes.
- Each result row references the release test report and the Git commit of the test cases used.
- Known limitations are stated explicitly rather than omitted.
