param([string]$Scene = "", [int]$Quit = 40, [string]$Tag = "offline", [string]$Extra = "")
$root = 'C:\Users\Murad\Documents\Projects\qiStudios'
Set-Location $root
$exe = Join-Path $root '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
$logDir = Join-Path $root 'build\logs\net'
New-Item -ItemType Directory -Force $logDir | Out-Null
$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$out = Join-Path $logDir "crash_${Tag}_$ts.log"
$err = Join-Path $logDir "crash_${Tag}_$ts.err.log"
$a = @('--headless', '--audio-driver', 'Dummy', '--path', '.', '--', '--offline', '--name=Solo', '--skip_intro', "--quit_after=$Quit")
if ($Scene -ne "") { $a += "--match_scene=$Scene" }
if ($Extra -ne "") { $a += $Extra.Split(' ') }
$p = Start-Process -FilePath $exe -ArgumentList $a -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -NoNewWindow; $null = $p.Handle
$p.WaitForExit(($Quit + 90) * 1000) | Out-Null
if (-not $p.HasExited) { $p.Kill(); Write-Output "KILLED (hang)" }
Write-Output "EXIT=$($p.ExitCode) log=$out"
Get-Content $out | Select-String 'NET_SUMMARY|NET_MATCH_READY' | % { $_.Line }
Write-Output '--- err tail'
Get-Content $err -Tail 6
