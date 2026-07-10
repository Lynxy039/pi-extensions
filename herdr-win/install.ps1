# install.ps1 — manual herdr integration installer for pi on Windows
# usage: powershell -ExecutionPolicy Bypass -File .\install.ps1
$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcFile   = Join-Path $scriptDir "herdr-agent-state.ts"
$destDir   = Join-Path $env:USERPROFILE ".pi\agent\extensions"
$destFile  = Join-Path $destDir "herdr-agent-state.ts"

if (-not (Test-Path $srcFile)) {
    Write-Error "herdr-agent-state.ts not found next to install.ps1 ($scriptDir)"
}

Write-Host "==> Installing herdr-win manual pi integration"
Write-Host "    source : $srcFile"
Write-Host "    target : $destFile"

# create extensions dir if missing
if (-not (Test-Path $destDir)) {
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    Write-Host "==> Created $destDir"
}

# copy with overwrite
Copy-Item -Path $srcFile -Destination $destFile -Force
Write-Host "==> Installed herdr-agent-state.ts"

# verify
if (Test-Path $destFile) {
    $size = (Get-Item $destFile).Length
    Write-Host "    size  : $size bytes"
} else {
    Write-Error "Install verification failed"
}

# environment check
Write-Host ""
Write-Host "==> Environment check"

$herdr = Get-Command herdr -ErrorAction SilentlyContinue
if ($herdr) {
    Write-Host "    herdr : $($herdr.Source) ($((Get-Item $herdr.Source).VersionInfo.FileVersion))"
} else {
    Write-Warning "    herdr : NOT FOUND in PATH. Install from https://herdr.dev first."
}

$piCmd = Get-Command pi.cmd -ErrorAction SilentlyContinue
$piSh  = Get-Command pi -ErrorAction SilentlyContinue
if ($piCmd) {
    Write-Host "    pi    : $($piCmd.Source)"
} elseif ($piSh) {
    Write-Warning "    pi    : only the bash wrapper is on PATH ($($piSh.Source)). Use 'pi.cmd' when launching from herdr, not 'pi'."
} else {
    Write-Warning "    pi    : NOT FOUND in PATH. Install pi from https://github.com/earendil-works/pi first."
}

Write-Host ""
Write-Host "==> Next steps"
Write-Host "  1. Start pi through herdr (NOT in a regular shell):"
Write-Host "       herdr agent start pi -- pi.cmd"
Write-Host "  2. In the spawned pi session, run /reload to load the extension"
Write-Host "  3. Verify: herdr agent list  (the pane should show name='pi')"
Write-Host ""
Write-Host "Done."
