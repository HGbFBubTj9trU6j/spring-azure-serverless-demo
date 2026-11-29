param(
    [string]$Environment = "dev",
    [string]$ImageTag,
    [switch]$SkipPush
)

$ErrorActionPreference = "Stop"

$config = Import-PowerShellDataFile ".\config\$Environment.psd1"

$location = $config.Location
$acrName = $config.AcrName
$resourceGroup = $config.ResourceGroup
$frontendContainerAppName = $config.FrontendContainerAppName
$backendContainerAppName = $config.ContainerAppName
$containerAppsEnvironmentName = $config.ContainerAppsEnvironmentName
$identityName = $config.IdentityName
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
$containerImage = "frontend:$tag"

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

$environmentId = az containerapp env show `
    --name $containerAppsEnvironmentName `
    --resource-group $resourceGroup `
    --query id `
    --output tsv

if ($LASTEXITCODE -ne 0) {
    throw "Failed to resolve the Container Apps Environment."
}

$identityId = az identity show `
    --name $identityName `
    --resource-group $resourceGroup `
    --query id `
    --output tsv

if ($LASTEXITCODE -ne 0) {
    throw "Failed to resolve the managed identity."
}

$backendFqdn = az containerapp show `
 --name $backendContainerAppName `
 --resource-group $resourceGroup `
 --query properties.configuration.ingress.fqdn `
 --output tsv

if ($LASTEXITCODE -ne 0) {
    throw "Failed to resolve the Backend Container App FQDN."
}

$backendFqdn = $backendFqdn.Trim()

if ([string]::IsNullOrWhiteSpace($backendFqdn)) {
    throw "Backend Container App FQDN is empty."
}

$backendUrl = "https://$backendFqdn"

Write-Host "Backend URL: $backendUrl"
Write-Host ""


Write-Host "Deploying Frontend Container App..."

az deployment group create `
    --name frontend-acae `
    --resource-group $resourceGroup `
    --template-file .\infra\modules\frontend-container-app.bicep `
    --parameters `
        location=$location `
        containerAppName=$frontendContainerAppName `
        containerAppsEnvironmentId=$environmentId `
        containerRegistryLoginServer=$acrLoginServer `
        containerImage=$containerImage `
        identityId=$identityId `
        backendUrl=$backendUrl

if ($LASTEXITCODE -ne 0) {
    throw "Frontend Container App deployment failed."
}

Write-Host ""
Write-Host "Deployment completed."
Write-Host "Image: $image"

az containerapp show `
    --name $frontendContainerAppName `
    --resource-group $resourceGroup `
    --query "{fqdn:properties.configuration.ingress.fqdn,image:properties.template.containers[0].image}" `
    --output table
