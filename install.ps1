# CASCO Live Translate - installer
# Downloads the speech engine, the speech model and (optionally) the Arabic translator,
# using the settings in config.psd1. Safe to run again after changing settings.
#
# Run in a normal PowerShell window (NOT as administrator):
#   powershell -ExecutionPolicy Bypass -File .\install.ps1
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config
# Windows PowerShell 5.1 draws a progress bar that makes big downloads many times slower.
$ProgressPreference = 'SilentlyContinue'

Write-Host "Install folder: $($c.InstallDir)"
Assert-InstallDirSafe $c   # refuses a folder that already holds someone else's files
New-Item -ItemType Directory -Force $c.InstallDir, $c.ModelsDir | Out-Null
# marker file: uninstall.ps1 only deletes from a folder that has it
Set-Content (Join-Path $c.InstallDir $script:InstallMarker) 'Created by CASCO Live Translate install.ps1'

# ---------------------------------------------------------------------------
# 1. Speech engine (whisper.cpp server)
# ---------------------------------------------------------------------------
Write-Step 'Speech engine (whisper.cpp)'
$script:releases = $null
function Get-WhisperReleases {
    if (-not $script:releases) {
        $script:releases = Invoke-RestMethod 'https://api.github.com/repos/ggml-org/whisper.cpp/releases?per_page=30' -Headers @{ 'User-Agent' = 'casco-live-translate' }
    }
    return $script:releases
}

function Install-WhisperBuild([string]$pattern, [string]$label) {
    $asset = $null
    foreach ($r in Get-WhisperReleases) {
        $asset = $r.assets | Where-Object { $_.name -match $pattern -and $_.name -match 'x64' -and $_.name -like '*.zip' } | Select-Object -First 1
        if ($asset) { break }
    }
    if (-not $asset) { return $false }

    # Download and unpack next to the old install; swap only when the new one is complete,
    # so a failed download never destroys a working install.
    $new = "$($c.WhisperDir).new"
    if (Test-Path $new) { Remove-Item -Recurse -Force $new }
    New-Item -ItemType Directory -Force $new | Out-Null
    $zip = Join-Path $c.InstallDir $asset.name
    Write-Host "Downloading $($asset.name) ($([math]::Round($asset.size / 1MB)) MB) - $label build"
    try {
        Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
        Expand-Archive $zip -DestinationPath $new -Force
    } finally {
        if (Test-Path $zip) { Remove-Item $zip -Force }
    }
    if (-not (Get-ChildItem $new -Recurse -Filter whisper-server.exe | Select-Object -First 1)) {
        Remove-Item -Recurse -Force $new
        return $false
    }
    if (Test-Path $c.WhisperDir) {
        try { Remove-Item -Recurse -Force $c.WhisperDir }
        catch { throw "Could not replace the old speech engine ($($_.Exception.Message)). Run .\stop.ps1 and try again." }
    }
    Move-Item $new $c.WhisperDir
    Set-Content (Join-Path $c.WhisperDir 'build-used.txt') $label
    return $true
}

$cards = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join '; '
Write-Host "Graphics card(s): $cards"
$want = 'cpu'
if ($c.Gpu -eq 'auto') {
    if ($cards -match 'NVIDIA') { $want = 'cuda' }
    elseif ($cards -match 'AMD|Radeon|Intel\(R\) (Arc|Iris|UHD)') { $want = 'vulkan' }
}
$buildFile = Join-Path $c.WhisperDir 'build.txt'      # the build that was asked for
$usedFile = Join-Path $c.WhisperDir 'build-used.txt'  # the build that was actually found and installed
$have = if (Test-Path $buildFile) { (Get-Content $buildFile -Raw).Trim() } else { '' }

