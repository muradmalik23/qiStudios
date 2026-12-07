Set-Location C:\Users\Murad\Documents\Projects\qiStudios
for ($i = 1; $i -le 6; $i++) {
  $o = powershell -File tools\run_lan_test.ps1 -Scene test -Port 0 -Timeout 60 2>&1
  $rows = $o | Select-String -Pattern "^(host|client1)\s"
  "RUN test #$i"; $rows | % { "  " + $_.Line.Trim() }
  ($o | Select-String -Pattern "^(PASS|FAIL): LAN") | % { "  " + $_.Line }
}
$o = powershell -File tools\run_lan_test.ps1 -Port 0 -Timeout 180 2>&1
"RUN realworld"; ($o | Select-String -Pattern "^(host|client1)\s") | % { "  " + $_.Line.Trim() }
($o | Select-String -Pattern "^(PASS|FAIL): LAN|x\d+ ") | Select -First 8 | % { "  " + $_.Line }
$o2 = powershell -File tests\pve\net\run_exit_crash.ps1 -Quit 45 -Tag realworld_q 2>&1
"RUN offline realworld"; $o2 | Select -First 2
