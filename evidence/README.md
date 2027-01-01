# Evidence

## Layout

```
evidence/
  <CASE-ID>/
    <CASE-ID>-<host>-<YYYYMMDD-HHMM>-<short-desc>.png|csv|txt|json
  raw/            # large or sensitive files (diagnostic zips, ETL traces, dumps); git-ignored
  SHA256SUMS.txt  # hashes of every committed evidence file
```

Example: `evidence/OFF-01/OFF-01-win11-01-20261215-1042-server-count.png`.

## Rules

1. Every executed case (Pass, Fail, Blocked) points to at least one evidence file.
2. Screenshots show the timestamp and the host name. Crop if needed; the only edits allowed are grey bars over account identifiers.
3. Remove secrets before committing: agent keys, passwords, tokens. Private lab IPs may stay.
4. Raw traces and dumps stay in `raw/` (not committed); record their hash and where they are kept.
5. Update `SHA256SUMS.txt` after adding files:
   - Linux: `sha256sum evidence/*/* > evidence/SHA256SUMS.txt`
   - Windows: `Get-ChildItem evidence -Recurse -File | Get-FileHash`
6. Results are stated exactly as observed. If something was not run, the case stays `Not Run`.
