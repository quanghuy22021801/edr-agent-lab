# HUNT-01: INC-01 indicators across the fleet

> Run on 2026-12-30 at 18:35 (UTC+7) in my own lab, five days after the [INC-01](../incidents/INC-01/README.md) clean-up. Hunt ID `H.DCQEOR537V9G4`.

**Hypothesis:** after the clean-up, no endpoint still carries traces of INC-01.
**Result:** both hosts answered without errors, and no leftovers were found in the places searched.

## What was searched

| Indicator | Windows | Linux |
|---|---|---|
| SHA-256 of `invoice_update.ps1`, whatever the file is called | yes | yes |
| File names `invoice_update.ps1` and `lsass.dmp` | yes | yes |
| Local account `svc_backup` | yes | yes |
| Run key `OneDriveUpdate`, task `MicrosoftEdgeUpdateCheck` | yes | – |
| `svc_backup` or `devops` in the `sudo` group | – | yes |

Folders: `C:\Users`, `C:\ProgramData`, `C:\Windows\Temp`; `/home`, `/root`, `/tmp`, `/var/tmp`.

## Positive control

"Nothing found" only means something if the hunt can find things. The copy of the script quarantined during INC-01 is still on the Windows host under a different name, so the hunt had to return exactly that file.

## Result

| Check | Expected | Observed |
|---|---|---|
| Hosts scheduled / finished | 2 / 2 | 2 / 2 |
| Hosts with errors | 0 | 0 |
| Rows returned | 1, the quarantined copy | 1, `C:\ProgramData\EDRTest\Quarantine\96D7F4BA…F9F0.quar`, `Expected = true` |

Evidence: [hunt overview](../evidence/HUNT-01/HUNT-01-fleet-20261230-2007-hunt-overview.png), [result row](../evidence/HUNT-01/HUNT-01-win-assets-01-20261230-2008-hunt-result.png).

The file had been renamed and given a new extension, and was still found, because the hash depends on the content and not on the name.

## Limits

- It covers the folders above at one point in time, not the whole disk.
- Only files of exactly 405 bytes were hashed, to keep the hunt cheap. A modified copy would be missed unless it kept its name.
- Run keys are read from loaded user profiles only. The workstation user was logged on.
- The Linux host had no planted control file. The Linux part of the query was tested beforehand in a separate container.
