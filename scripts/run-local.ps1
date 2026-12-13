$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot

Write-Host "Checking Docker Compose..." -ForegroundColor Cyan
docker compose version | Out-Null

Write-Host "Building and starting ShopSphere services..." -ForegroundColor Cyan
docker compose up --build -d

function Wait-Endpoint([string]$Url, [string]$Name) {
    for ($i = 1; $i -le 40; $i++) {
        try {
            $result = Invoke-RestMethod -Uri $Url -TimeoutSec 3
            Write-Host "$Name is ready." -ForegroundColor Green
            return $result
        } catch { Start-Sleep -Seconds 2 }
    }
    docker compose ps
    throw "$Name did not become ready. Check logs with: docker compose logs"
}

$null = Wait-Endpoint "http://localhost:8001/health" "Catalog API"
$null = Wait-Endpoint "http://localhost:8002/health" "Orders API"

Write-Host ""; Write-Host "Catalog products:" -ForegroundColor Cyan
$products = Invoke-RestMethod -Uri "http://localhost:8001/products"
$products.items | Format-Table id, name, price, stock -AutoSize

Write-Host ""; Write-Host "Creating a demo order..." -ForegroundColor Cyan
$body = @{ customer_id = "demo-user"; product_id = "SKU-1001"; quantity = 2 } | ConvertTo-Json
$order = Invoke-RestMethod -Uri "http://localhost:8002/orders" -Method Post -ContentType "application/json" -Body $body
Write-Host "Order created:" -ForegroundColor Green
$order | Format-List

Write-Host "ShopSphere is running:"
Write-Host "  Catalog: http://localhost:8001/products"
Write-Host "  Orders:  http://localhost:8002/docs"
Write-Host "  Catalog Swagger: http://localhost:8001/docs"
Write-Host "To stop the services, run: .\scripts\stop-local.ps1"