param(
    [string]$Environment = "dev",
    [string]$BuildVersion
)

$ErrorActionPreference = "Stop"

$configPath = ".\config\$Environment.psd1"

if (-not (Test-Path $configPath)) {
    throw "Configuration file was not found: $configPath"
}

$config = Import-PowerShellDataFile $configPath

$acrName = $config.AcrName
$frontendBuilderImage = $config.FrontendBuilderImage
$acrLoginServer = "$acrName.azurecr.io"

if ([string]::IsNullOrWhiteSpace($frontendBuilderImage)) {
    throw "FrontendBuilderImage is not configured in $configPath."
}

if ($BuildVersion) {
    $buildVersionValue = $BuildVersion
}
else {
    $commit = (git rev-parse --short HEAD).Trim()

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to determine the current Git commit."
    }

    $dirty = git status --porcelain

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to determine the Git working tree status."
    }

    if ($dirty) {
        $buildVersionValue = "$commit-dirty"
    }
    else {
        $buildVersionValue = $commit
    }
}

$image = "$acrLoginServer/frontend:$buildVersionValue"
$versionFile = ".\frontend\public\version.json"

Write-Host "========================================"
Write-Host "Build Frontend OCI Image"
Write-Host "========================================"
Write-Host "Image: $image"
Write-Host "Builder: $frontendBuilderImage"
Write-Host "Build version: $buildVersionValue"
Write-Host ""

@{
    version = $buildVersionValue
} |
        ConvertTo-Json |
        Set-Content $versionFile -Encoding utf8

Push-Location .\frontend

try {
    & pack build $image `
    --builder $frontendBuilderImage `
    --env "VITE_API_BASE_URL=" `
    --env "VITE_BUILD_VERSION=$buildVersionValue" `
    --env "VITE_ENTRA_TENANT_ID=$env:VITE_ENTRA_TENANT_ID" `
    --env "VITE_ENTRA_CLIENT_ID=$env:VITE_ENTRA_CLIENT_ID" `
    --env "VITE_API_SCOPE=$env:VITE_API_SCOPE"

    if ($LASTEXITCODE -ne 0) {
        throw "Frontend OCI image build failed."
    }
}
finally {
    Pop-Location

    Remove-Item $versionFile -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "Build completed."
Write-Host "Image: $image"
Write-Host "API access: same-origin /api via NGINX"
Write-Host "Build version: $buildVersionValue"
