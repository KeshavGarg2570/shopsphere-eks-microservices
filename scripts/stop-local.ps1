$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot
docker compose down
Write-Host "ShopSphere containers stopped." -ForegroundColor Green