# CASCO Live Translate - check that the servers answer
#   powershell -ExecutionPolicy Bypass -File .\test.ps1
#   powershell -ExecutionPolicy Bypass -File .\test.ps1 -Wav C:\path\speech.wav   # transcribe your own recording
#   powershell -ExecutionPolicy Bypass -File .\test.ps1 -Server 192.168.1.20        # test another PC from this one
param([string]$Wav = '', [string]$Server = '127.0.0.1')
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config
Add-Type -AssemblyName System.Net.Http
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
$failed = 0

# --- 1. Speech -----------------------------------------------------------------
Write-Step "Speech server  http://$($Server):$($c.SpeechPort)"
if ($Wav) {
    $bytes = [IO.File]::ReadAllBytes((Resolve-Path $Wav))
} else {
    # 1 second of a quiet 440 Hz tone, 16 kHz mono 16-bit - only checks that the server answers
    $rate = 16000; $n = $rate
    $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $ms
    $w.Write([Text.Encoding]::ASCII.GetBytes('RIFF')); $w.Write([int](36 + $n * 2)); $w.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
    $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]1); $w.Write([int]$rate); $w.Write([int]($rate * 2)); $w.Write([int16]2); $w.Write([int16]16)
    $w.Write([Text.Encoding]::ASCII.GetBytes('data')); $w.Write([int]($n * 2))
    for ($i = 0; $i -lt $n; $i++) { $w.Write([int16](3000 * [Math]::Sin(2 * [Math]::PI * 440 * $i / $rate))) }
    $w.Flush(); $bytes = $ms.ToArray()
}
$http = New-Object Net.Http.HttpClient
$http.Timeout = [TimeSpan]::FromSeconds(120)
try {
    $form = New-Object Net.Http.MultipartFormDataContent
    $file = New-Object Net.Http.ByteArrayContent (, $bytes)
    $file.Headers.ContentType = [Net.Http.Headers.MediaTypeHeaderValue]::Parse('audio/wav')
    $form.Add($file, 'file', 'chunk.wav')
    foreach ($kv in @(@('response_format', 'json'), @('language', 'auto'), @('translate', 'false'), @('no_timestamps', 'true'))) {
        $form.Add((New-Object Net.Http.StringContent $kv[1]), $kv[0])
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $resp = $http.PostAsync("http://$($Server):$($c.SpeechPort)/v1/audio/transcriptions", $form).Result
    $body = $resp.Content.ReadAsStringAsync().Result
    if (-not $resp.IsSuccessStatusCode) { throw "HTTP $([int]$resp.StatusCode): $body" }
    $text = ($body | ConvertFrom-Json).text
    Write-Host "OK in $([math]::Round($sw.Elapsed.TotalSeconds, 1)) s. Text: '$($text.Trim())'" -ForegroundColor Green
    if (-not $Wav) { Write-Host '(A test tone has no words, so empty or odd text is normal. Use -Wav to try real speech.)' }
} catch {
    $failed++
    Write-Host "FAILED: $($_.Exception.GetBaseException().Message)" -ForegroundColor Red
    Write-Host 'Is it running? Start it with .\start.ps1'
}

# --- 2. Arabic translation ------------------------------------------------------
if ($c.EnableArabic) {
    Write-Step "Translation server  http://$($Server):$($c.TranslationPort)  ($($c.TranslationModel))"
    $req = @{
        model = $c.TranslationModel; temperature = 0.2; stream = $false
        messages = @(
            @{ role = 'system'; content = 'You translate TV subtitles into Modern Standard Arabic. Reply with the Arabic translation only, no notes, no quotes, no transliteration. Keep names as they are.' },
            @{ role = 'user'; content = 'Good evening, and welcome to the news.' }
        )
    } | ConvertTo-Json -Depth 5
    try {
        $content = New-Object Net.Http.StringContent ($req, [Text.Encoding]::UTF8, 'application/json')
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $resp = $http.PostAsync("http://$($Server):$($c.TranslationPort)/v1/chat/completions", $content).Result
        $raw = $resp.Content.ReadAsByteArrayAsync().Result
        $body = [Text.Encoding]::UTF8.GetString($raw)
        if (-not $resp.IsSuccessStatusCode) { throw "HTTP $([int]$resp.StatusCode): $body" }
        $answer = ($body | ConvertFrom-Json).choices[0].message.content
        Write-Host "OK in $([math]::Round($sw.Elapsed.TotalSeconds, 1)) s (the first request also loads the model)." -ForegroundColor Green
        Write-Host "  'Good evening, and welcome to the news.'  ->  $answer"
    } catch {
        $failed++
        Write-Host "FAILED: $($_.Exception.GetBaseException().Message)" -ForegroundColor Red
        Write-Host 'Is it running? Start it with .\start.ps1'
    }
}

$http.Dispose()
Write-Host ''
if ($failed -eq 0) { Write-Host 'All checks passed.' -ForegroundColor Green } else { Write-Host "$failed check(s) failed." -ForegroundColor Red; exit 1 }
