# CASCO Live Translate - remove everything this project installed
#   powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
# Run as administrator to also remove the firewall rules.
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config

& (Join-Path $RepoRoot 'stop.ps1')
& (Join-Path $RepoRoot 'autostart.ps1') -Disable

if (Test-IsAdmin) { & (Join-Path $RepoRoot 'firewall.ps1') -Remove }
else { Write-Host 'Firewall rules kept: run  .\firewall.ps1 -Remove  as administrator to remove them.' -ForegroundColor Yellow }

if (Test-Path $c.InstallDir) {
    if (-not (Test-Path (Join-Path $c.InstallDir '.casco-live-translate'))) {
        throw "Not deleting $($c.InstallDir): it was not created by install.ps1 (marker file missing). Delete it by hand if you are sure."
    }
    Start-Sleep 2
    Remove-Item -Recurse -Force $c.InstallDir
    Write-Host "Deleted $($c.InstallDir)" -ForegroundColor Green
}
Write-Host 'Uninstalled. You can now delete this folder.'
