param(
    [string]$Environment = "dev"
)

$ErrorActionPreference = "Stop"

$config = Import-PowerShellDataFile ".\config\$Environment.psd1"

$resourceGroup = $config.ResourceGroup
$backendContainerAppName = $config.ContainerAppName
$frontendContainerAppName = $config.FrontendContainerAppName
$githubActionsIdentityName = $config.GithubActionsIdentityName

Write-Host "========================================"
Write-Host "Set Up GitHub Actions"
Write-Host "========================================"
Write-Host "GitHub Actions identity: $githubActionsIdentityName"
Write-Host "Backend Container App: $backendContainerAppName"
Write-Host "Frontend Container App: $frontendContainerAppName"
Write-Host ""

az deployment group create `
    --name github-actions-backend-container-app-role `
    --resource-group $resourceGroup `
    --template-file .\infra\modules\github-actions-container-app-role.bicep `
    --parameters `
    containerAppName=$backendContainerAppName `
    githubActionsIdentityName=$githubActionsIdentityName `
    --output none

if ($LASTEXITCODE -ne 0) {
    throw "GitHub Actions Container Apps Contributor role assignment failed."
}

az deployment group create `
  --name github-actions-frontend-container-app-role `
  --resource-group $resourceGroup `
  --template-file .\infra\modules\github-actions-container-app-role.bicep `
  --parameters `
  containerAppName=$frontendContainerAppName `
  githubActionsIdentityName=$githubActionsIdentityName `
  --output none

if ($LASTEXITCODE -ne 0) {
    throw "GitHub Actions Frontend Container Apps Contributor role assignment failed."
}

Write-Host "GitHub Actions setup completed."
