<#
.SYNOPSIS
  SQL course lab helper (Windows PowerShell 5.1+ and PowerShell 7).
.EXAMPLE
  .\lab.ps1 up
  .\lab.ps1 check my-answers\week-01.sql
#>
param(
    [Parameter(Position = 0)]
    [ValidateSet('up', 'down', 'open', 'status', 'logs', 'psql', 'session', 'reset', 'wipe', 'bigdata', 'list', 'check', 'selftest', 'test', 'help')]
    [string]$Command = 'help',

    [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
    [string[]]$Rest = @()
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$LabPort = if ($env:LAB_PORT) { $env:LAB_PORT } else { '8080' }
$LabUrl = "http://localhost:$LabPort"
# Probe IPv4 directly: Windows tries ::1 first for "localhost", and the port is published on 127.0.0.1 only.
$HealthUrl = "http://127.0.0.1:$LabPort/api/health"

function Invoke-Compose {
    & docker compose --project-directory $Root -f (Join-Path $Root 'docker-compose.yml') @args
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-LabCli {
    & docker compose --project-directory $Root -f (Join-Path $Root 'docker-compose.yml') exec -T lab node src/cli.js @args
    exit $LASTEXITCODE
}

function ConvertTo-CoursePath([string]$Path) {
    $full = (Resolve-Path -LiteralPath $Path).Path
    if (-not $full.StartsWith($Root, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "The file must be inside this repository ($Root), e.g. my-answers\week-01.sql"
    }
    '/course/' + ($full.Substring($Root.Length).TrimStart('\', '/') -replace '\\', '/')
}

function Wait-Lab {
    Write-Host 'Waiting for the lab to become ready' -NoNewline
    for ($i = 0; $i -lt 60; $i++) {
        try {
            $health = Invoke-RestMethod -Uri $HealthUrl -TimeoutSec 3
            if ($health.database) { Write-Host ''; return $true }
        } catch { }
        Write-Host '.' -NoNewline
        Start-Sleep -Seconds 2
    }
    Write-Host ''
    Write-Warning "The lab did not become ready. Inspect it with: .\lab.ps1 logs"
    return $false
}

switch ($Command) {
    'up' {
        Invoke-Compose up -d --build
        if (Wait-Lab) { Write-Host "SQL Lab is ready: $LabUrl" -ForegroundColor Green }
    }
    'down'     { Invoke-Compose down }
    'open'     { Start-Process $LabUrl }
    'status'   { Invoke-Compose ps }
    'logs'     { Invoke-Compose logs -f --tail 100 lab }
    'psql'     { & docker exec -it sql-practice-db psql -U postgres -d sql_practice; exit $LASTEXITCODE }
    'session'  { & docker exec -it sql-practice-db psql -U learner -d sql_practice; exit $LASTEXITCODE }
    'reset'    { Invoke-LabCli reset }
    'wipe'     { Invoke-Compose down -v; Write-Host 'Data volume removed. Run .\lab.ps1 up to start fresh.' }
    'bigdata' {
        # Runs as the learner role (over the container's local socket) so the learner owns the
        # perf schema, and outside the lab's 10-second statement limit.
        Write-Host 'Building the perf schema (about 3 million rows, usually under a minute)...'
        Get-Content -LiteralPath (Join-Path $Root 'datasets\03-large-dataset.sql') -Raw |
            & docker exec -i sql-practice-db psql -U learner -d sql_practice -v ON_ERROR_STOP=1 -q -P pager=off
        exit $LASTEXITCODE
    }
    'list'     { Invoke-LabCli list @Rest }
    'check' {
        if ($Rest.Count -lt 1) { throw 'Usage: .\lab.ps1 check <answers.sql> [--week NN]' }
        $file = ConvertTo-CoursePath $Rest[0]
        $extra = if ($Rest.Count -gt 1) { $Rest[1..($Rest.Count - 1)] } else { @() }
        Invoke-LabCli check $file @extra
    }
    'selftest' { Invoke-LabCli selftest }
    'test' {
        & docker compose --project-directory $Root -f (Join-Path $Root 'docker-compose.yml') run --rm --no-deps `
            -v "$(Join-Path $Root 'lab\test'):/app/test:ro" lab node --test 'test/*.test.js'
        exit $LASTEXITCODE
    }
    default {
        @'
Usage: .\lab.ps1 <command>

  up                 build and start the database and the lab, then print the URL
  open               open the lab in your browser
  down               stop everything (your data is kept)
  status | logs      container status / follow the lab logs
  psql               open a psql shell on the practice database (as postgres)
  session            open a psql shell as the learner (Week 07 uses two at once)
  reset              restore the original ShopSphere data (fast, keeps containers running)
  wipe               stop and delete the data volume (next "up" reloads from scratch)
  bigdata            build the Week 06 performance dataset (schema perf, ~3 million rows)
  list [week]        list the auto-checked tasks
  check <file>       grade an answers file, e.g. my-answers\week-01.sql
  selftest           verify every reference solution passes its own check
  test               run the lab's unit tests

If scripts are blocked: powershell -ExecutionPolicy Bypass -File .\lab.ps1 up
'@ | Write-Host
    }
}
