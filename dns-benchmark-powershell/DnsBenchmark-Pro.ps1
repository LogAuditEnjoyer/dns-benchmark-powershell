<#
.SYNOPSIS
  Benchmarks DNS resolver performance by timing DNS lookups against multiple DNS servers.

.DESCRIPTION
  Sends DNS queries to each server using Resolve-DnsName and measures query time in milliseconds.
  Optionally includes the DNS servers currently configured on this PC (active adapters).
  Outputs OK/FAIL per server and latency statistics (Avg/Min/Max) across multiple iterations.

.PARAMETER Domain
  The domain name to resolve for benchmarking (default: www.cloudflare.com).

.PARAMETER RecordType
  DNS record type to query (default: A).

.PARAMETER Iterations
  Number of timed queries per server (default: 3). Higher is more stable.

.PARAMETER IncludeLocalDns
  When set, adds the DNS servers currently configured on this PC to the benchmark list.

.PARAMETER ClearCache
  When set, clears the local Windows DNS client cache before running (Clear-DnsClientCache).

.PARAMETER TimeoutSec
  Timeout (seconds) per query attempt. Resolve-DnsName timeout behavior can vary by environment;
  this parameter is used as a best-effort guard.

.EXAMPLE
  .\DnsBenchmark.ps1

.EXAMPLE
  .\DnsBenchmark.ps1 -Domain "www.microsoft.com" -Iterations 5 -IncludeLocalDns -ClearCache

.NOTES
  - This script DOES NOT change system DNS settings.
  - Some resolvers may not respond to ICMP ping while still answering DNS normally.
#>

[CmdletBinding()]
param(
  [Parameter(Mandatory=$false)]
  [ValidateNotNullOrEmpty()]
  [string]$Domain = "www.cloudflare.com",

  [Parameter(Mandatory=$false)]
  [ValidateSet("A","AAAA","CNAME","TXT","MX","NS","SOA","SRV")]
  [string]$RecordType = "A",

  [Parameter(Mandatory=$false)]
  [ValidateRange(1,50)]
  [int]$Iterations = 3,

  [Parameter(Mandatory=$false)]
  [switch]$IncludeLocalDns,

  [Parameter(Mandatory=$false)]
  [switch]$ClearCache,

  [Parameter(Mandatory=$false)]
  [ValidateRange(1,30)]
  [int]$TimeoutSec = 3
)

function Get-LocalDnsServers {
  try {
    Get-DnsClientServerAddress -AddressFamily IPv4 |
      Where-Object { $_.ServerAddresses -and $_.InterfaceAlias -notmatch "Loopback" } |
      ForEach-Object { $_.ServerAddresses } |
      Select-Object -Unique
  } catch {
    @()
  }
}

# Base resolver list (public DNS)
$servers = @(
  # L3 / Level3 / Lumen (commonly used)
  "4.2.2.1","4.2.2.2","4.2.2.3","4.2.2.4","4.2.2.5","4.2.2.6",
  "209.244.0.3","209.244.0.4",

  # Google
  "8.8.8.8","8.8.4.4",

  # Cloudflare
  "1.1.1.1","1.0.0.1",

  # Quad9
  "9.9.9.9","149.112.112.112"
)

if ($IncludeLocalDns) {
  $localDns = Get-LocalDnsServers
  if ($localDns.Count -gt 0) {
    $servers = @($localDns + $servers)
  }
}

# De-duplicate while preserving order
$seen = @{}
$servers = foreach ($s in $servers) {
  if (-not $seen.ContainsKey($s)) { $seen[$s] = $true; $s }
}

if ($ClearCache) {
  try { Clear-DnsClientCache | Out-Null } catch {}
}

# Helper to run a query with a best-effort timeout guard
function Invoke-DnsQueryTimed {
  param(
    [string]$Server,
    [string]$Name,
    [string]$Type,
    [int]$TimeoutSeconds
  )

  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  try {
    # Use a job as a best-effort timeout guard without requiring external modules.
    $job = Start-Job -ScriptBlock {
      param($n,$s,$t)
      Resolve-DnsName $n -Server $s -Type $t -NoHostsFile -ErrorAction Stop | Out-Null
    } -ArgumentList $Name,$Server,$Type

    $completed = Wait-Job -Job $job -Timeout $TimeoutSeconds
    if (-not $completed) {
      Stop-Job $job -Force | Out-Null
      Remove-Job $job -Force | Out-Null
      throw "Timed out after $TimeoutSeconds second(s)"
    }

    Receive-Job $job -ErrorAction Stop | Out-Null
    Remove-Job $job -Force | Out-Null

    $sw.Stop()
    return [pscustomobject]@{ Ok = $true; Ms = [math]::Round($sw.Elapsed.TotalMilliseconds, 1); Error = $null }
  } catch {
    $sw.Stop()
    return [pscustomobject]@{ Ok = $false; Ms = $null; Error = $_.Exception.Message }
  }
}

$results = foreach ($server in $servers) {
  $samples = @()
  $lastError = $null

  for ($i = 1; $i -le $Iterations; $i++) {
    $r = Invoke-DnsQueryTimed -Server $server -Name $Domain -Type $RecordType -TimeoutSeconds $TimeoutSec
    if ($r.Ok) {
      $samples += $r.Ms
    } else {
      $lastError = $r.Error
      break
    }
  }

  if ($samples.Count -eq $Iterations) {
    [pscustomobject]@{
      Server     = $server
      Status     = "OK"
      AvgMs      = [math]::Round(($samples | Measure-Object -Average).Average, 1)
      MinMs      = [math]::Round(($samples | Measure-Object -Minimum).Minimum, 1)
      MaxMs      = [math]::Round(($samples | Measure-Object -Maximum).Maximum, 1)
      Iterations = $Iterations
      Domain     = $Domain
      RecordType = $RecordType
      Error      = $null
    }
  } else {
    [pscustomobject]@{
      Server     = $server
      Status     = "FAIL"
      AvgMs      = $null
      MinMs      = $null
      MaxMs      = $null
      Iterations = $Iterations
      Domain     = $Domain
      RecordType = $RecordType
      Error      = $lastError
    }
  }
}

# Sort: OK first, then lowest AvgMs
$results |
  Sort-Object @{Expression="Status";Descending=$false}, @{Expression="AvgMs";Descending=$false} |
  Format-Table -AutoSize
