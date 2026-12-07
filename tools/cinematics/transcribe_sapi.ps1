param(
    [Parameter(Mandatory = $true)][string]$ListFile,
    [Parameter(Mandatory = $true)][string]$OutFile
)
# Offline transcription of WAV files with the Windows desktop speech recognizer (dictation grammar).
# Output: JSON object { "<file name>": "<best transcript>" }.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech
$culture = New-Object System.Globalization.CultureInfo('en-US')
$result = @{}
foreach ($path in Get-Content -LiteralPath $ListFile) {
    if ([string]::IsNullOrWhiteSpace($path)) { continue }
    $eng = New-Object System.Speech.Recognition.SpeechRecognitionEngine($culture)
    try {
        $eng.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
        $eng.SetInputToWaveFile($path)
        $eng.BabbleTimeout = [TimeSpan]::FromSeconds(0)
        $eng.InitialSilenceTimeout = [TimeSpan]::FromSeconds(3)
        $eng.EndSilenceTimeout = [TimeSpan]::FromSeconds(0.6)
        $bytes = (Get-Item -LiteralPath $path).Length
        $durSec = [Math]::Max(0.0, ($bytes - 44) / 32000.0)  # 16 kHz mono s16
        $parts = New-Object System.Collections.Generic.List[string]
        for ($i = 0; $i -lt 40; $i++) {
            $r = $null
            try { $r = $eng.Recognize() } catch { break }
            if ($null -ne $r) { $parts.Add($r.Text) }
            if ($eng.AudioPosition.TotalSeconds -ge ($durSec - 0.25)) { break }
        }
        $result[[System.IO.Path]::GetFileName($path)] = ($parts -join ' ')
    }
    finally {
        $eng.Dispose()
    }
}
$result | ConvertTo-Json -Depth 3 | Out-File -LiteralPath $OutFile -Encoding utf8
