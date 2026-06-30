<#
.SYNOPSIS
    HNAS -> CVO data migration driver. Self-contained, CSV-driven robocopy
    orchestrator with resume-from-failure, PreCopy/Delta runtime modes, and
    management-server memory-based throttling.

.DESCRIPTION
    Reads a CSV of migration jobs (one row per share/path) and copies data from
    a Hitachi NAS (HNAS) source to a Cloud Volumes ONTAP (CVO) destination using
    robocopy with multi-threading (/MT:32).

    Capabilities:
      * Resume from failure   - every job's outcome is checkpointed to a JSON
                                state file. Re-running the script skips jobs that
                                already completed successfully and retries the
                                rest. Robocopy is invoked in restartable mode
                                (/Z) so individual large files resume mid-file.
      * Runtime modes         - PreCopy performs the initial bulk seed (/E),
                                Delta performs incremental sync including
                                deletions (/MIR). Both use /MT:32.
      * Memory throttling      - before each job starts, the free physical memory
                                of that job's management server is sampled via
                                CIM/WMI. If memory utilisation is at or above the
                                threshold the script pauses (throttles) until it
                                drops or the maximum wait elapses.
      * Per-job logging        - robocopy writes one log per job named
                                robo_<gsid>_<runtimemode>_<yyyyMMdd>.log.
      * Rich HTML run log      - a colour-coded, self-contained HTML report
                                (migration_<runtimemode>_<yyyyMMdd>.html) with
                                per-level (INFO/WARN/ERROR/OK/STEP) toggle filters,
                                live text search and entry counts.

    Only rows whose ManagementServer resolves to the host running the script are
    processed; rows for other management servers are skipped. This lets the same
    CSV be deployed to every management server while each one copies only its own
    jobs.

    Input CSV must contain the columns: GSID, Source, Destination, ManagementServer.

.PARAMETER CsvPath
    Path to the input CSV file describing the migration jobs.

.PARAMETER RuntimeMode
    PreCopy (initial bulk seed, /E) or Delta (incremental mirror, /MIR).

.PARAMETER LogDirectory
    Directory for robocopy logs, the master run log and the resume state file.
    Defaults to a "Logs" folder beside this script.

.PARAMETER StateFile
    Path to the JSON checkpoint file used for resume-from-failure. Defaults to a
    per-runtime-mode file inside LogDirectory.

.PARAMETER MemoryThresholdPercent
    Management-server physical-memory utilisation (%) at or above which a job is
    throttled (paused) before it starts. Default 80.

.PARAMETER MemoryCheckIntervalSeconds
    How often (seconds) to re-sample memory while throttled. Default 30.

.PARAMETER MaxThrottleWaitMinutes
    Maximum time (minutes) to wait for memory to fall below the threshold before
    giving up the wait and starting the job anyway. Default 60.

.PARAMETER MultiThreadCount
    Robocopy /MT value. Default 32.

.PARAMETER CopyFlags
    Robocopy /COPY flags. Default DATSOU which is equivalent to /COPYALL (Data,
    Attributes, Timestamps, Security ACLs, Owner, aUditing) and preserves the
    full NTFS security descriptor during the migration. Copying ownership and
    auditing info typically requires running with backup/restore privileges.

.PARAMETER RetryCount
    Robocopy /R retry count on failed copies. Default 2.

.PARAMETER RetryWaitSeconds
    Robocopy /W wait (seconds) between retries. Default 5.

.PARAMETER Fresh
    Ignore any existing state file and run every job from scratch.

.EXAMPLE
    .\Invoke-HNASToCVOMigration.ps1 -CsvPath .\jobs.csv -RuntimeMode PreCopy

.EXAMPLE
    .\Invoke-HNASToCVOMigration.ps1 -CsvPath .\jobs.csv -RuntimeMode Delta -MemoryThresholdPercent 75

