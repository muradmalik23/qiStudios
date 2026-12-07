# Characters integration: atomic install of a checked temp copy over a real file.
# Usage: -File run_lan_install.ps1 -Src build/tmp_characters/X.gd -Dst path/X.gd
param([Parameter(Mandatory = $true)][string]$Src, [Parameter(Mandatory = $true)][string]$Dst)
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $root
$s = (Resolve-Path $Src).Path
$d = Join-Path $root $Dst
$want = (Get-FileHash $s).Hash
for ($i = 0; $i -lt 20; $i++) {
    try { [IO.File]::Copy($s, $d, $true) } catch { Start-Sleep -Milliseconds 500; continue }
    if ((Get-FileHash $d).Hash -eq $want) { Write-Output "INSTALLED $Dst ($want)"; exit 0 }
    Start-Sleep -Milliseconds 500
}
Write-Output "INSTALL FAILED $Dst"
exit 1
