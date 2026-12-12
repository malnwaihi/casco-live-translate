# CASCO Live Translate - remove everything this project installed
#   powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
# Run as administrator to also remove the firewall rules.
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config

& (Join-Path $RepoRoot 'stop.ps1')
& (Join-Path $RepoRoot 'autostart.ps1') -Disable

if (Test-IsAdmin) { & (Join-Path $RepoRoot 'firewall.ps1') -Remove }
else { Write-Host 'Firewall rules kept: run  .\firewall.ps1 -Remove  as administrator to remove them.' -ForegroundColor Yellow }

Start-Sleep 2
Remove-CascoInstall $c   # removes only what install.ps1 created, never other files in InstallDir
Write-Host 'Uninstalled. You can now delete this folder.'
