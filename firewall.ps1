# CASCO Live Translate - open (or close) the server ports for your home/office network
# Run in PowerShell AS ADMINISTRATOR:
#   powershell -ExecutionPolicy Bypass -File .\firewall.ps1           # open
#   powershell -ExecutionPolicy Bypass -File .\firewall.ps1 -Remove   # close
# The rules apply to Private networks only, never to public Wi-Fi, and only to devices on
# the same local subnet (not to VPN or routed addresses).
param([switch]$Remove)
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config
if (-not (Test-IsAdmin)) { throw 'Run this script in PowerShell as administrator.' }

$rules = @(
    @{ Name = 'CASCO Live Translate - speech'; Port = $c.SpeechPort },
    @{ Name = 'CASCO Live Translate - translation'; Port = $c.TranslationPort }
)

foreach ($r in $rules) {
    Get-NetFirewallRule -DisplayName $r.Name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    if ($Remove) { Write-Host "Removed: $($r.Name)"; continue }
    if ($r.Port -eq $c.TranslationPort -and -not $c.EnableArabic) { continue }
    New-NetFirewallRule -DisplayName $r.Name -Direction Inbound -Protocol TCP -LocalPort $r.Port -Profile Private -RemoteAddress LocalSubnet -Action Allow | Out-Null
    Write-Host "Opened TCP $($r.Port) on Private networks, local subnet only: $($r.Name)" -ForegroundColor Green
}

if (-not $Remove) {
    $public = Get-NetConnectionProfile | Where-Object { $_.NetworkCategory -eq 'Public' }
    if ($public) {
        Write-Host ''
        Write-Host "Note: '$($public[0].Name)' is set to Public, so other devices cannot reach the servers on it." -ForegroundColor Yellow
        Write-Host '      If this is your own network, switch it to Private in Windows Settings > Network.'
    }
}
