# CASCO Live Translate - start the servers
#   powershell -ExecutionPolicy Bypass -File .\start.ps1
#   add -Hidden to run without windows (used by autostart)
param([switch]$Hidden)
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config
$style = if ($Hidden) { 'Hidden' } else { 'Minimized' }
$failed = 0

function Test-PortBusy([int]$port) {
    [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)
}

# True when something accepts connections on the port; false if the process died or time ran out.
function Wait-Port([int]$port, $proc, [int]$seconds) {
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        if ($proc -and $proc.HasExited) { return $false }
        $tcp = New-Object Net.Sockets.TcpClient
        try { $tcp.Connect('127.0.0.1', $port); return $true }
        catch { Start-Sleep -Milliseconds 500 }
        finally { $tcp.Dispose() }
    }
    return $false
}

# --- Speech server ----------------------------------------------------------
$exe = Get-WhisperExe $c
if (-not $exe -or -not (Test-Path $c.ModelFile)) { throw 'Not installed yet. Run .\install.ps1 first.' }
$speech = $null
if (Test-PortBusy $c.SpeechPort) {
    Write-Host "Speech server: port $($c.SpeechPort) is already in use (already running?) - not started again." -ForegroundColor Yellow
} else {
    $wargs = @('--host', '0.0.0.0', '--port', $c.SpeechPort, '-m', "`"$($c.ModelFile)`"",
              '-l', 'auto', '-t', $c.Threads, '--inference-path', '/v1/audio/transcriptions')
    $speech = Start-Process $exe.FullName -ArgumentList $wargs -WorkingDirectory $exe.DirectoryName -WindowStyle $style -PassThru
}

# --- Translation server -----------------------------------------------------
$translation = $null
if ($c.EnableArabic) {
    if (-not (Test-Path $c.OllamaExe)) { throw 'Arabic translator is not installed. Run .\install.ps1 again.' }
    if (Test-PortBusy $c.TranslationPort) {
        Write-Host "Translation server: port $($c.TranslationPort) is already in use (already running?) - not started again." -ForegroundColor Yellow
    } else {
        $env:OLLAMA_MODELS = $c.OllamaModels
        $env:OLLAMA_HOST = "0.0.0.0:$($c.TranslationPort)"
        $translation = Start-Process $c.OllamaExe -ArgumentList 'serve' -WorkingDirectory $c.OllamaDir -WindowStyle $style -PassThru
    }
}

# --- Check that what was started really answers -----------------------------
if ($speech -or $translation) { Write-Host 'Waiting for the servers to answer...' }
if ($speech) {
    if (Wait-Port $c.SpeechPort $speech 90) {
        Write-Host "Speech server is running on port $($c.SpeechPort)." -ForegroundColor Green
    } else {
        $failed++
        Write-Host "Speech server did not start on port $($c.SpeechPort)." -ForegroundColor Red
        Write-Host "  To see the error, run it by hand:  & '$($exe.FullName)' -m '$($c.ModelFile)' --port $($c.SpeechPort)"
        Write-Host "  With a graphics card, try Gpu = 'cpu' in config.psd1, then run .\install.ps1 again."
    }
}
if ($translation) {
    if (Wait-Port $c.TranslationPort $translation 60) {
        Write-Host "Translation server is running on port $($c.TranslationPort)." -ForegroundColor Green
        try {
            $tags = Invoke-RestMethod "http://127.0.0.1:$($c.TranslationPort)/api/tags" -TimeoutSec 5
            if (-not ($tags.models | Where-Object { $_.name -eq $c.TranslationModel -or $_.name -eq "$($c.TranslationModel):latest" })) {
                Write-Host "  Note: model '$($c.TranslationModel)' is not downloaded yet. Run .\install.ps1 again." -ForegroundColor Yellow
            }
        } catch { }
    } else {
        $failed++
        Write-Host "Translation server did not start on port $($c.TranslationPort)." -ForegroundColor Red
        Write-Host "  Run  & '$($c.OllamaExe)' serve  by hand to see the error."
    }
}

if ($failed) {
    Write-Host ''
    Write-Host 'Not everything started - fix the problem above, then run .\start.ps1 again.' -ForegroundColor Red
    exit 1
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
