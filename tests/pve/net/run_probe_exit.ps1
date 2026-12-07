param([string]$Modes = "direct,free,freewait", [int]$Wait = 30)
$root = 'C:\Users\Murad\Documents\Projects\qiStudios'
Set-Location $root
$exe = Join-Path $root '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
$logDir = Join-Path $root 'build\logs\net'
$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$procs = @{}
foreach ($m in $Modes.Split(',')) {
  $out = Join-Path $logDir "probe_${m}_$ts.log"
  $err = Join-Path $logDir "probe_${m}_$ts.err.log"
  $a = @('--headless', '--audio-driver', 'Dummy', '--path', '.', '-s', 'res://tests/pve/net/probe_exit_crash.gd', '--', "--mode=$m", "--wait=$Wait")
  $p = Start-Process -FilePath $exe -ArgumentList $a -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -NoNewWindow
  $null = $p.Handle
  $procs[$m] = @($p, $out, $err)
}
foreach ($m in $procs.Keys) {
  $p = $procs[$m][0]
  $p.WaitForExit(($Wait + 150) * 1000) | Out-Null
  if (-not $p.HasExited) { $p.Kill(); Write-Output "$m KILLED (hang)" }
  Write-Output "MODE=$m EXIT=$($p.ExitCode)"
  Get-Content $procs[$m][1] | Select-String 'PROBE' | % { "  " + $_.Line }
  Get-Content $procs[$m][2] -Tail 4 | % { "  err: " + $_ }
}
