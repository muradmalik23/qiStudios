[CmdletBinding()]
param(
    [string]$GodotBin = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Headless Tier-5 Adversarial Suite Runner for Protocol: Boilermaker (M6 Phase 2).
# Pure 7-bit ASCII, Windows PowerShell 5.1 compatible, sandboxed APPDATA temp dir
# cleaned in finally, file-redirected stdout/stderr with 120s timeout kill guard.

$ScriptDir = Split-Path -Parent $PSCommandPath
$TestsDir = Split-Path -Parent $ScriptDir
$ProjectRoot = Split-Path -Parent $TestsDir

function Resolve-GodotConsoleExe {
    param([string]$OverridePath)
    if (-not [string]::IsNullOrWhiteSpace($OverridePath)) {
        if (Test-Path -LiteralPath $OverridePath -PathType Leaf) {
            return (Resolve-Path -LiteralPath $OverridePath).Path
        }
        return $null
    }
    $preferred = Join-Path (Join-Path (Join-Path $ProjectRoot '.tools') 'godot') 'Godot_v4.6.3-stable_win64_console.exe'
    if (Test-Path -LiteralPath $preferred -PathType Leaf) {
        return $preferred
    }
    return $null
}

$GodotExe = Resolve-GodotConsoleExe -OverridePath $GodotBin
if ([string]::IsNullOrWhiteSpace($GodotExe)) {
    Write-Host '[TIER5 ERROR] Godot 4.6.3 console binary not found.'
    exit 2
}

$RunnerScene = Join-Path $ScriptDir 'Tier5Runner.tscn'
if (-not (Test-Path -LiteralPath $RunnerScene -PathType Leaf)) {
    Write-Host "[TIER5 ERROR] Missing Tier5Runner.tscn: $RunnerScene"
    exit 2
}

$RunGuid = [System.Guid]::NewGuid().ToString('N')
$SandboxRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("pb_tier5_" + $RunGuid)
$SandboxAppData = Join-Path $SandboxRoot 'appdata'
$StdOutFile = Join-Path $SandboxRoot 'stdout.log'
$StdErrFile = Join-Path $SandboxRoot 'stderr.log'

$PrevAppData = $env:APPDATA
$ExitCode = 1

try {
    [void](New-Item -ItemType Directory -Path $SandboxAppData -Force)
    $env:APPDATA = $SandboxAppData

    $ArgList = @(
        '--headless',
        '--audio-driver',
        'Dummy',
        '--path',
        ('"' + $ProjectRoot + '"'),
        'res://tests/tier5/Tier5Runner.tscn'
    )

    $proc = Start-Process -FilePath $GodotExe -ArgumentList $ArgList -WorkingDirectory $ProjectRoot -NoNewWindow -PassThru -RedirectStandardOutput $StdOutFile -RedirectStandardError $StdErrFile
    $null = $proc.Handle

    $finished = $proc.WaitForExit(120000)
    $timedOut = $false
    if (-not $finished) {
        $timedOut = $true
        try {
            $proc.Kill()
        } catch {
        }
        [void]$proc.WaitForExit(5000)
    } else {
        $proc.WaitForExit()
    }

    $procCode = if ($timedOut) { -1 } else { [int]$proc.ExitCode }
    $stdOutText = if (Test-Path -LiteralPath $StdOutFile -PathType Leaf) { [System.IO.File]::ReadAllText($StdOutFile) } else { '' }
    $stdErrText = if (Test-Path -LiteralPath $StdErrFile -PathType Leaf) { [System.IO.File]::ReadAllText($StdErrFile) } else { '' }

    if (-not [string]::IsNullOrWhiteSpace($stdOutText)) {
        Write-Host $stdOutText.TrimEnd()
    }
    if (-not [string]::IsNullOrWhiteSpace($stdErrText)) {
        Write-Host '--- STDERR ---'
        Write-Host $stdErrText.TrimEnd()
    }

    $failedChecks = @()
    if ($timedOut) {
        $failedChecks += 'Tier5Runner timed out after 120000 ms'
    }
    if ($procCode -ne 0) {
        $failedChecks += "Godot process exited with code $procCode (expected 0)"
    }
    if ($stdOutText -notmatch 'TIER5_RESULT:\s*PASSED=44/44\s+FAILED=0') {
        $failedChecks += 'Missing expected TIER5_RESULT: PASSED=44/44 FAILED=0 line in stdout'
    }
    if ($stdErrText -match '(?m)(^|\s)(ERROR:|SCRIPT ERROR:|Parse Error|Compile Error|SHADER ERROR|Error calling method|RID allocations|resources still in use|ObjectDB instances leaked)') {
        $failedChecks += 'Fatal error or RID/resource leak detected in stderr'
    }
    if ($stdErrText -notmatch 'WARNING:\s*CampusInfillBuilder:') {
        $failedChecks += 'Missing expected B07 CampusInfillBuilder push_warning() diagnostic in stderr'
    }

    if ($failedChecks.Count -gt 0) {
        foreach ($fc in $failedChecks) {
            Write-Host "[TIER5 FAIL] $fc"
        }
        $ExitCode = 1
    } else {
        Write-Host '[TIER5 GATE] PASS (44/44 tests, EXIT=0, 0 stderr errors/RID leaks, B07 warning verified)'
        $ExitCode = 0
    }
} finally {
    $env:APPDATA = $PrevAppData
    if (Test-Path -LiteralPath $SandboxRoot -PathType Container) {
        try {
            Remove-Item -LiteralPath $SandboxRoot -Recurse -Force -ErrorAction SilentlyContinue
        } catch {
        }
    }
}

exit $ExitCode
