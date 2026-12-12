# CASCO Live Translate - start the servers
#   powershell -ExecutionPolicy Bypass -File .\start.ps1
#   add -Hidden to run without windows (used by autostart)
param([switch]$Hidden)
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config
$style = if ($Hidden) { 'Hidden' } else { 'Minimized' }

function Test-PortBusy([int]$port) {
    [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)
}

# --- Speech server ----------------------------------------------------------
$exe = Get-WhisperExe $c
if (-not $exe -or -not (Test-Path $c.ModelFile)) { throw 'Not installed yet. Run .\install.ps1 first.' }
if (Test-PortBusy $c.SpeechPort) {
    Write-Host "Speech server: port $($c.SpeechPort) is already in use (already running?) - skipped." -ForegroundColor Yellow
} else {
    $wargs = @('--host', '0.0.0.0', '--port', $c.SpeechPort, '-m', "`"$($c.ModelFile)`"",
              '-l', 'auto', '-t', $c.Threads, '--inference-path', '/v1/audio/transcriptions')
    Start-Process $exe.FullName -ArgumentList $wargs -WorkingDirectory $exe.DirectoryName -WindowStyle $style | Out-Null
    Write-Host "Speech server started on port $($c.SpeechPort)." -ForegroundColor Green
}

# --- Translation server -----------------------------------------------------
if ($c.EnableArabic) {
    if (-not (Test-Path $c.OllamaExe)) { throw 'Arabic translator is not installed. Run .\install.ps1 again.' }
    if (Test-PortBusy $c.TranslationPort) {
        Write-Host "Translation server: port $($c.TranslationPort) is already in use (already running?) - skipped." -ForegroundColor Yellow
    } else {
        $env:OLLAMA_MODELS = $c.OllamaModels
        $env:OLLAMA_HOST = "0.0.0.0:$($c.TranslationPort)"
        Start-Process $c.OllamaExe -ArgumentList 'serve' -WorkingDirectory $c.OllamaDir -WindowStyle $style | Out-Null
        Write-Host "Translation server started on port $($c.TranslationPort)." -ForegroundColor Green
    }
}

$ip = Get-LanIp
Write-Host ''
Write-Host 'Enter these in your player (CASCO Player: AI subtitles > Server settings):'
Write-Host "  Speech server        http://$($ip):$($c.SpeechPort)   (key: leave empty)"
if ($c.EnableArabic) {
    Write-Host "  Arabic translation   http://$($ip):$($c.TranslationPort)   model: $($c.TranslationModel)"
}
Write-Host ''
Write-Host 'Stop everything with  .\stop.ps1'
