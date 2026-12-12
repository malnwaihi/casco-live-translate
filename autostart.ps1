# CASCO Live Translate - start the servers automatically when you sign in to Windows
#   powershell -ExecutionPolicy Bypass -File .\autostart.ps1 -Enable
#   powershell -ExecutionPolicy Bypass -File .\autostart.ps1 -Disable
param([switch]$Enable, [switch]$Disable)
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$null = Get-Config   # validates config.psd1

$link = Join-Path ([Environment]::GetFolderPath('Startup')) 'casco-live-translate.cmd'
$start = Join-Path $RepoRoot 'start.ps1'

if ($Enable -eq $Disable) { throw 'Use exactly one of -Enable or -Disable.' }

if ($Enable) {
    "@powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$start`" -Hidden" |
        Set-Content -Encoding ASCII $link
    Write-Host "Autostart on. The servers will start when you sign in to Windows." -ForegroundColor Green
} else {
    if (Test-Path $link) { Remove-Item $link; Write-Host 'Autostart off.' -ForegroundColor Green }
    else { Write-Host 'Autostart was not on.' }
}
