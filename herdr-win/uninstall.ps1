# uninstall.ps1 — remove manual herdr integration from pi
# usage: powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
$ErrorActionPreference = "Stop"

$destDir  = Join-Path $env:USERPROFILE ".pi\agent\extensions"
$destFile = Join-Path $destDir "herdr-agent-state.ts"

Write-Host "==> Removing herdr-win manual pi integration"

if (Test-Path $destFile) {
    Remove-Item -Path $destFile -Force
    Write-Host "==> Removed $destFile"
} else {
    Write-Host "    nothing to remove (file not found)"
}

# check for stale backups the user might want to clean too
Get-ChildItem -Path $destDir -Filter "herdr-agent-state.*.bak" -ErrorAction SilentlyContinue |
    ForEach-Object {
        Write-Host "    leftover backup: $($_.FullName)  (delete manually if you want)"
    }

Write-Host ""
Write-Host "Done. Run /reload in any open pi session to unload the extension."
