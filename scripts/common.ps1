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
    foreach ($k in @($c.Keys)) {
        if ($k -notin $defaults.Keys) { throw "config.psd1: unknown setting '$k'. Valid settings: $((@($defaults.Keys) | Sort-Object) -join ', ')" }
    }
    foreach ($k in $defaults.Keys) { if (-not $c.ContainsKey($k)) { $c[$k] = $defaults[$k] } }

    foreach ($s in 'SpeechModel', 'Gpu', 'TranslationModel') {
        if ($c[$s] -isnot [string] -or [string]::IsNullOrWhiteSpace($c[$s])) { throw "config.psd1: $s must be text in quotes, for example '$($defaults[$s])'" }
    }
    $c.SpeechModel = $c.SpeechModel.Trim().ToLowerInvariant()
    $c.Gpu = $c.Gpu.Trim().ToLowerInvariant()
    $c.TranslationModel = $c.TranslationModel.Trim()
    if ($c.SpeechModel -notin 'tiny', 'base', 'small', 'medium') { throw "config.psd1: SpeechModel must be tiny, base, small or medium (found '$($c.SpeechModel)')" }
    if ($c.Gpu -notin 'auto', 'cpu') { throw "config.psd1: Gpu must be auto or cpu (found '$($c.Gpu)')" }
    if ($c.TranslationModel -notmatch '^[A-Za-z0-9._:/-]+$') { throw "config.psd1: TranslationModel '$($c.TranslationModel)' is not a valid model name, for example 'qwen2.5:3b'" }
    if ($c.EnableArabic -isnot [bool]) { throw 'config.psd1: EnableArabic must be $true or $false (without quotes)' }
    if ($c.Threads -isnot [int] -or $c.Threads -lt 0) { throw 'config.psd1: Threads must be a whole number, 0 or more (0 = automatic)' }
    foreach ($p in 'SpeechPort', 'TranslationPort') {
        if (-not ($c[$p] -is [int]) -or $c[$p] -lt 1 -or $c[$p] -gt 65535) { throw "config.psd1: $p must be a number between 1 and 65535" }
    }
    if ($c.SpeechPort -eq $c.TranslationPort) { throw 'config.psd1: SpeechPort and TranslationPort must be different' }
    if ($c.InstallDir -isnot [string]) { throw "config.psd1: InstallDir must be text in quotes, for example 'D:\AI\casco-runtime'" }

    # InstallDir -> one absolute path, so every script means the same folder whatever the current directory is
    $dir = $c.InstallDir.Trim()
    if ($dir -eq '') { $dir = Join-Path $RepoRoot 'runtime' }
    elseif (-not [IO.Path]::IsPathRooted($dir)) { $dir = Join-Path $RepoRoot $dir }
    $dir = [IO.Path]::GetFullPath($dir)
    if ($dir -eq [IO.Path]::GetPathRoot($dir)) { throw "config.psd1: InstallDir cannot be a whole drive ($dir). Use a folder just for this project, for example '$($dir)casco-runtime'" }
    $dir = $dir.TrimEnd('\')
    $repo = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\')
    if ($repo -eq $dir -or $repo.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase)) { throw "config.psd1: InstallDir ($dir) cannot be this project folder or a folder that contains it" }
    $c.InstallDir = $dir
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
    # Prefer the adapter Windows uses to reach the network (lowest-cost default route), so the
    # address of a VirtualBox, WSL, Docker or VPN adapter is not shown to the user by mistake.
    $metric = @{}
    Get-NetIPInterface -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $metric[[int]$_.InterfaceIndex] = [int]$_.InterfaceMetric }
    $virtual = 'virtual|vpn|tap-|tun|wireguard|vmware|hyper-v|vbox|tailscale|zerotier|fortinet|anyconnect|loopback'
    $routes = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue) |
        Sort-Object { [int]$_.RouteMetric + [int]$metric[[int]$_.InterfaceIndex] }
    foreach ($r in $routes) {
        $nic = Get-NetAdapter -InterfaceIndex $r.InterfaceIndex -ErrorAction SilentlyContinue
        if ($nic -and $nic.InterfaceDescription -match $virtual) { continue }
        $found = Get-NetIPAddress -InterfaceIndex $r.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1
        if ($found) { return $found.IPAddress }
    }

    # No usable default route: guess from the addresses.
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

$script:InstallMarker = '.casco-live-translate'

# install.ps1 only uses a folder that is new, empty, or already made by this project.
function Assert-InstallDirSafe($c) {
    if (-not (Test-Path $c.InstallDir)) { return }
    if (Test-Path (Join-Path $c.InstallDir $script:InstallMarker)) { return }
    if (Get-ChildItem $c.InstallDir -Force | Select-Object -First 1) {
        throw "InstallDir ($($c.InstallDir)) already contains files that were not put there by this project. Set InstallDir in config.psd1 to a new or empty folder."
    }
}

# uninstall.ps1 removes only what install.ps1 creates. Anything else in InstallDir is kept.
function Remove-CascoInstall($c) {
    if (-not (Test-Path $c.InstallDir)) { return }
    if (-not (Test-Path (Join-Path $c.InstallDir $script:InstallMarker))) {
        throw "Not deleting $($c.InstallDir): it was not created by install.ps1 (marker file missing). Delete it by hand if you are sure."
    }
    foreach ($d in $c.WhisperDir, "$($c.WhisperDir).new", $c.ModelsDir, $c.OllamaDir, $c.OllamaModels) {
        if (Test-Path $d) {
            try { Remove-Item -Recurse -Force $d } catch { throw "Could not delete $d ($($_.Exception.Message)). Run .\stop.ps1, close programs using it, then run this again." }
            Write-Host "Deleted $d" -ForegroundColor Green
        }
    }
    Get-ChildItem $c.InstallDir -File -Force |
        Where-Object { $_.Name -eq $script:InstallMarker -or $_.Name -eq 'ollama-windows-amd64.zip' -or $_.Name -like 'whisper-*.zip' } |
        Remove-Item -Force
    if (Get-ChildItem $c.InstallDir -Force | Select-Object -First 1) {
        Write-Host "Kept $($c.InstallDir): it still contains files that are not part of this project." -ForegroundColor Yellow
    } else {
        Remove-Item $c.InstallDir
        Write-Host "Deleted $($c.InstallDir)" -ForegroundColor Green
    }
}