.NOTES
    Requires: Windows PowerShell 5.1+ (or PowerShell 7+ on Windows) and robocopy.
    Run with sufficient privileges to read source ACLs and write to the CVO share.
    Author: HNAS->CVO Migration Tool
    Version: 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$CsvPath,

    [Parameter(Mandatory = $true)]
    [ValidateSet("PreCopy", "Delta")]
    [string]$RuntimeMode,

    [Parameter()]
    [string]$LogDirectory,

    [Parameter()]
    [string]$StateFile,

    [Parameter()]
    [ValidateRange(1, 100)]
    [int]$MemoryThresholdPercent = 80,

    [Parameter()]
    [ValidateRange(1, 3600)]
    [int]$MemoryCheckIntervalSeconds = 30,

    [Parameter()]
    [ValidateRange(0, 10080)]
    [int]$MaxThrottleWaitMinutes = 60,

    [Parameter()]
    [ValidateRange(1, 128)]
    [int]$MultiThreadCount = 32,

    [Parameter()]
    [string]$CopyFlags = "DATSOU",

    [Parameter()]
    [ValidateRange(0, 1000000)]
    [int]$RetryCount = 2,

    [Parameter()]
    [ValidateRange(0, 86400)]
    [int]$RetryWaitSeconds = 5,

    [Parameter()]
    [switch]$Fresh
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$scriptRoot = $PSScriptRoot
if (-not $scriptRoot) {
    $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
}

if (-not $LogDirectory) {
    $LogDirectory = Join-Path $scriptRoot "Logs"
}
if (-not (Test-Path -LiteralPath $LogDirectory)) {
    New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null
}

if (-not $StateFile) {
    $StateFile = Join-Path $LogDirectory ("migration-state-{0}.json" -f $RuntimeMode.ToLower())
}

$runDate = Get-Date -Format "yyyyMMdd"
$masterLog = Join-Path $LogDirectory ("migration_{0}_{1}.log" -f $RuntimeMode.ToLower(), $runDate)
$htmlLog = Join-Path $LogDirectory ("migration_{0}_{1}.html" -f $RuntimeMode.ToLower(), $runDate)

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
$script:LogEntries = New-Object System.Collections.Generic.List[object]

function ConvertTo-HtmlText {
    param([string]$Text)
    if ($null -eq $Text) { return "" }
    return $Text.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}

function Write-MigrationLog {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet("INFO", "WARN", "ERROR", "OK", "STEP")][string]$Level = "INFO"
    )
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[{0}] [{1}] {2}" -f $ts, $Level, $Message
    switch ($Level) {
        "ERROR" { Write-Host $line -ForegroundColor Red }
        "WARN"  { Write-Host $line -ForegroundColor Yellow }
        "OK"    { Write-Host $line -ForegroundColor Green }
        "STEP"  { Write-Host $line -ForegroundColor Cyan }
        default { Write-Host $line -ForegroundColor Gray }
    }
    Add-Content -LiteralPath $masterLog -Value $line -Encoding UTF8
    $script:LogEntries.Add([pscustomobject]@{ Time = $ts; Level = $Level; Message = $Message })
}

