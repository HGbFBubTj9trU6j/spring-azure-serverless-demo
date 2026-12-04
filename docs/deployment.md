# Deployment

This document describes the current deployment model for `spring-azure-serverless-demo`. The current architecture deploys both the Spring Boot backend and React/Vite frontend as OCI images to Azure Container Apps.

## Deployment Overview

```text
Verify prerequisites and Azure context
  -> Provision shared Azure infrastructure
  -> Deploy and verify Azure SQL
  -> Configure Microsoft Entra ID
  -> Build backend OCI -> ACR -> Backend Container App
  -> Build frontend OCI -> ACR -> Frontend Container App
  -> Configure GitHub Actions resource-scoped RBAC
  -> Verify authentication, authorization, and Fortune Management
  -> Run backend/frontend OCI Security Scan
```

Environment-specific non-secret values are loaded from `config/dev.psd1`.

## Prerequisites

- Azure CLI and Bicep CLI
- Azure Container Apps CLI extension
- Java 21 and Maven Wrapper
- Node.js 24 and npm
- Docker-compatible container runtime
- Cloud Native Buildpacks `pack` CLI
- PowerShell and Git
- sqlcmd
- Syft and Grype for local security work

Verify the container runtime before a local Buildpacks build:

```powershell
docker info
```

## Configuration

`config/dev.psd1` contains environment-specific non-secret resource names including ACR, the Container Apps environment, backend and frontend Container Apps, Azure SQL, managed identities, security-report storage, and digest-pinned builder images.

Frontend MSAL values are build-time configuration:

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

The backend tenant configuration still uses `ENTRA_TENANT_ID` where required. The frontend backend destination is runtime configuration through `BACKEND_URL`. `SWA_DEPLOYMENT_TOKEN` is no longer required.

## Step 1: Preview Infrastructure Changes

```powershell
.\scripts\whatif-infra.ps1
```

Review Create, Modify, Delete, NoChange, and Ignore results before applying infrastructure changes. Azure-managed properties can appear as modifications even when Bicep-managed configuration has not changed.

## Step 2: Deploy Shared Infrastructure

```powershell
.\scripts\deploy-infra.ps1
```

Shared infrastructure includes ACR, the Container Apps environment, managed identities, Azure SQL infrastructure, security-report storage, and reusable role assignments. Application Container Apps are reconciled by their dedicated deployment paths.

## Step 3: Deploy and Verify the Database

```powershell
.\scripts\deploy-database.ps1
.\scripts\verify-database.ps1
```

The database deployment creates or updates the Fortune schema, seed data, managed-identity principal, and required permissions. See `docs/step04-data-access.md` for the data-access design.

## Step 4: Configure Microsoft Entra ID

The React SPA and backend API use separate App Registrations. The identity deployment configures:

- backend API Application ID URI
- `access_as_user` delegated scope
- `Fortune.Admin` app role
- backend API Service Principal
- React SPA redirect URIs
- delegated SPA permission to the backend API

Use the deployed frontend Container App origin as the production SPA redirect origin. See `docs/authentication-setup.md` for the complete identity sequence.

## Step 5: Build and Deploy the Backend

Build:

```powershell
.\scripts\build-backend.ps1
```

Deploy:

```powershell
.\scripts\deploy-backend.ps1
```

The backend is built with Cloud Native Buildpacks, stored as an OCI image, pushed to ACR, and deployed to the backend Azure Container App. The deployed backend uses a User Assigned Managed Identity for Azure SQL.

Verify the deployed image rather than relying only on an HTTP response from an old revision:

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1
az containerapp show `
  --name $config.ContainerAppName `
  --resource-group $config.ResourceGroup `
  --query properties.template.containers[0].image `
  --output tsv
```

## Step 6: Build and Deploy the Frontend

Build:

```powershell
.\scripts\build-frontend.ps1
```

The build uses Cloud Native Buildpacks and passes Vite/MSAL configuration at build time. `VITE_API_BASE_URL` is intentionally empty for the deployed build because browser traffic uses same-origin `/api`.

Deploy:

```powershell
.\scripts\deploy-frontend.ps1
```

The deployment pushes `<acr>.azurecr.io/frontend:<tag>` to ACR and updates the frontend Azure Container App. NGINX receives `BACKEND_URL` at runtime and serves static content while proxying `/api/*` to the backend.

Verify the frontend Container App FQDN and active image with `az containerapp show`, then validate `/version.json` and the application UI.

## Step 7: Configure GitHub Actions Azure Access

```powershell
.\scripts\setup-github-actions.ps1
```

GitHub Actions authenticates with Azure OIDC. Its managed identity receives resource-scoped access for ACR and both Container Apps. Backend and frontend Container Apps each have their own Container Apps Contributor role assignment. The CI/CD identity does not receive Azure SQL permissions.

Current CI/CD GitHub secrets are:

```text
AZURE_CLIENT_ID
AZURE_SUBSCRIPTION_ID
AZURE_TENANT_ID
VITE_API_SCOPE
VITE_ENTRA_CLIENT_ID
VITE_ENTRA_TENANT_ID
```

## Step 8: Verify the Deployed Application

Use the frontend Container App as the user entry point. Verify:

- React application loads
- Microsoft Entra ID sign-in succeeds
- normal protected Fortune retrieval succeeds
- `Fortune.Admin` controls administrative operations
- Fortune list/create/delete succeeds for an authorized user
- `/api` traffic is routed through the frontend origin
- expected build version is served

Direct backend GET/POST/DELETE checks are deployed-backend feature verification. They are not, by themselves, the application E2E scenario.

## CI/CD Deployment

`.github/workflows/cicd.yml` runs separate backend and frontend jobs. Both use the workflow Git commit SHA as the OCI image tag:

```text
backend:<github.sha>
frontend:<github.sha>
```

`azure/login@v3` is used for Azure OIDC sign-in. Workflow-only changes under `.github/**` are excluded from automatic application builds by the current path filter and can be validated with `workflow_dispatch`.

## Security Scan

`.github/workflows/security-scan.yml` is separate from CI/CD and scans existing ACR artifacts without rebuilding them. Its matrix covers `backend` and `frontend`. Syft generates SBOMs, Grype performs vulnerability evaluation, and detailed reports are stored in private Azure Blob Storage.

## Component-only Redeployment

### Frontend only

```powershell
.\scripts\build-frontend.ps1
.\scripts\deploy-frontend.ps1
```

Backend and database deployment are not required if their configuration is unchanged.

### Backend only

```powershell
.\scripts\build-backend.ps1
.\scripts\deploy-backend.ps1
```

### Database only

```powershell
.\scripts\deploy-database.ps1
.\scripts\verify-database.ps1
```

## Secret Handling

Never commit access tokens, refresh tokens, Azure credentials, SQL credentials, private certificates, or keys. The React SPA is a public client and must not receive a client secret. Current Azure CI/CD authentication uses OIDC instead of a stored Azure client secret.

Use approved secret-storage locations such as GitHub Actions secrets, Azure Key Vault, or local user environment variables where appropriate.

## Related Documentation

- `docs/architecture.md`
- `docs/authentication.md`
- `docs/authentication-setup.md`
- `docs/troubleshooting.md`
- `docs/step08-frontend-containerization.md`
