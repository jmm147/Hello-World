# HNAS → CVO Migration Tool

A single, self-contained PowerShell script (`Invoke-HNASToCVOMigration.ps1`) that
drives data migration from Hitachi NAS (HNAS) sources to Cloud Volumes ONTAP (CVO)
destinations using `robocopy`.

## Features

- **CSV-driven** – one row per migration job with columns `GSID`, `Source`,
  `Destination`, `ManagementServer`. Only rows whose `ManagementServer` resolves
  to the host running the script are processed (others are skipped), so the same
  CSV can be deployed to every management server and each runs only its own jobs.
- **Runtime modes**
  - `PreCopy` – initial bulk seed (`robocopy /E`).
  - `Delta` – incremental mirror including deletions (`robocopy /MIR`).
  - Both run with `/MT:32` multi-threading.
- **Resume from failure** – every job outcome is checkpointed to a JSON state
  file. Re-running the script skips jobs that already completed for that runtime
  mode and retries the rest. Robocopy runs in restartable mode (`/Z`) so large
  files resume mid-transfer.
- **Memory-based throttling** – before each job, the free physical memory of that
  job's management server is sampled (CIM/WMI). If utilisation is at/above the
  threshold the job is paused until memory recovers or the max wait elapses.
- **Per-job logging** – one robocopy log per job named
  `robo_<gsid>_<runtimemode>_<yyyyMMdd>.log`.
- **Rich HTML run log** – a colour-coded, self-contained HTML report
  (`migration_<runtimemode>_<yyyyMMdd>.html`) with per-level (`INFO/WARN/ERROR/OK/STEP`)
  toggle filters, live text search and entry counts. No external dependencies.

## Requirements

- Windows PowerShell 5.1+ or PowerShell 7+ on Windows.
- `robocopy` (ships with Windows).
- Permissions to read the full source security descriptor — the default
  `/COPY:DATSOU` (equivalent to `/COPYALL`) copies ownership and auditing info,
  which typically requires backup/restore privileges — and write to the CVO
  destination. For remote memory sampling, WinRM/CIM access to each management
  server.

## Input CSV

```csv
GSID,Source,Destination,ManagementServer
G0001,\\hnas01\finance\share01,\\cvo01\finance\share01,mgmt01.corp.local
G0002,\\hnas01\hr\share02,\\cvo01\hr\share02,mgmt01.corp.local
```

See `SampleJobs.csv`.

## Usage

```powershell
# Initial bulk copy
.\Invoke-HNASToCVOMigration.ps1 -CsvPath .\jobs.csv -RuntimeMode PreCopy

# Incremental delta sync (mirror)
.\Invoke-HNASToCVOMigration.ps1 -CsvPath .\jobs.csv -RuntimeMode Delta

# Re-run after an interruption – completed jobs are skipped automatically
.\Invoke-HNASToCVOMigration.ps1 -CsvPath .\jobs.csv -RuntimeMode PreCopy

# Force a full re-run, ignoring saved state
.\Invoke-HNASToCVOMigration.ps1 -CsvPath .\jobs.csv -RuntimeMode PreCopy -Fresh
```

### Key parameters

| Parameter | Default | Description |
|---|---|---|
| `-CsvPath` | _(required)_ | Input CSV of jobs. |
| `-RuntimeMode` | _(required)_ | `PreCopy` or `Delta`. |
| `-LogDirectory` | `.\Logs` | Logs + state file location. |
| `-MemoryThresholdPercent` | `80` | Throttle when mgmt-server memory ≥ this %. |
| `-MemoryCheckIntervalSeconds` | `30` | Re-sample interval while throttled. |
| `-MaxThrottleWaitMinutes` | `60` | Max wait before proceeding anyway. |
| `-MultiThreadCount` | `32` | Robocopy `/MT` value. |
| `-CopyFlags` | `DATSOU` | Robocopy `/COPY` flags; `DATSOU` == `/COPYALL`. |
| `-RetryCount` / `-RetryWaitSeconds` | `2` / `5` | Robocopy `/R` and `/W`. |
| `-Fresh` | _(off)_ | Ignore saved state and run everything. |

## Exit codes

- `0` – all jobs completed (or were skipped).
- `2` – one or more jobs failed (re-run to retry).
- `1` – startup error (missing robocopy/CSV/columns).

## Outputs (in `LogDirectory`)

- `robo_<gsid>_<runtimemode>_<yyyyMMdd>.log` – per-job robocopy log.
- `migration_<runtimemode>_<yyyyMMdd>.log` – master run log (plain text).
- `migration_<runtimemode>_<yyyyMMdd>.html` – colour-coded HTML run log with
  level filters and text search; open it in any browser.
- `migration-state-<runtimemode>.json` – resume checkpoint.
