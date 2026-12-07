$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$dir = 'build\cinematics_vo\final16k'
New-Item -ItemType Directory -Force $dir | Out-Null
$list = @()
foreach ($f in Get-ChildItem assets\audio\witt_intro\*.ogg) {
    $o = Join-Path (Resolve-Path $dir) ($f.BaseName + '.wav')
    cmd /c "ffmpeg -y -hide_banner -loglevel error -i `"$($f.FullName)`" -ac 1 -ar 16000 -c:a pcm_s16le `"$o`""
    $list += $o
}
$lf = Join-Path (Resolve-Path 'build\cinematics_vo') 'final_list.txt'
$list | Set-Content -Encoding UTF8 $lf
$out = Join-Path (Resolve-Path 'build\cinematics_vo') 'final_asr.json'
powershell -NoProfile -ExecutionPolicy Bypass -File tools\cinematics\transcribe_sapi.ps1 -ListFile $lf -OutFile $out
$j = Get-Content $out -Raw | ConvertFrom-Json
$j.PSObject.Properties | % { "{0,-34} {1}" -f $_.Name, $_.Value }