if ((Get-WhisperExe $c) -and $have -eq $want) {
    $used = if (Test-Path $usedFile) { (Get-Content $usedFile -Raw).Trim() } else { $have }
    Write-Host "Already installed ($used build)."
} else {
    $ok = $false
    if ($want -eq 'cuda') { $ok = Install-WhisperBuild 'cublas|cuda' 'cuda' }
    if (-not $ok -and $want -in 'cuda', 'vulkan') { $ok = Install-WhisperBuild 'vulkan' 'vulkan' }
    if (-not $ok) { $ok = Install-WhisperBuild '^whisper-(blas-)?bin-x64' 'cpu' }
    if (-not $ok) { throw 'No Windows build found on https://github.com/ggml-org/whisper.cpp/releases' }
    # Remember what was asked for (not what was found), so a fallback build is not downloaded again on every run.
    Set-Content $buildFile $want
}
Write-Host "Server program: $((Get-WhisperExe $c).FullName)"

# ---------------------------------------------------------------------------
# 2. Speech model
# ---------------------------------------------------------------------------
Write-Step "Speech model ($($c.SpeechModel))"
if (Test-Path $c.ModelFile) {
    Write-Host 'Already downloaded.'
} else {
    Write-Host 'Downloading (one time)...'
    Invoke-WebRequest "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-$($c.SpeechModel).bin" -OutFile "$($c.ModelFile).part" -UseBasicParsing
    Move-Item -Force "$($c.ModelFile).part" $c.ModelFile
}

# ---------------------------------------------------------------------------
# 3. Arabic translator (portable Ollama - no installer, nothing outside InstallDir)
# ---------------------------------------------------------------------------
if ($c.EnableArabic) {
    Write-Step "Arabic translator (Ollama + $($c.TranslationModel))"
    if (-not (Test-Path $c.OllamaExe)) {
        $rel = Invoke-RestMethod 'https://api.github.com/repos/ollama/ollama/releases/latest' -Headers @{ 'User-Agent' = 'casco-live-translate' }
        $asset = $rel.assets | Where-Object { $_.name -eq 'ollama-windows-amd64.zip' } | Select-Object -First 1
        if (-not $asset) { throw 'ollama-windows-amd64.zip not found in the latest Ollama release' }
        New-Item -ItemType Directory -Force $c.OllamaDir | Out-Null
        $zip = Join-Path $c.InstallDir $asset.name
        Write-Host "Downloading portable Ollama ($([math]::Round($asset.size / 1MB)) MB)..."
        Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
        Expand-Archive $zip -DestinationPath $c.OllamaDir -Force
        Remove-Item $zip
    } else {
        Write-Host 'Ollama already installed.'
    }

    New-Item -ItemType Directory -Force $c.OllamaModels | Out-Null
    $env:OLLAMA_MODELS = $c.OllamaModels
    $env:OLLAMA_HOST = "127.0.0.1:$($c.TranslationPort)"
    $serve = Start-Process $c.OllamaExe -ArgumentList 'serve' -WindowStyle Hidden -PassThru
    try {
        $ready = $false
        for ($i = 0; $i -lt 60 -and -not $ready; $i++) {
            try { Invoke-RestMethod "http://127.0.0.1:$($c.TranslationPort)/api/version" -TimeoutSec 2 | Out-Null; $ready = $true }
            catch { Start-Sleep 1 }
        }
        if (-not $ready) { throw "The translation server did not start within 60 seconds (port $($c.TranslationPort) may be in use by another program)." }
        Write-Host "Downloading the translation model $($c.TranslationModel) (one time)..."
        & $c.OllamaExe pull $c.TranslationModel
        if ($LASTEXITCODE -ne 0) { throw "Could not download $($c.TranslationModel). Check the name in config.psd1." }
    } finally {
        Stop-Process $serve -ErrorAction SilentlyContinue
    }
} else {
    Write-Step 'Arabic translator: off (EnableArabic = $false in config.psd1)'
}

# ---------------------------------------------------------------------------
Write-Step 'Done'
Write-Host 'Next steps:'
Write-Host '  1. Open the firewall once (PowerShell as administrator):   .\firewall.ps1'
Write-Host '  2. Start the servers:                                       .\start.ps1'
Write-Host '  3. Check they work:                                         .\test.ps1'
Write-Host '  4. Optional - start with Windows:                           .\autostart.ps1 -Enable'
