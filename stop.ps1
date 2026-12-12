# CASCO Live Translate - stop the servers started by start.ps1
#   powershell -ExecutionPolicy Bypass -File .\stop.ps1
. (Join-Path $PSScriptRoot 'scripts\common.ps1')
$c = Get-Config
$root = [IO.Path]::GetFullPath($c.InstallDir).TrimEnd('\') + '\'

# Only processes started from this install folder are stopped (never another copy of Ollama).
$procs = Get-Process whisper-server, ollama, 'ollama app', ollama_llama_server -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) }

if ($procs) {
    $procs | ForEach-Object { Write-Host "Stopping $($_.Name) (PID $($_.Id))" }
    $procs | Stop-Process -Force
    Write-Host 'Stopped.' -ForegroundColor Green
} else {
    Write-Host 'Nothing to stop - the servers are not running.'
}
