[CmdletBinding()]
param(
    [ValidateSet('', '1', '2', '3', '4', 'all')]
    [string]$Tier = '',
    [switch]$StaticOnly,
    [switch]$TestsOnly,
    [switch]$SmokeOnly,
    [switch]$VisualOnly,
    [switch]$PocMode,
    [switch]$ExportCheck,
    [string]$Filter = '',
    [string]$JsonOut = '',
    [string]$OutputDir = 'qa_captures',
    [string]$GodotBin = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Unified Windows PowerShell 5.1+ E2E Runner for Protocol: Boilermaker.
# Strict pure 7-bit ASCII source; zero PS 7+ syntax.
# Exit codes: 0 = PASS, 1 = Test/Check/Export FAILURE, 2 = Missing Godot / Config ERROR.

$ScriptDir = Split-Path -Parent $PSCommandPath
$ProjectRoot = Split-Path -Parent $ScriptDir

$ShowcasePngs = @(
    '01_bell_tower_panopticon_rain.png',
    '02_state_street_wet_asphalt_ssr.png',
    '03_landmarks_brick_limestone_cryo_fog.png',
    '04_fp_weapon_hud_professor_witt.png',
    '05_boilermaker_special_cockpit.png',
    '06_cyber_corruption_visor_emp.png',
    '07_pete_omega_boss_arena.png'
)

$PocPngs = @(
    'poc_01_campus_bell_tower.png',
    'poc_02_fp_hud_witt.png',
    'poc_03_vehicle_or_street.png'
)

function Format-WinArg {
    param([string]$Arg)
    if ($null -eq $Arg) {
        return '""'
    }
    if ($Arg.Length -eq 0) {
        return '""'
    }
    if ($Arg -notmatch '[\s"]') {
        return $Arg
    }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $bsCount = 0
    for ($i = 0; $i -lt $Arg.Length; $i++) {
        $c = $Arg[$i]
        if ($c -eq '\') {
            $bsCount++
        } elseif ($c -eq '"') {
            if ($bsCount -gt 0) {
                [void]$sb.Append(('\' * ($bsCount * 2)))
                $bsCount = 0
            }
            [void]$sb.Append('\"')
        } else {
            if ($bsCount -gt 0) {
                [void]$sb.Append(('\' * $bsCount))
                $bsCount = 0
            }
            [void]$sb.Append($c)
        }
    }
    if ($bsCount -gt 0) {
        [void]$sb.Append(('\' * ($bsCount * 2)))
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Invoke-ExternalProcess {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$Arguments = @(),
        [string]$WorkingDirectory = $ProjectRoot,
        [int]$TimeoutMs = 180000,
        [switch]$ApplyVulkanEnvMitigation
    )

    $argParts = @()
    foreach ($a in $Arguments) {
        $argParts += (Format-WinArg -Arg $a)
    }
    $argLine = ($argParts -join ' ')

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = $argLine
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true

    if ($ApplyVulkanEnvMitigation) {
        $psi.EnvironmentVariables['DISABLE_VK_LAYER_VALVE_STEAM_OVERLAY_1'] = '1'
        $psi.EnvironmentVariables['OBS_VKCAPTURE'] = '0'
        $psi.EnvironmentVariables['DISABLE_VK_LAYER_EOS_OVERLAY_1'] = '1'
        $psi.EnvironmentVariables['DISABLE_VK_LAYER_OW_OVERLAY_1'] = '1'
        $psi.EnvironmentVariables['DISABLE_VK_LAYER_OW_OBS_HOOK_1'] = '1'
    }

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi

    $started = $proc.Start()
    if (-not $started) {
        return [PSCustomObject]@{
            ExitCode = -1
            StdOut = ''
            StdErr = "Failed to start process: $FilePath"
            TimedOut = $false
        }
    }

    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()

    $exited = $proc.WaitForExit($TimeoutMs)
    $timedOut = $false
    if (-not $exited) {
        $timedOut = $true
        try {
            $proc.Kill()
        } catch {
            # Ignore if process exited concurrently
        }
        [void]$proc.WaitForExit(5000)
    }

    $stdOut = ''
    $stdErr = ''
    try {
        if ($outTask.Wait(5000)) { $stdOut = $outTask.Result }
    } catch { }
    try {
        if ($errTask.Wait(5000)) { $stdErr = $errTask.Result }
    } catch { }

    $code = -1
    if (-not $timedOut) {
        $code = $proc.ExitCode
    }
    $proc.Dispose()

    return [PSCustomObject]@{
        ExitCode = $code
        StdOut = $stdOut
        StdErr = $stdErr
        TimedOut = $timedOut
    }
}

function Resolve-WorkspacePath {
    param([string]$InputPath)
    if ([string]::IsNullOrWhiteSpace($InputPath)) {
        return ''
    }
    if ([System.IO.Path]::IsPathRooted($InputPath)) {
        return [System.IO.Path]::GetFullPath($InputPath)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $ProjectRoot $InputPath))
}

function Test-IsGuiGodotBinary {
    param([string]$PathStr)
    $name = [System.IO.Path]::GetFileName($PathStr)
    if ($name -match '(?i)godot.*win64\.exe$' -and $name -notmatch '(?i)_console\.exe$') {
        return $true
    }
    return $false
}

function Resolve-GodotConsoleBinary {
    param([string]$OverridePath)

    if (-not [string]::IsNullOrWhiteSpace($OverridePath)) {
        $resolved = Resolve-WorkspacePath -InputPath $OverridePath
        if (Test-IsGuiGodotBinary -PathStr $resolved) {
            Write-Host "[ERROR] GUI Godot binary rejected: $resolved"
            Write-Host "        Windows GUI Godot (_win64.exe) detaches stdout/stderr."
            Write-Host "        Use the console binary instead: .tools\godot\Godot_v4.6.3-stable_win64_console.exe"
            return $null
        }
        if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
            Write-Host "[ERROR] Specified -GodotBin does not exist: $resolved"
            return $null
        }
        return $resolved
    }

    $toolsDir = Join-Path (Join-Path $ProjectRoot '.tools') 'godot'
    $preferred = Join-Path $toolsDir 'Godot_v4.6.3-stable_win64_console.exe'
    if (Test-Path -LiteralPath $preferred -PathType Leaf) {
        return $preferred
    }

    if (Test-Path -LiteralPath $toolsDir -PathType Container) {
        $consoleMatches = @(Get-ChildItem -LiteralPath $toolsDir -Filter 'Godot_v4.6*-stable_win64_console.exe' -File -ErrorAction SilentlyContinue | Sort-Object -Property Name -Descending)
        if ($consoleMatches.Count -gt 0) {
            return $consoleMatches[0].FullName
        }
        $guiMatches = @(Get-ChildItem -LiteralPath $toolsDir -Filter 'Godot_v4.6*-stable_win64.exe' -File -ErrorAction SilentlyContinue)
        if ($guiMatches.Count -gt 0) {
            Write-Host "[ERROR] Found GUI Godot binary '$($guiMatches[0].FullName)' but console binary is missing."
            Write-Host "        Windows GUI Godot (_win64.exe) detaches stdout/stderr."
            Write-Host "        Place Godot_v4.6.3-stable_win64_console.exe in .tools\godot\ or pass -GodotBin."
            return $null
        }
    }

    $pathCmds = @(Get-Command -Name 'Godot_v4.6*-stable_win64_console.exe' -ErrorAction SilentlyContinue | Sort-Object -Property Name -Descending)
    if ($pathCmds.Count -gt 0) {
        return $pathCmds[0].Source
    }

    Write-Host "[ERROR] Godot 4.6 console binary not found."
    Write-Host "        Expected .tools\godot\Godot_v4.6.3-stable_win64_console.exe (or pass -GodotBin <path>)."
    return $null
}

function Test-PngHeader2560x1440 {
    param([string]$PngPath)

    if (-not (Test-Path -LiteralPath $PngPath -PathType Leaf)) {
        return [PSCustomObject]@{ Valid = $false; Width = 0; Height = 0; Size = 0; Error = 'File missing' }
    }
    $fi = Get-Item -LiteralPath $PngPath
    if ($fi.Length -lt 16384) {
        return [PSCustomObject]@{ Valid = $false; Width = 0; Height = 0; Size = $fi.Length; Error = "File too small ($($fi.Length) bytes < 16384)" }
    }

    $buf = New-Object byte[] 24
    $fs = [System.IO.File]::OpenRead($PngPath)
    try {
        $read = $fs.Read($buf, 0, 24)
    } finally {
        $fs.Dispose()
    }

    if ($read -lt 24) {
        return [PSCustomObject]@{ Valid = $false; Width = 0; Height = 0; Size = $fi.Length; Error = 'Truncated PNG header (< 24 bytes)' }
    }

    $sigOk = (
        $buf[0] -eq 137 -and $buf[1] -eq 80 -and $buf[2] -eq 78 -and $buf[3] -eq 71 -and
        $buf[4] -eq 13  -and $buf[5] -eq 10 -and $buf[6] -eq 26 -and $buf[7] -eq 10
    )
    if (-not $sigOk) {
        return [PSCustomObject]@{ Valid = $false; Width = 0; Height = 0; Size = $fi.Length; Error = 'Invalid PNG magic signature' }
    }

    $ihdrOk = ($buf[12] -eq 73 -and $buf[13] -eq 72 -and $buf[14] -eq 68 -and $buf[15] -eq 82)
    if (-not $ihdrOk) {
        return [PSCustomObject]@{ Valid = $false; Width = 0; Height = 0; Size = $fi.Length; Error = 'Missing IHDR chunk header' }
    }

    $w = ([uint32]$buf[16] -shl 24) -bor ([uint32]$buf[17] -shl 16) -bor ([uint32]$buf[18] -shl 8) -bor [uint32]$buf[19]
    $h = ([uint32]$buf[20] -shl 24) -bor ([uint32]$buf[21] -shl 16) -bor ([uint32]$buf[22] -shl 8) -bor [uint32]$buf[23]

    if ($w -ne 2560 -or $h -ne 1440) {
        return [PSCustomObject]@{ Valid = $false; Width = $w; Height = $h; Size = $fi.Length; Error = "Dimensions ${w}x${h} != 2560x1440" }
    }

    return [PSCustomObject]@{ Valid = $true; Width = $w; Height = $h; Size = $fi.Length; Error = '' }
}

function Test-EmbeddedPckMagic {
    param([string]$ExePath)

    $fs = [System.IO.File]::OpenRead($ExePath)
    try {
        if ($fs.Length -lt 512) { return $false }
        $hdr = New-Object byte[] 4096
        $n = $fs.Read($hdr, 0, $hdr.Length)
        if ($n -lt 256) { return $false }
        # Check DOS MZ header
        if ($hdr[0] -ne 77 -or $hdr[1] -ne 90) { return $false }
        $peOff = [System.BitConverter]::ToInt32($hdr, 60)
        if ($peOff -lt 0 -or ($peOff + 24) -ge $n) { return $false }
        # Check PE\0\0
        if ($hdr[$peOff] -ne 80 -or $hdr[$peOff + 1] -ne 69 -or $hdr[$peOff + 2] -ne 0 -or $hdr[$peOff + 3] -ne 0) {
            return $false
        }
        $numSections = [System.BitConverter]::ToUInt16($hdr, $peOff + 6)
        $optHdrSize = [System.BitConverter]::ToUInt16($hdr, $peOff + 20)
        $secTableOff = $peOff + 24 + $optHdrSize

        for ($s = 0; $s -lt $numSections; $s++) {
            $off = $secTableOff + ($s * 40)
            if (($off + 40) -gt $n) { break }
            $secNameBytes = New-Object byte[] 8
            [Array]::Copy($hdr, $off, $secNameBytes, 0, 8)
            $secName = ([System.Text.Encoding]::ASCII.GetString($secNameBytes)).Trim([char]0).ToLower()
            if ($secName -eq 'pck' -or $secName -eq '.pck') {
                $rawPtr = [System.BitConverter]::ToUInt32($hdr, $off + 20)
                if ($rawPtr -gt 0 -and ($rawPtr + 4) -le $fs.Length) {
                    [void]$fs.Seek([int64]$rawPtr, [System.IO.SeekOrigin]::Begin)
                    $magic = New-Object byte[] 4
                    [void]$fs.Read($magic, 0, 4)
                    if ($magic[0] -eq 71 -and $magic[1] -eq 68 -and $magic[2] -eq 80 -and $magic[3] -eq 67) {
                        return $true
                    }
                }
            }
        }

        # Fallback check for Godot trailing EOF "GDPC" marker (last 4 bytes)
        if ($fs.Length -ge 16) {
            [void]$fs.Seek($fs.Length - 4, [System.IO.SeekOrigin]::Begin)
            $tail = New-Object byte[] 4
            [void]$fs.Read($tail, 0, 4)
            if ($tail[0] -eq 71 -and $tail[1] -eq 68 -and $tail[2] -eq 80 -and $tail[3] -eq 67) {
                return $true
            }
        }
        return $false
    } finally {
        $fs.Dispose()
    }
}

function Get-ScopedFiles {
    param(
        [string]$Extension,
        [bool]$OnlyTests
    )
    $baseDir = if ($OnlyTests) { Join-Path $ProjectRoot 'tests' } else { $ProjectRoot }
    if (-not (Test-Path -LiteralPath $baseDir -PathType Container)) {
        return @()
    }
    $excluded = @('.tools', '.godot', 'build', '.git', '.agents')
    $all = @(Get-ChildItem -LiteralPath $baseDir -Recurse -Filter "*.$Extension" -File -ErrorAction SilentlyContinue)
    $filtered = @()
    foreach ($f in $all) {
        $rel = $f.FullName.Substring($ProjectRoot.Length).TrimStart('\', '/')
        $segs = $rel -split '[\\/]'
        $skip = $false
        foreach ($seg in $segs) {
            if ($excluded -contains $seg.ToLower()) {
                $skip = $true
                break
            }
        }
        if (-not $skip) {
            $filtered += $f
        }
    }
    return @($filtered | Sort-Object -Property FullName)
}

function Invoke-StaticPhase {
    param(
        [string]$GodotExe,
        [bool]$OnlyTests
    )

    Write-Host '=== PHASE: STATIC CHECK ==='
    $failures = 0

    # S1: PowerShell AST parse + pure 7-bit ASCII check
    $psFiles = @(Get-ChildItem -LiteralPath (Join-Path $ProjectRoot 'tests') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
    foreach ($pf in $psFiles) {
        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($pf.FullName, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors -and $parseErrors.Count -gt 0) {
            $failures++
            Write-Host "[STATIC FAIL] PowerShell AST error in $($pf.FullName):"
            foreach ($pe in $parseErrors) {
                Write-Host "    -> $($pe.ToString())"
            }
        } else {
            Write-Host "[STATIC PASS] PowerShell AST OK: $($pf.Name)"
        }
        $rawBytes = [System.IO.File]::ReadAllBytes($pf.FullName)
        $nonAsciiCount = 0
        foreach ($b in $rawBytes) {
            if ($b -gt 127) { $nonAsciiCount++ }
        }
        if ($nonAsciiCount -gt 0) {
            $failures++
            Write-Host "[STATIC FAIL] Non-ASCII bytes ($nonAsciiCount) found in $($pf.FullName)"
        } else {
            Write-Host "[STATIC PASS] Pure 7-bit ASCII OK: $($pf.Name)"
        }
    }

    # S2: GDScript --check-only across scoped .gd files
    $gdFiles = @(Get-ScopedFiles -Extension 'gd' -OnlyTests $OnlyTests)
    if ($gdFiles.Count -eq 0) {
        Write-Host '[STATIC FAIL] Zero .gd files found in scope'
        return $false
    }

    $gdPassed = 0
    foreach ($gf in $gdFiles) {
        $rel = $gf.FullName.Substring($ProjectRoot.Length).TrimStart('\', '/').Replace('\', '/')
        $resPath = 'res://' + $rel
        $res = Invoke-ExternalProcess -FilePath $GodotExe -Arguments @('--headless', '--path', $ProjectRoot, '--check-only', '--script', $resPath) -TimeoutMs 30000
        $combined = ($res.StdOut + "`n" + $res.StdErr)
        $hasErr = ($res.TimedOut -or $res.ExitCode -ne 0 -or ($combined -match '(?i)SCRIPT ERROR|Parse Error|Compile Error|Failed to load script'))
        if ($hasErr) {
            $failures++
            Write-Host "[STATIC FAIL] $resPath (exit=$($res.ExitCode), timeout=$($res.TimedOut))"
            if (-not [string]::IsNullOrWhiteSpace($combined)) {
                Write-Host $combined.Trim()
            }
        } else {
            $gdPassed++
        }
    }
    Write-Host "[STATIC] GDScript --check-only: $gdPassed/$($gdFiles.Count) passed"

    # S3: .tscn format=3 + ext_resource res:// existence validation
    $tscnFiles = @(Get-ScopedFiles -Extension 'tscn' -OnlyTests $OnlyTests)
    $tscnPassed = 0
    foreach ($tf in $tscnFiles) {
        $rel = $tf.FullName.Substring($ProjectRoot.Length).TrimStart('\', '/').Replace('\', '/')
        $text = [System.IO.File]::ReadAllText($tf.FullName)
        $fileOk = $true
        if ($text -notmatch '\[gd_scene\b[^\]]*\bformat=3\b') {
            $fileOk = $false
            $failures++
            Write-Host "[STATIC FAIL] $rel missing [gd_scene ... format=3] header"
        }
        $matches = [regex]::Matches($text, '\[ext_resource\b[^\]]*\bpath="(res://[^"]+)"')
        foreach ($m in $matches) {
            $extRes = $m.Groups[1].Value
            $extRel = $extRes.Substring(6).Replace('/', '\')
            $diskPath = Join-Path $ProjectRoot $extRel
            if (-not (Test-Path -LiteralPath $diskPath -PathType Leaf)) {
                $fileOk = $false
                $failures++
                Write-Host "[STATIC FAIL] $rel references missing ext_resource '$extRes' ($diskPath)"
            }
        }
        if ($fileOk) {
            $tscnPassed++
        }
    }
    Write-Host "[STATIC] TSCN validation: $tscnPassed/$($tscnFiles.Count) passed"

    return ($failures -eq 0)
}

function Invoke-SmokePhase {
    param([string]$GodotExe)

    Write-Host '=== PHASE: HEADLESS SMOKE TEST ==='
    $smokeTscn = Join-Path (Join-Path $ProjectRoot 'tests') 'SmokeTestRunner.tscn'
    if (-not (Test-Path -LiteralPath $smokeTscn -PathType Leaf)) {
        Write-Host "[SMOKE FAIL] Missing scene: $smokeTscn"
        return $false
    }

    $res = Invoke-ExternalProcess -FilePath $GodotExe -Arguments @('--headless', '--path', $ProjectRoot, 'res://tests/SmokeTestRunner.tscn', '--', '--smoke-test') -TimeoutMs 180000
    if (-not [string]::IsNullOrWhiteSpace($res.StdOut)) { Write-Host $res.StdOut.TrimEnd() }
    if (-not [string]::IsNullOrWhiteSpace($res.StdErr)) { Write-Host $res.StdErr.TrimEnd() }

    $combined = ($res.StdOut + "`n" + $res.StdErr)
    if ($res.TimedOut) {
        Write-Host '[SMOKE FAIL] SmokeTestRunner timed out after 180s'
        return $false
    }
    if ($res.ExitCode -ne 0) {
        Write-Host "[SMOKE FAIL] SmokeTestRunner exited with code $($res.ExitCode)"
        return $false
    }
    if ($combined -match '(?i)SCRIPT ERROR|Parse Error|SHADER ERROR|Shader compilation failed|Error calling method') {
        Write-Host '[SMOKE FAIL] Unhandled Godot SCRIPT ERROR / Parse Error / SHADER ERROR / Error calling method detected'
        return $false
    }
    if ($combined -notmatch '\[SMOKE SUMMARY\]') {
        Write-Host '[SMOKE FAIL] Missing [SMOKE SUMMARY] line in output'
        return $false
    }
    return $true
}

function Invoke-TierPhase {
    param(
        [string]$GodotExe,
        [string]$TierArg,
        [string]$FilterArg,
        [string]$JsonOutArg
    )

    Write-Host "=== PHASE: E2E TIER SUITE (tier=$TierArg) ==="
    $runnerTscn = Join-Path (Join-Path (Join-Path $ProjectRoot 'tests') 'e2e') 'E2ERunner.tscn'
    if (-not (Test-Path -LiteralPath $runnerTscn -PathType Leaf)) {
        Write-Host "[E2E FAIL] Missing scene: $runnerTscn"
        return $false
    }

    $argsList = @('--headless', '--path', $ProjectRoot, 'res://tests/e2e/E2ERunner.tscn', '--', '--tier', $TierArg)
    if (-not [string]::IsNullOrWhiteSpace($FilterArg)) {
        $argsList += @('--filter', $FilterArg)
    }

    $absJson = ''
    if (-not [string]::IsNullOrWhiteSpace($JsonOutArg)) {
        $absJson = Resolve-WorkspacePath -InputPath $JsonOutArg
        if (Test-Path -LiteralPath $absJson -PathType Leaf) {
            Remove-Item -LiteralPath $absJson -Force
        }
        $argsList += @('--json-out', $absJson)
    }

    $res = Invoke-ExternalProcess -FilePath $GodotExe -Arguments $argsList -TimeoutMs 300000
    if (-not [string]::IsNullOrWhiteSpace($res.StdOut)) { Write-Host $res.StdOut.TrimEnd() }
    if (-not [string]::IsNullOrWhiteSpace($res.StdErr)) { Write-Host $res.StdErr.TrimEnd() }

    $combined = ($res.StdOut + "`n" + $res.StdErr)
    if ($res.TimedOut) {
        Write-Host '[E2E FAIL] E2ERunner timed out after 300s'
        return $false
    }
    if ($res.ExitCode -ne 0) {
        Write-Host "[E2E FAIL] E2ERunner exited with code $($res.ExitCode)"
        return $false
    }
    if ($combined -match '(?i)SCRIPT ERROR|Parse Error|SHADER ERROR|Shader compilation failed|Error calling method') {
        Write-Host '[E2E FAIL] Unhandled Godot SCRIPT ERROR / Parse Error / SHADER ERROR / Error calling method detected'
        return $false
    }
    if ($combined -notmatch '\[E2E SUMMARY\]') {
        Write-Host '[E2E FAIL] Missing [E2E SUMMARY] line in output'
        return $false
    }

    if (-not [string]::IsNullOrWhiteSpace($absJson)) {
        if (-not (Test-Path -LiteralPath $absJson -PathType Leaf)) {
            Write-Host "[E2E FAIL] Expected JSON report not written: $absJson"
            return $false
        }
        $jsonObj = ([System.IO.File]::ReadAllText($absJson)) | ConvertFrom-Json
        if ([int]$jsonObj.total -le 0 -or [int]$jsonObj.failed -ne 0) {
            Write-Host "[E2E FAIL] JSON report asserts failure (total=$($jsonObj.total), failed=$($jsonObj.failed))"
            return $false
        }
        Write-Host "[E2E PASS] Verified JSON report: total=$($jsonObj.total), passed=$($jsonObj.passed), failed=$($jsonObj.failed)"
    }

    return $true
}

function Invoke-VisualPhase {
    param(
        [string]$GodotExe,
        [bool]$IsPoc,
        [string]$OutDirArg
    )

    Write-Host "=== PHASE: REAL-VULKAN 1440P VISUAL CAPTURE (poc=$IsPoc) ==="
    $vchTscn = Join-Path (Join-Path $ProjectRoot 'tests') 'VisualCaptureHarness.tscn'
    if (-not (Test-Path -LiteralPath $vchTscn -PathType Leaf)) {
        Write-Host "[VISUAL FAIL] Missing scene: $vchTscn"
        return $false
    }

    $absOutDir = Resolve-WorkspacePath -InputPath $OutDirArg
    if (-not (Test-Path -LiteralPath $absOutDir -PathType Container)) {
        [void](New-Item -ItemType Directory -Path $absOutDir -Force)
    }

    $expectedPngs = if ($IsPoc) { $PocPngs } else { $ShowcasePngs }

    # Anti-stale cleanup before launching Godot
    foreach ($png in $expectedPngs) {
        $p = Join-Path $absOutDir $png
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            Remove-Item -LiteralPath $p -Force
        }
    }
    $telFile = Join-Path $absOutDir 'telemetry_3070ti.json'
    if (Test-Path -LiteralPath $telFile -PathType Leaf) {
        Remove-Item -LiteralPath $telFile -Force
    }

    $argsList = @(
        '--rendering-driver', 'vulkan',
        '--rendering-method', 'forward_plus',
        '--audio-driver', 'Dummy',
        '--borderless',
        '--resolution', '2560x1440',
        '--position', '0,0',
        '--path', $ProjectRoot,
        'res://tests/VisualCaptureHarness.tscn',
        '--',
        '--preset', 'RTX_ULTRA',
        '--output-dir', $absOutDir
    )
    if ($IsPoc) {
        $argsList += '--poc-mode'
    }

    $res = Invoke-ExternalProcess -FilePath $GodotExe -Arguments $argsList -TimeoutMs 240000 -ApplyVulkanEnvMitigation
    if (-not [string]::IsNullOrWhiteSpace($res.StdOut)) { Write-Host $res.StdOut.TrimEnd() }
    if (-not [string]::IsNullOrWhiteSpace($res.StdErr)) { Write-Host $res.StdErr.TrimEnd() }

    $combined = ($res.StdOut + "`n" + $res.StdErr)
    if ($res.TimedOut) {
        Write-Host '[VISUAL FAIL] VisualCaptureHarness timed out after 240s'
        return $false
    }
    if ($res.ExitCode -ne 0) {
        Write-Host "[VISUAL FAIL] VisualCaptureHarness exited with code $($res.ExitCode)"
        return $false
    }
    if ($combined -match '(?i)SCRIPT ERROR|Parse Error|SHADER ERROR|Shader compilation failed|Error calling method') {
        Write-Host '[VISUAL FAIL] Unhandled Godot SCRIPT ERROR / Parse Error / SHADER ERROR / Error calling method detected'
        return $false
    }

    $ok = $true

    # Independent pure-byte PNG IHDR 2560x1440 verification
    foreach ($png in $expectedPngs) {
        $fullPng = Join-Path $absOutDir $png
        $chk = Test-PngHeader2560x1440 -PngPath $fullPng
        if (-not $chk.Valid) {
            $ok = $false
            Write-Host "[VISUAL FAIL] PNG check failed for ${png}: $($chk.Error)"
        } else {
            Write-Host "[VISUAL PASS] PNG verified: $png ($($chk.Width)x$($chk.Height), $($chk.Size) bytes)"
        }
    }

    # Independent telemetry_3070ti.json verification
    if (-not (Test-Path -LiteralPath $telFile -PathType Leaf)) {
        Write-Host "[VISUAL FAIL] Missing telemetry file: $telFile"
        return $false
    }
    $tel = ([System.IO.File]::ReadAllText($telFile)) | ConvertFrom-Json
    if ([int]$tel.resolution[0] -ne 2560 -or [int]$tel.resolution[1] -ne 1440) {
        $ok = $false
        Write-Host "[VISUAL FAIL] Telemetry resolution != 2560x1440"
    }
    if (-not [bool]$tel.checks.all_captures_valid -or -not [bool]$tel.pass) {
        $ok = $false
        Write-Host "[VISUAL FAIL] Telemetry reported pass=$($tel.pass), all_captures_valid=$($tel.checks.all_captures_valid)"
    }
    if (-not $IsPoc) {
        $fps = [double]$tel.steady_state_fps
        $vram = [double]$tel.peak_vram_mb
        if ($fps -lt 110.0) {
            $ok = $false
            Write-Host "[VISUAL FAIL] Steady-state FPS $fps < 110.0"
        }
        if ($vram -le 0.0 -or $vram -ge 4096.0) {
            $ok = $false
            Write-Host "[VISUAL FAIL] Peak VRAM $vram MB outside (0, 4096)"
        }
        if (-not [bool]$tel.checks.is_rtx_3070_ti) {
            $ok = $false
            Write-Host "[VISUAL FAIL] GPU adapter '$($tel.gpu_adapter)' is not RTX 3070 Ti"
        }
        foreach ($vp in @($tel.viewpoints)) {
            if (-not [bool]$vp.valid -or [int]$vp.width -ne 2560 -or [int]$vp.height -ne 1440) {
                $ok = $false
                Write-Host "[VISUAL FAIL] Telemetry viewpoint '$($vp.id)' invalid ($($vp.width)x$($vp.height), valid=$($vp.valid))"
            }
        }
    }
    if ($ok) {
        Write-Host "[VISUAL PASS] Telemetry verified: fps=$($tel.steady_state_fps), peak_vram_mb=$($tel.peak_vram_mb), adapter=$($tel.gpu_adapter)"
    }
    return $ok
}

function Invoke-ExportCheckPhase {
    Write-Host '=== PHASE: STANDALONE WINDOWS EXPORT CHECK ==='
    $ok = $true
    $buildDir = Join-Path $ProjectRoot 'build'
    $exePath = Join-Path $buildDir 'ProtocolBoilermaker.exe'
    $consoleExePath = Join-Path $buildDir 'ProtocolBoilermaker.console.exe'
    $pckPath = Join-Path $buildDir 'ProtocolBoilermaker.pck'
    $batPath = Join-Path $ProjectRoot 'run_game.bat'

    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        Write-Host "[EXPORT FAIL] Missing executable: $exePath"
        $ok = $false
    } else {
        $exeInfo = Get-Item -LiteralPath $exePath
        if ($exeInfo.Length -le 10485760) {
            Write-Host "[EXPORT FAIL] Executable too small ($($exeInfo.Length) bytes <= 10 MB): $exePath"
            $ok = $false
        } else {
            Write-Host "[EXPORT PASS] Executable present: $exePath ($($exeInfo.Length) bytes)"
        }
    }

    if (-not (Test-Path -LiteralPath $batPath -PathType Leaf)) {
        Write-Host "[EXPORT FAIL] Missing launcher: $batPath"
        $ok = $false
    } else {
        $batText = [System.IO.File]::ReadAllText($batPath)
        if ([string]::IsNullOrWhiteSpace($batText) -or ($batText -notmatch '(?i)ProtocolBoilermaker\.exe')) {
            Write-Host "[EXPORT FAIL] run_game.bat must be non-empty and reference ProtocolBoilermaker.exe"
            $ok = $false
        } else {
            Write-Host "[EXPORT PASS] Launcher verified: $batPath"
        }
    }

    if (-not $ok) {
        return $false
    }

    # Verify PCK integrity (paired .pck OR embedded PCK with GDPC magic)
    $pckValid = $false
    if (Test-Path -LiteralPath $pckPath -PathType Leaf) {
        $pckInfo = Get-Item -LiteralPath $pckPath
        if ($pckInfo.Length -gt 65536) {
            $hdr = New-Object byte[] 4
            $fs = [System.IO.File]::OpenRead($pckPath)
            try {
                [void]$fs.Read($hdr, 0, 4)
            } finally {
                $fs.Dispose()
            }
            if ($hdr[0] -eq 71 -and $hdr[1] -eq 68 -and $hdr[2] -eq 80 -and $hdr[3] -eq 67) {
                $pckValid = $true
                Write-Host "[EXPORT PASS] Paired PCK verified (GDPC magic, $($pckInfo.Length) bytes)"
            }
        }
    } elseif ((Get-Item -LiteralPath $exePath).Length -gt 52428800) {
        if (Test-EmbeddedPckMagic -ExePath $exePath) {
            $pckValid = $true
            Write-Host '[EXPORT PASS] Embedded PCK verified (GDPC magic inside executable)'
        }
    }

    if (-not $pckValid) {
        Write-Host '[EXPORT FAIL] Valid GDPC PCK archive not found (neither paired .pck nor embedded PCK)'
        return $false
    }

    # Clean headless launch/quit verification with --log-file
    $launchExe = if (Test-Path -LiteralPath $consoleExePath -PathType Leaf) { $consoleExePath } else { $exePath }
    $logPath = Join-Path $buildDir '_export_check.log'
    if (Test-Path -LiteralPath $logPath -PathType Leaf) {
        Remove-Item -LiteralPath $logPath -Force
    }

    $launchOk = $true
    try {
        $res = Invoke-ExternalProcess -FilePath $launchExe -Arguments @('--headless', '--log-file', $logPath, '--quit-after', '30') -WorkingDirectory $buildDir -TimeoutMs 45000 -ApplyVulkanEnvMitigation
        if ($res.TimedOut) {
            Write-Host '[EXPORT FAIL] Exported executable timed out during --headless --quit-after 30 check'
            $launchOk = $false
        }
        if ($res.ExitCode -ne 0) {
            Write-Host "[EXPORT FAIL] Exported executable exited with code $($res.ExitCode)"
            $launchOk = $false
        }
        $logText = ''
        if (Test-Path -LiteralPath $logPath -PathType Leaf) {
            $logText = [System.IO.File]::ReadAllText($logPath)
        } else {
            Write-Host "[EXPORT FAIL] Engine did not produce --log-file at $logPath (possible silent boot abort)"
            $launchOk = $false
        }
        $combined = ($res.StdOut + "`n" + $res.StdErr + "`n" + $logText)
        $errPattern = '(?i)SCRIPT ERROR|Parse Error|SHADER ERROR|Shader compilation failed|Error calling method|Failed loading resource|Cannot open file|Error opening file|Missing resource|Could not find|pck.*not found|ERROR:.*res://'
        if ($combined -match $errPattern) {
            Write-Host '[EXPORT FAIL] Startup / missing-resource error detected in export launch log:'
            Write-Host $combined.Trim()
            $launchOk = $false
        } elseif ($launchOk) {
            Write-Host '[EXPORT PASS] Exported executable booted and quit cleanly with zero startup errors'
        }
    } finally {
        if (Test-Path -LiteralPath $logPath -PathType Leaf) {
            Remove-Item -LiteralPath $logPath -Force -ErrorAction SilentlyContinue
        }
    }

    return $launchOk
}

# =============================================================================
# Main Dispatch
# =============================================================================

if ($PocMode -and -not $VisualOnly) {
    $VisualOnly = $true
}
if ($TestsOnly -and -not $StaticOnly -and -not $SmokeOnly -and -not $VisualOnly -and -not $ExportCheck -and [string]::IsNullOrWhiteSpace($Tier)) {
    $StaticOnly = $true
}

$runStatic = [bool]$StaticOnly
$runSmoke = [bool]$SmokeOnly
$runTier = (-not [string]::IsNullOrWhiteSpace($Tier))
$runVisual = [bool]$VisualOnly
$runExport = [bool]$ExportCheck

if (-not ($runStatic -or $runSmoke -or $runTier -or $runVisual -or $runExport)) {
    $runStatic = $true
    $runSmoke = $true
    $runTier = $true
    $Tier = 'all'
}

$needsGodot = ($runStatic -or $runSmoke -or $runTier -or $runVisual)
$godotExe = ''

if ($needsGodot) {
    $godotExe = Resolve-GodotConsoleBinary -OverridePath $GodotBin
    if ([string]::IsNullOrWhiteSpace($godotExe)) {
        exit 2
    }

    $verRes = Invoke-ExternalProcess -FilePath $godotExe -Arguments @('--version') -TimeoutMs 15000
    if ($verRes.TimedOut -or $verRes.ExitCode -ne 0) {
        Write-Host "[ERROR] Failed executing Godot --version ($godotExe): $($verRes.StdErr)"
        exit 2
    }
    $verStr = $verRes.StdOut.Trim()
    Write-Host "[RUNNER] Using Godot console binary: $godotExe ($verStr)"
    if (-not $verStr.StartsWith('4.6.')) {
        Write-Host "[WARN] Expected Godot 4.6.x, detected '$verStr'"
    }

    $projFile = Join-Path $ProjectRoot 'project.godot'
    if (-not (Test-Path -LiteralPath $projFile -PathType Leaf)) {
        Write-Host "[ERROR] Missing project.godot at $projFile"
        exit 2
    }
}

$overallOk = $true

if ($runStatic) {
    if (-not (Invoke-StaticPhase -GodotExe $godotExe -OnlyTests ([bool]$TestsOnly))) {
        $overallOk = $false
    }
}
if ($runSmoke) {
    if (-not (Invoke-SmokePhase -GodotExe $godotExe)) {
        $overallOk = $false
    }
}
if ($runTier) {
    if (-not (Invoke-TierPhase -GodotExe $godotExe -TierArg $Tier -FilterArg $Filter -JsonOutArg $JsonOut)) {
        $overallOk = $false
    }
}
if ($runVisual) {
    if (-not (Invoke-VisualPhase -GodotExe $godotExe -IsPoc ([bool]$PocMode) -OutDirArg $OutputDir)) {
        $overallOk = $false
    }
}
if ($runExport) {
    if (-not (Invoke-ExportCheckPhase)) {
        $overallOk = $false
    }
}

if ($overallOk) {
    Write-Host '[RUNNER SUMMARY] ALL REQUESTED PHASES PASSED'
    exit 0
} else {
    Write-Host '[RUNNER SUMMARY] ONE OR MORE PHASES FAILED'
    exit 1
}