function Write-HtmlLog {
    param([string]$Path)

    $levels = @("INFO", "WARN", "ERROR", "OK", "STEP")
    $counts = @{}
    foreach ($l in $levels) { $counts[$l] = 0 }

    $rows = New-Object System.Text.StringBuilder
    foreach ($e in $script:LogEntries) {
        if ($counts.ContainsKey($e.Level)) { $counts[$e.Level]++ }
        $msg = ConvertTo-HtmlText $e.Message
        [void]$rows.AppendLine(
            ("      <tr class=`"lvl-{0}`" data-level=`"{0}`"><td class=`"t`">{1}</td><td class=`"l`"><span class=`"badge`">{0}</span></td><td class=`"m`">{2}</td></tr>" -f `
                $e.Level, (ConvertTo-HtmlText $e.Time), $msg))
    }

    $filterButtons = New-Object System.Text.StringBuilder
    foreach ($l in $levels) {
        [void]$filterButtons.AppendLine(
            ("    <button class=`"flt active`" data-level=`"{0}`" onclick=`"toggleLevel(this)`">{0} <span class=`"cnt`">{1}</span></button>" -f $l, $counts[$l]))
    }

    $generated = ConvertTo-HtmlText (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    $modeText = ConvertTo-HtmlText $RuntimeMode
    $hostText = ConvertTo-HtmlText $env:COMPUTERNAME

    $html = @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>HNAS -&gt; CVO Migration Log ($modeText $runDate)</title>
<style>
  :root {
    --bg:#0f1419; --panel:#1a2029; --border:#2b3440; --text:#d6dde6; --muted:#8b97a5;
    --info:#5aa9e6; --warn:#f0b429; --error:#f0506e; --ok:#36c275; --step:#22d3ee;
  }
  * { box-sizing:border-box; }
  body { margin:0; background:var(--bg); color:var(--text);
         font-family:"Segoe UI",Roboto,Helvetica,Arial,sans-serif; font-size:14px; }
  header { padding:18px 24px; border-bottom:1px solid var(--border); background:var(--panel); }
  header h1 { margin:0 0 4px; font-size:18px; }
  header .meta { color:var(--muted); font-size:13px; }
  .toolbar { display:flex; flex-wrap:wrap; gap:8px; align-items:center;
             padding:14px 24px; border-bottom:1px solid var(--border);
             position:sticky; top:0; background:var(--bg); z-index:5; }
  .flt { cursor:pointer; border:1px solid var(--border); background:var(--panel);
         color:var(--muted); padding:6px 12px; border-radius:6px; font-size:13px; font-weight:600; }
  .flt.active { color:var(--text); }
  .flt[data-level=INFO].active  { border-color:var(--info);  box-shadow:inset 0 -2px 0 var(--info); }
  .flt[data-level=WARN].active  { border-color:var(--warn);  box-shadow:inset 0 -2px 0 var(--warn); }
  .flt[data-level=ERROR].active { border-color:var(--error); box-shadow:inset 0 -2px 0 var(--error); }
  .flt[data-level=OK].active    { border-color:var(--ok);    box-shadow:inset 0 -2px 0 var(--ok); }
  .flt[data-level=STEP].active  { border-color:var(--step);  box-shadow:inset 0 -2px 0 var(--step); }
  .cnt { display:inline-block; min-width:18px; padding:0 5px; margin-left:4px;
         border-radius:9px; background:var(--bg); color:var(--muted); font-size:11px; }
  #search { flex:1; min-width:180px; padding:7px 10px; border-radius:6px;
            border:1px solid var(--border); background:var(--panel); color:var(--text); }
  .spacer { flex:1; }
  table { width:100%; border-collapse:collapse; }
  td { padding:5px 10px; border-bottom:1px solid var(--border); vertical-align:top; }
  td.t { color:var(--muted); white-space:nowrap; font-variant-numeric:tabular-nums; width:160px; }
  td.l { width:70px; }
  td.m { white-space:pre-wrap; font-family:Consolas,"Courier New",monospace; }
  .badge { display:inline-block; padding:1px 7px; border-radius:4px; font-size:11px; font-weight:700; }
  tr.lvl-INFO  .badge { background:rgba(90,169,230,.15);  color:var(--info); }
  tr.lvl-WARN  .badge { background:rgba(240,180,41,.15);  color:var(--warn); }
  tr.lvl-ERROR .badge { background:rgba(240,80,110,.18);  color:var(--error); }
  tr.lvl-OK    .badge { background:rgba(54,194,117,.15);  color:var(--ok); }
  tr.lvl-STEP  .badge { background:rgba(34,211,238,.15);  color:var(--step); }
  tr.lvl-ERROR td.m { color:var(--error); }
  tr.lvl-WARN  td.m { color:var(--warn); }
  tr.lvl-OK    td.m { color:var(--ok); }
  tr.lvl-STEP  td.m { color:var(--step); font-weight:600; }
  tr.hidden { display:none; }
  #empty { padding:24px; color:var(--muted); display:none; }
</style>
</head>
<body>
<header>
  <h1>HNAS &rarr; CVO Migration Log</h1>
  <div class="meta">Runtime mode: <b>$modeText</b> &nbsp;|&nbsp; Host: <b>$hostText</b> &nbsp;|&nbsp; Generated: $generated &nbsp;|&nbsp; $($script:LogEntries.Count) entries</div>
</header>
<div class="toolbar">
$($filterButtons.ToString())
  <input id="search" type="text" placeholder="Filter text..." oninput="applyFilter()">
</div>
<table>
  <tbody id="log">
$($rows.ToString())  </tbody>
</table>
<div id="empty">No log entries match the current filter.</div>
<script>
  var active = { INFO:true, WARN:true, ERROR:true, OK:true, STEP:true };
  function toggleLevel(btn) {
    var lvl = btn.getAttribute('data-level');
    active[lvl] = !active[lvl];
    btn.classList.toggle('active', active[lvl]);
    applyFilter();
  }
  function applyFilter() {
    var q = document.getElementById('search').value.toLowerCase();
    var rows = document.querySelectorAll('#log tr');
    var shown = 0;
    rows.forEach(function (r) {
      var lvl = r.getAttribute('data-level');
      var text = r.querySelector('td.m').textContent.toLowerCase();
      var ok = active[lvl] && (q === '' || text.indexOf(q) !== -1);
      r.classList.toggle('hidden', !ok);
      if (ok) shown++;
    });
    document.getElementById('empty').style.display = shown ? 'none' : 'block';
  }
</script>
</body>
</html>
"@

    Set-Content -LiteralPath $Path -Value $html -Encoding UTF8
}

function Exit-Migration {
    param([int]$Code)
    try { Write-HtmlLog -Path $htmlLog } catch { Write-Host "Failed to write HTML log: $($_.Exception.Message)" -ForegroundColor Red }
    exit $Code
}

# ---------------------------------------------------------------------------
# Resume state (checkpointing)
# ---------------------------------------------------------------------------
function Read-State {
    param([string]$Path)
    $state = @{}
    if ((Test-Path -LiteralPath $Path) -and -not $Fresh) {
        try {
            $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
            if ($raw.Trim()) {
                $obj = $raw | ConvertFrom-Json
                foreach ($prop in $obj.PSObject.Properties) {
                    $state[$prop.Name] = $prop.Value
                }
            }
        }
        catch {
            Write-MigrationLog "Could not parse existing state file '$Path' ($($_.Exception.Message)); starting fresh." "WARN"
        }
    }
    return $state
}

function Save-State {
    param([hashtable]$State, [string]$Path)
    # Atomic write: serialize to a temp file then move into place.
    $tmp = "$Path.tmp"
    ($State | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# ---------------------------------------------------------------------------
# Management-server memory sampling + throttling
# ---------------------------------------------------------------------------
function Get-LocalHostName {
    # All names by which this host may be referenced in the CSV.
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($n in @(".", "localhost", "127.0.0.1", "::1", $env:COMPUTERNAME)) {
        if ($n) { [void]$names.Add($n) }
    }
    try {
        $hostName = [System.Net.Dns]::GetHostName()
        if ($hostName) { [void]$names.Add($hostName) }
        $entry = [System.Net.Dns]::GetHostEntry($hostName)
        if ($entry.HostName) { [void]$names.Add($entry.HostName) }
        foreach ($alias in $entry.Aliases) { if ($alias) { [void]$names.Add($alias) } }
    }
    catch { }
    return ($names | Sort-Object -Unique)
}

$script:LocalHostNames = Get-LocalHostName

function Test-IsLocalServer {
    param([string]$Server)
    if ([string]::IsNullOrWhiteSpace($Server)) { return $true }
    $s = $Server.Trim()
    # Strip a leading "\\" (UNC-style) and anything after the first dot so that
    # both short and fully-qualified names compare equal.
    $s = $s.TrimStart('\')
    $short = $s.Split('.')[0]
    foreach ($name in $script:LocalHostNames) {
        if ($name -ieq $s -or $name.Split('.')[0] -ieq $short) { return $true }
    }
    return $false
}

function Get-MemoryUsagePercent {
    param([string]$Server)
    # Returns used physical memory as a percentage (0-100), or $null if it
    # cannot be determined for the given management server.
    $isLocal = Test-IsLocalServer -Server $Server
    try {
        if ($isLocal) {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        }
        else {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $Server -ErrorAction Stop
        }
        $total = [double]$os.TotalVisibleMemorySize
        $free = [double]$os.FreePhysicalMemory
        if ($total -le 0) { return $null }
        return [math]::Round((($total - $free) / $total) * 100, 1)
    }
    catch {
        Write-MigrationLog "Unable to read memory from management server '$Server': $($_.Exception.Message)" "WARN"
        return $null
    }
}

function Wait-ForMemoryHeadroom {
    param([string]$Server, [string]$Gsid)
    $deadline = (Get-Date).AddMinutes($MaxThrottleWaitMinutes)
    $used = Get-MemoryUsagePercent -Server $Server
    if ($null -eq $used) {
        Write-MigrationLog "[$Gsid] Memory unreadable on '$Server'; skipping throttle check." "WARN"
        return
    }
    if ($used -lt $MemoryThresholdPercent) {
        Write-MigrationLog "[$Gsid] Mgmt server '$Server' memory at ${used}% (< ${MemoryThresholdPercent}%); proceeding." "INFO"
        return
    }
    Write-MigrationLog "[$Gsid] Mgmt server '$Server' memory at ${used}% (>= ${MemoryThresholdPercent}%); throttling." "WARN"
    while ($used -ge $MemoryThresholdPercent) {
        if ((Get-Date) -ge $deadline) {
            Write-MigrationLog "[$Gsid] Throttle wait exceeded ${MaxThrottleWaitMinutes} min (memory still ${used}%); proceeding anyway." "WARN"
            return
        }
        Start-Sleep -Seconds $MemoryCheckIntervalSeconds
        $used = Get-MemoryUsagePercent -Server $Server
        if ($null -eq $used) {
            Write-MigrationLog "[$Gsid] Memory became unreadable on '$Server'; ending throttle wait." "WARN"
            return
        }
        Write-MigrationLog "[$Gsid] Throttling... mgmt server '$Server' memory at ${used}%." "INFO"
    }
    Write-MigrationLog "[$Gsid] Memory recovered to ${used}% (< ${MemoryThresholdPercent}%); proceeding." "OK"
}

# ---------------------------------------------------------------------------
# Robocopy invocation
# ---------------------------------------------------------------------------
function Invoke-RobocopyJob {
    param(
        [string]$Gsid,
        [string]$Source,
        [string]$Destination,
        [string]$LogFile
    )

    # Mode-specific behaviour:
    #   PreCopy -> /E    (copy all subdirs incl. empty; initial seed)
    #   Delta   -> /MIR  (mirror: propagate changes AND deletions)
    $modeFlag = if ($RuntimeMode -eq "Delta") { "/MIR" } else { "/E" }

    $roboArgs = @(
        $Source,
        $Destination,
        $modeFlag,
        "/COPY:$CopyFlags",
        "/DCOPY:DAT",
        "/MT:$MultiThreadCount",
        "/R:$RetryCount",
        "/W:$RetryWaitSeconds",
        "/Z",                 # restartable mode -> resumes interrupted files
        "/NP",                # no per-file percentage (keeps log readable)
        "/TEE",               # echo to console as well as the log
        "/UNILOG+:$LogFile"   # unicode log, append (preserves resume history)
    )

    Write-MigrationLog "[$Gsid] robocopy `"$Source`" `"$Destination`" $modeFlag /MT:$MultiThreadCount /COPY:$CopyFlags" "STEP"
    Write-MigrationLog "[$Gsid] Log: $LogFile" "INFO"

    & robocopy @roboArgs | Out-Null
    return $LASTEXITCODE
}

function Format-RobocopyExit {
    param([int]$Code)
    # Robocopy: 0-7 = success (bit flags), >=8 = at least one failure.
    $parts = @()
    if ($Code -band 1)  { $parts += "files copied" }
    if ($Code -band 2)  { $parts += "extra files/dirs" }
    if ($Code -band 4)  { $parts += "mismatched files/dirs" }
    if ($Code -band 8)  { $parts += "copy failures" }
    if ($Code -band 16) { $parts += "fatal error" }
    if ($parts.Count -eq 0) { $parts += "no change (already in sync)" }
    return ($parts -join ", ")
}

# ===========================================================================
# Main
# ===========================================================================
Write-Host ""
Write-Host "  HNAS -> CVO Migration Tool v1.0.0" -ForegroundColor Cyan
Write-Host "  Runtime mode : $RuntimeMode" -ForegroundColor Gray
Write-Host "  Date         : $runDate" -ForegroundColor Gray
Write-Host ""

if (-not (Get-Command robocopy -ErrorAction SilentlyContinue)) {
    Write-MigrationLog "robocopy was not found on this system. This tool must run on Windows." "ERROR"
    Exit-Migration 1
}

if (-not (Test-Path -LiteralPath $CsvPath)) {
    Write-MigrationLog "CSV file not found: $CsvPath" "ERROR"
    Exit-Migration 1
}

Write-MigrationLog "Master log  : $masterLog" "INFO"
Write-MigrationLog "State file  : $StateFile" "INFO"
if ($Fresh) { Write-MigrationLog "-Fresh specified: ignoring any existing state." "WARN" }

# --- Load and validate CSV -------------------------------------------------
$jobs = Import-Csv -LiteralPath $CsvPath
if (-not $jobs -or $jobs.Count -eq 0) {
    Write-MigrationLog "CSV contains no rows: $CsvPath" "ERROR"
    Exit-Migration 1
}

$requiredColumns = @("GSID", "Source", "Destination", "ManagementServer")
$actualColumns = $jobs[0].PSObject.Properties.Name
$missing = $requiredColumns | Where-Object { $_ -notin $actualColumns }
if ($missing) {
    Write-MigrationLog "CSV is missing required column(s): $($missing -join ', '). Required: $($requiredColumns -join ', ')." "ERROR"
    Exit-Migration 1
}

Write-MigrationLog "Loaded $($jobs.Count) job(s) from $CsvPath" "OK"

# --- Resume state ----------------------------------------------------------
$state = Read-State -Path $StateFile

$summary = [ordered]@{ Total = $jobs.Count; Completed = 0; Failed = 0; Skipped = 0; NotLocal = 0 }

Write-MigrationLog "Processing only jobs whose ManagementServer is this host ($($env:COMPUTERNAME))." "INFO"

# --- Process each job ------------------------------------------------------
$index = 0
foreach ($job in $jobs) {
    $index++
    $gsid = "$($job.GSID)".Trim()
    $source = "$($job.Source)".Trim()
    $destination = "$($job.Destination)".Trim()
    $mgmtServer = "$($job.ManagementServer)".Trim()

    Write-Host ""
    Write-MigrationLog "=== Job $index/$($jobs.Count) | GSID=$gsid ===" "STEP"

    if ([string]::IsNullOrWhiteSpace($gsid) -or
        [string]::IsNullOrWhiteSpace($source) -or
        [string]::IsNullOrWhiteSpace($destination)) {
        Write-MigrationLog "Row $index has a blank GSID/Source/Destination; skipping." "ERROR"
        $summary.Failed++
        continue
    }

    # Only process jobs whose management server is the local host.
    if (-not (Test-IsLocalServer -Server $mgmtServer)) {
        Write-MigrationLog "[$gsid] ManagementServer '$mgmtServer' is not this host; skipping." "INFO"
        $summary.NotLocal++
        continue
    }

    # Resume: skip jobs already completed in this runtime mode.
    $prior = $state[$gsid]
    if ($prior -and $prior.Status -eq "Completed" -and $prior.RuntimeMode -eq $RuntimeMode -and -not $Fresh) {
        Write-MigrationLog "[$gsid] Already completed ($RuntimeMode) at $($prior.CompletedAt); skipping." "OK"
        $summary.Skipped++
        continue
    }

    # Throttle on management-server memory before starting.
    Wait-ForMemoryHeadroom -Server $mgmtServer -Gsid $gsid

    $logFile = Join-Path $LogDirectory ("robo_{0}_{1}_{2}.log" -f $gsid, $RuntimeMode.ToLower(), $runDate)

    # Mark running and checkpoint immediately so a crash leaves a breadcrumb.
    $state[$gsid] = [ordered]@{
        Status          = "Running"
        RuntimeMode     = $RuntimeMode
        Source          = $source
        Destination     = $destination
        ManagementServer = $mgmtServer
        LogFile         = $logFile
        StartedAt       = (Get-Date -Format "o")
    }
    Save-State -State $state -Path $StateFile

    $exitCode = -1
    try {
        $exitCode = Invoke-RobocopyJob -Gsid $gsid -Source $source -Destination $destination -LogFile $logFile
    }
    catch {
        Write-MigrationLog "[$gsid] Robocopy invocation error: $($_.Exception.Message)" "ERROR"
    }

    $detail = Format-RobocopyExit -Code $exitCode
    $succeeded = ($exitCode -ge 0 -and $exitCode -lt 8)

    $entry = [ordered]@{
        Status          = if ($succeeded) { "Completed" } else { "Failed" }
        RuntimeMode     = $RuntimeMode
        Source          = $source
        Destination     = $destination
        ManagementServer = $mgmtServer
        LogFile         = $logFile
        StartedAt       = $state[$gsid].StartedAt
        CompletedAt     = (Get-Date -Format "o")
        ExitCode        = $exitCode
        ExitDetail      = $detail
    }
    $state[$gsid] = $entry
    Save-State -State $state -Path $StateFile

    if ($succeeded) {
        Write-MigrationLog "[$gsid] Completed (exit ${exitCode}: $detail)." "OK"
        $summary.Completed++
    }
    else {
        Write-MigrationLog "[$gsid] FAILED (exit ${exitCode}: $detail). Re-run the script to retry; completed jobs are skipped." "ERROR"
        $summary.Failed++
    }
}

# --- Summary ---------------------------------------------------------------
Write-Host ""
Write-MigrationLog "================ Summary ================" "STEP"
Write-MigrationLog "Total      : $($summary.Total)" "INFO"
Write-MigrationLog "Completed  : $($summary.Completed)" "OK"
Write-MigrationLog "Skipped    : $($summary.Skipped)" "INFO"
Write-MigrationLog "Not local  : $($summary.NotLocal)" "INFO"
Write-MigrationLog "Failed     : $($summary.Failed)" $(if ($summary.Failed -gt 0) { "ERROR" } else { "INFO" })
Write-MigrationLog "State file : $StateFile" "INFO"
Write-MigrationLog "========================================" "STEP"

if ($summary.Failed -gt 0) { Exit-Migration 2 } else { Exit-Migration 0 }
