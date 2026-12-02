param(
    [string]$Environment = "dev",
    [string]$ImageTag,
    [switch]$SkipPush
)

$ErrorActionPreference = "Stop"

$config = Import-PowerShellDataFile ".\config\$Environment.psd1"

$acrName = $config.AcrName
$resourceGroup = $config.ResourceGroup
$frontendContainerAppName = $config.FrontendContainerAppName
$acrLoginServer = "$acrName.azurecr.io"

if ($ImageTag) {
    $tag = $ImageTag
}
else {
    $dirty = git status --porcelain
    $commit = (git rev-parse --short HEAD).Trim()

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to determine the current Git commit."
    }

    if ($dirty) {
        $tag = "$commit-dirty"
    }
    else {
        $tag = $commit
    }
}

$image = "$acrLoginServer/frontend:$tag"

Write-Host "========================================"
Write-Host "Deploy Frontend to Container Apps Express"
Write-Host "========================================"
Write-Host "Image: $image"
Write-Host ""

docker image inspect $image *> $null

if ($LASTEXITCODE -ne 0) {
    throw @"
The Frontend image was not found in the local Docker image store:

$image

Build it first:

.\scripts\build-frontend-acae.ps1 -Environment $Environment
"@
}

if (-not $SkipPush) {
    Write-Host "Logging in to ACR..."

    az acr login `
        --name $acrName

    if ($LASTEXITCODE -ne 0) {
        throw "ACR login failed."
    }

    Write-Host "Pushing image..."

    docker push $image

    if ($LASTEXITCODE -ne 0) {
        throw "Docker push failed."
    }
}
else {
    Write-Host "Skipping ACR login and image push."
}

Write-Host "Deploying Frontend image to Azure Container Apps..."

az containerapp update `
    --name $frontendContainerAppName `
    --resource-group $resourceGroup `
    --image $image `
    --output none

if ($LASTEXITCODE -ne 0) {
    throw "Frontend Container App image update failed."
}

Write-Host ""
Write-Host "Deployment completed."
Write-Host "Image: $image"

az containerapp show `
    --name $frontendContainerAppName `
    --resource-group $resourceGroup `
    --query "{fqdn:properties.configuration.ingress.fqdn,image:properties.template.containers[0].image}" `
    --output table
