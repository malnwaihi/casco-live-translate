# Shared helpers for CASCO Live Translate. Dot-sourced by the scripts in the repo root.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$RepoRoot = Split-Path $PSScriptRoot -Parent

function Get-Config {
    $file = Join-Path $RepoRoot 'config.psd1'
    if (-not (Test-Path $file)) { throw "config.psd1 not found in $RepoRoot" }
    $c = Import-PowerShellDataFile $file

    $defaults = @{
        SpeechModel = 'small'; Gpu = 'auto'; SpeechPort = 8178; Threads = 0
        EnableArabic = $true; TranslationModel = 'qwen2.5:3b'; TranslationPort = 11434; InstallDir = ''
    }
    foreach ($k in $defaults.Keys) { if (-not $c.ContainsKey($k)) { $c[$k] = $defaults[$k] } }

    if ($c.SpeechModel -notin 'tiny', 'base', 'small', 'medium') { throw "config.psd1: SpeechModel must be tiny, base, small or medium (found '$($c.SpeechModel)')" }
    if ($c.Gpu -notin 'auto', 'cpu') { throw "config.psd1: Gpu must be auto or cpu (found '$($c.Gpu)')" }
    foreach ($p in 'SpeechPort', 'TranslationPort') {
        if (-not ($c[$p] -is [int]) -or $c[$p] -lt 1 -or $c[$p] -gt 65535) { throw "config.psd1: $p must be a number between 1 and 65535" }
    }
    if ($c.SpeechPort -eq $c.TranslationPort) { throw 'config.psd1: SpeechPort and TranslationPort must be different' }

    if ([string]::IsNullOrWhiteSpace($c.InstallDir)) { $c.InstallDir = Join-Path $RepoRoot 'runtime' }
    $c.WhisperDir   = Join-Path $c.InstallDir 'whisper'
    $c.ModelsDir    = Join-Path $c.InstallDir 'models'
    $c.OllamaDir    = Join-Path $c.InstallDir 'ollama'
    $c.OllamaModels = Join-Path $c.InstallDir 'ollama-models'
    $c.ModelFile    = Join-Path $c.ModelsDir "ggml-$($c.SpeechModel).bin"
    $c.OllamaExe    = Join-Path $c.OllamaDir 'ollama.exe'
    if ($c.Threads -le 0) { $c.Threads = [Math]::Max(2, [Math]::Min(8, [Environment]::ProcessorCount - 1)) }
    return $c
}

function Get-WhisperExe($c) {
    Get-ChildItem $c.WhisperDir -Recurse -Filter whisper-server.exe -ErrorAction SilentlyContinue | Select-Object -First 1
}

function Get-LanIp {
    $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.PrefixOrigin -ne 'WellKnown' } |
        Sort-Object { if ($_.IPAddress -like '192.168.*') { 0 } elseif ($_.IPAddress -like '10.*') { 1 } else { 2 } } |
        Select-Object -First 1
    if ($ip) { return $ip.IPAddress } else { return '<this-PC-IP>' }
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Step($text) { Write-Host ''; Write-Host "==> $text" -ForegroundColor Cyan }
