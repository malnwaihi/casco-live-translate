# CASCO Live Translate - start the servers automatically when you sign in to Windows
#   powershell -ExecutionPolicy Bypass -File .\autostart.ps1 -Enable
#   powershell -ExecutionPolicy Bypass -File .\autostart.ps1 -Disable
# -RunKey and -StartupDir only exist so the script can be tested; leave them out.
param(
    [switch]$Enable, [switch]$Disable,
    [string]$RunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    [string]$StartupDir = [Environment]::GetFolderPath('Startup')
)
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$null = Get-Config   # validates config.psd1

if ($Enable -eq $Disable) { throw 'Use exactly one of -Enable or -Disable.' }

# The command is stored as a registry value, which keeps the path as Unicode, so a folder with
# Arabic or other non-English letters works. (A .cmd file or a WScript shortcut turns such
# letters into '?'.) Earlier versions wrote a .cmd file to the Startup folder; it is removed here.
$name = 'CASCO Live Translate'
$oldCmd = Join-Path $StartupDir 'casco-live-translate.cmd'
$start = Join-Path $RepoRoot 'start.ps1'
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

if ($Enable) {
    if (-not (Test-Path $RunKey)) { New-Item -Path $RunKey -Force | Out-Null }
    $command = "`"$psExe`" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$start`" -Hidden"
    New-ItemProperty -Path $RunKey -Name $name -Value $command -PropertyType String -Force | Out-Null
    if (Test-Path $oldCmd) { Remove-Item $oldCmd }
    Write-Host 'Autostart on. The servers will start when you sign in to Windows.' -ForegroundColor Green
} else {
    $found = $false
    if ((Test-Path $RunKey) -and (Get-ItemProperty -Path $RunKey -Name $name -ErrorAction SilentlyContinue)) {
        Remove-ItemProperty -Path $RunKey -Name $name
        $found = $true
    }
    if (Test-Path $oldCmd) { Remove-Item $oldCmd; $found = $true }
    if ($found) { Write-Host 'Autostart off.' -ForegroundColor Green }
    else { Write-Host 'Autostart was not on.' }
}
