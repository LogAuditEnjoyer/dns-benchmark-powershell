[README.md](https://github.com/user-attachments/files/24136482/README.md)
# DNS Benchmark (PowerShell)

Benchmark DNS resolvers by timing real DNS lookups against multiple DNS servers (L3/Lumen, Google, Cloudflare, Quad9) and optionally including the DNS servers currently configured on your PC.

## What it does
- Sends DNS queries using `Resolve-DnsName`
- Measures latency (ms) per resolver
- Reports `OK` / `FAIL` and latency stats across multiple iterations (Avg/Min/Max)
- **Does not** change your system DNS settings

## Requirements
- Windows 10/11
- PowerShell 5.1+ (or PowerShell 7+)
- Outbound DNS (UDP/TCP 53) allowed to the tested resolvers

## Files
- `DnsBenchmark-Pro.ps1` — main script
- `README.md` — this file

## Quick start
From PowerShell in the script folder:

```powershell
.\DnsBenchmark-Pro.ps1
```

If scripts are blocked, run once (recommended scope: CurrentUser):

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

## Common examples

### Benchmark public resolvers (default)
```powershell
.\DnsBenchmark-Pro.ps1
```

### Include your PC’s current DNS servers in the test
```powershell
.\DnsBenchmark-Pro.ps1 -IncludeLocalDns
```

### Run more iterations for steadier results
```powershell
.\DnsBenchmark-Pro.ps1 -Iterations 5 -IncludeLocalDns
```

### Change the test domain / record type
```powershell
.\DnsBenchmark-Pro.ps1 -Domain "www.microsoft.com" -RecordType A
```

### Clear local Windows DNS cache before running
```powershell
.\DnsBenchmark-Pro.ps1 -ClearCache
```

## Output fields
- `Server` — DNS resolver IP tested
- `Status` — `OK` if all iterations succeeded, otherwise `FAIL`
- `AvgMs`, `MinMs`, `MaxMs` — latency statistics in milliseconds
- `Error` — failure reason (only shown when `FAIL`)

## Default resolvers included
- **L3 / Level3 / Lumen**: `4.2.2.1`–`4.2.2.6`, `209.244.0.3`, `209.244.0.4`
- **Google**: `8.8.8.8`, `8.8.4.4`
- **Cloudflare**: `1.1.1.1`, `1.0.0.1`
- **Quad9**: `9.9.9.9`, `149.112.112.112`

## Notes / troubleshooting
- Some resolvers don’t reply to **ping (ICMP)** but still answer DNS—use the script output, not ping.
- Results can vary due to **anycast routing** and caching. Run 3–5 times and compare averages.
- If many resolvers show `FAIL`, check firewall/VPN/corporate network DNS restrictions.

## License (optional)
MIT is a good default for small scripts. Add a `LICENSE` file if you want it open-source.
