# Architecture

This document describes the current architecture of `spring-azure-serverless-demo`. Roadmap-specific implementation history is documented separately under `docs/stepNN-*.md`.

## Architecture Overview

```text
Browser
  | HTTPS
  v
Frontend Azure Container App
  |
  | NGINX
  |-- /      -> React + Vite static content
  `-- /api/* -> Backend Azure Container App
                    |
                    | Spring Boot / Spring Security
                    |-- JWT validation
                    |-- access_as_user
                    `-- Fortune.Admin
                    |
                    | User Assigned Managed Identity
                    v
              Azure SQL Database
                    |
                    `-- dbo.fortunes
```

The frontend and backend are both packaged as OCI images with Cloud Native Buildpacks, stored in Azure Container Registry, and deployed to Azure Container Apps. Step 8 replaced the Azure Static Web Apps frontend deployment path with a Container Apps deployment path.

## Frontend

The frontend uses React, Vite, and TypeScript. Cloud Native Buildpacks builds the frontend OCI image, and NGINX serves the generated Vite assets on port `8080`.

NGINX also proxies same-origin `/api/*` requests to the backend by using the runtime `BACKEND_URL` environment variable. The deployed backend hostname is not embedded in browser JavaScript.

Vite receives these Microsoft Entra ID settings at build time:

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
VITE_BUILD_VERSION
```

For the deployed build, `VITE_API_BASE_URL` is intentionally empty so that the browser uses same-origin `/api` requests.

## Frontend Authentication

React authenticates users directly with Microsoft Entra ID through MSAL using authorization code flow with PKCE. The React SPA is a public client and does not store a client secret.

The current identity design uses two single-tenant application registrations:

```text
React SPA App Registration
  |-- SPA redirect URIs
  `-- delegated permission to access_as_user

Backend API App Registration
  |-- Application ID URI
  |-- access_as_user delegated scope
  |-- Fortune.Admin app role
  `-- Service Principal
```

Frontend hosting is not an authentication boundary. Spring Security independently authenticates and authorizes protected backend requests.

## Backend

The backend is a Spring Boot application running on Azure Container Apps. Current Fortune APIs include:

```text
GET    /api/fortune
GET    /api/admin/fortunes
POST   /api/admin/fortunes
DELETE /api/admin/fortunes/{id}
```

Spring Security configures the backend as an OAuth 2.0 Resource Server. The backend validates Microsoft Entra ID access tokens and enforces `access_as_user` for delegated API access and `Fortune.Admin` for administrative operations. Frontend UI visibility is a UX control only and does not replace backend authorization.

## Data Access

The backend supports `resource` and `database` profiles. The database profile uses Azure SQL Database for random Fortune retrieval and Fortune listing, creation, and deletion.

The deployed backend authenticates to Azure SQL with a User Assigned Managed Identity. The end-user identity is not propagated to the database. The application identity receives only the database permissions required by the current Fortune functionality.

Detailed data-access behavior is documented in `docs/step04-data-access.md`.

## OCI Artifact Model

Both application components are OCI artifacts:

```text
Backend source  -> Cloud Native Buildpacks -> backend:<tag>  -> ACR -> Backend Container App
Frontend source -> Cloud Native Buildpacks -> frontend:<tag> -> ACR -> Frontend Container App
```

Local builds use Git-derived tags. GitHub Actions uses the full `${{ github.sha }}` as the image tag for both backend and frontend jobs. Builder images are digest-pinned through environment configuration.

## Azure Container Registry

Azure Container Registry stores both backend and frontend OCI images. Container Apps pull their images by using managed identity rather than registry passwords.

The OCI boundary also allows Syft and Grype to assess both deployed application components through the independent Security Scan workflow.

## CORS and Reverse-proxy Boundary

In the deployed architecture, browser API calls are same-origin requests to the frontend Container App. NGINX forwards `/api/*` to `BACKEND_URL` and removes the browser `Origin` header before making the server-side backend request.

Local React development still runs separately from Spring Boot, so the backend CORS configuration permits the intended local frontend origins such as `http://localhost:5173` and `http://localhost:4173`. CORS is not an authentication or authorization mechanism.

## Infrastructure as Code

Azure infrastructure is defined with Bicep under `infra/`. Current application resources include:

- Resource Group
- Azure Container Registry
- Azure Container Apps Environment
- Backend Azure Container App
- Frontend Azure Container App
- User Assigned Managed Identities
- Azure SQL resources
- Private Azure Blob Storage for security reports

Environment-specific non-secret values are centralized in `config/dev.psd1`.

## CI/CD Architecture

GitHub Actions runs separate backend and frontend jobs from the same workflow commit:

```text
Git commit SHA
  |-- Backend tests  -> Buildpacks -> backend:<SHA>  -> ACR -> Backend Container App
  `-- Frontend tests -> Buildpacks -> frontend:<SHA> -> ACR -> Frontend Container App
```

GitHub Actions authenticates to Azure through OIDC by using a dedicated User Assigned Managed Identity. No long-lived Azure client secret is stored in GitHub. The deployment identity has resource-scoped permissions for ACR and the two Container Apps.

The CI/CD identity is separate from application runtime identities and does not receive Azure SQL database access.

## Software Supply Chain Security

The independent `.github/workflows/security-scan.yml` workflow scans existing OCI images in ACR without rebuilding them. A matrix runs the same Syft and Grype process for `backend` and `frontend`.

```text
ACR OCI image
  -> resolve tag to OCI digest
  -> Syft SBOM
  -> Grype vulnerability assessment
  -> private Azure Blob Storage report
```

When `image_tag` is supplied, the workflow assesses that tag for both repositories. When it is empty, each repository independently resolves its latest image tag. Detailed reports remain private; GitHub Actions exposes only severity counts in the summary.

## Tenant Boundary

Azure subscription resources and Microsoft Entra ID application resources can have independent lifecycles:

```text
Azure Subscription Tenant
  |-- Azure Container Apps
  |-- Azure Container Registry
  |-- Azure SQL Database
  |-- Security-report Blob Storage
  |-- Runtime Managed Identities
  `-- GitHub Actions Managed Identity + federated credential

Authentication Tenant
  |-- React SPA App Registration
  |-- Backend API App Registration
  `-- Backend API Service Principal
```

The authentication tenant issues user access tokens; the Azure subscription tenant hosts application resources and deployment/runtime identities.

## Local Architecture

Local browser-based development remains:

```text
Browser -> React/Vite localhost:5173 -> Spring Boot localhost:8080
```

The backend may use Azure SQL through the developer's local Microsoft Entra authentication path. A production-style frontend OCI image can also be tested locally with its NGINX reverse proxy while targeting the Azure-hosted backend.

## Security Boundaries

The architecture separates four identities and boundaries:

- **User identity:** React/MSAL obtains Microsoft Entra ID tokens.
- **Backend API boundary:** Spring Security validates JWTs and enforces scope/role authorization.
- **Deployment identity:** GitHub Actions uses OIDC and resource-scoped Azure RBAC.
- **Runtime/data identity:** the backend uses a User Assigned Managed Identity for Azure SQL; Container Apps use managed identity for ACR image pull.

## Current Administrative Request Flow

```text
User
  -> Frontend Container App / NGINX
  -> React / MSAL
  -> same-origin /api request with access token
  -> NGINX reverse proxy
  -> Backend Container App
  -> Spring Security
     |-- validate token
     |-- require access_as_user
     `-- require Fortune.Admin for administrative operations
  -> FortuneManagementController
  -> FortuneManagementService
  -> DatabaseFortuneRepository
  -> Backend runtime Managed Identity
  -> Azure SQL Database
```

## Related Documentation

- `docs/deployment.md`
- `docs/local-development.md`
- `docs/testing.md`
- `docs/troubleshooting.md`
- `docs/authentication.md`
- `docs/authentication-setup.md`
- `docs/step04-data-access.md`
- `docs/step05-entra-id-authentication-authorization.md`
- `docs/step06-cicd.md`
- `docs/step07-software-supply-chain-security.md`
- `docs/step08-frontend-containerization.md`
