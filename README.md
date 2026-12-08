# spring-azure-serverless-demo

A hands-on project that incrementally evolves a Spring Boot web application into a serverless architecture on Microsoft Azure.

The current implementation combines:

- React and Vite
- NGINX
- Spring Boot
- Spring Boot Actuator
- BootUI GUI, REST API, and MCP Server for local diagnostics
- JetBrains AI Assistant as a verified MCP client
- Azure Container Apps for both frontend and backend
- Azure Container Registry
- Azure Blob Storage
- Azure SQL Database
- Microsoft Entra ID authentication
- React authentication and access-token acquisition with MSAL
- Spring Security OAuth 2.0 Resource Server
- User Assigned Managed Identity
- Infrastructure as Code with Bicep
- Cloud Native Buildpacks for both frontend and backend OCI images
- Syft for software inventory and SBOM generation
- Grype for vulnerability scanning

The React frontend and Spring Boot backend are both packaged as OCI images with Cloud Native Buildpacks and deployed to Azure Container Apps. NGINX serves the React/Vite static content and proxies same-origin `/api` requests to the backend at runtime.

Application data is stored in Azure SQL Database. The deployed backend accesses the database through a User Assigned Managed Identity.

This repository is intended for learning, experimentation, and architecture validation. Review all settings before using the project in a production environment.

## Current Implementation

The application currently supports:

- React authentication with Microsoft Entra ID through MSAL
- Backend API access-token acquisition with MSAL
- Backend API authentication with Microsoft Entra ID access tokens
- Spring Security JWT validation
- Delegated API access through the `access_as_user` scope
- Role-based API authorization with the `Fortune.Admin` app role
- Role-based Fortune Management UI visibility
- Random Fortune retrieval and Azure SQL-backed Fortune Management
- Managed Identity-based Azure SQL access with least-privilege object permissions
- Azure infrastructure deployment with Bicep
- Backend and frontend OCI image creation with Cloud Native Buildpacks
- Digest-pinned Paketo builder configuration
- NGINX static frontend hosting and runtime `/api` reverse proxying
- Backend and frontend deployment to Azure Container Apps
- Azure Container Registry storage for both application images
- Script-based build and deployment
- CI/CD with GitHub Actions
- GitHub OIDC-based Azure authentication
- Resource-scoped Azure RBAC for ACR and both Container Apps
- Environment-specific non-secret configuration through `config/dev.psd1`
- Git SHA-based image identity in CI/CD
- Independent security scanning of existing ACR images without rebuilding them
- Matrix-based security scanning for both backend and frontend OCI images
- Syft JSON and SPDX JSON SBOM generation
- Grype vulnerability reports generated from the Syft SBOM
- Private security-report storage in Azure Blob Storage
- GitHub Actions summaries limited to severity counts
- Local scripts for ACR image inspection and stored-report download
- Spring Boot Actuator health, metrics, and endpoint diagnostics
- BootUI GUI diagnostics and Architecture scans
- BootUI REST API diagnostics with HTTPie and jq
- BootUI MCP Server integration with JetBrains AI Assistant
- Constructor injection in `VersionController`, protected by a focused MVC regression test
- Verified backend result of 22 passing tests and Architecture findings reduced from one to zero

## Roadmap

### Completed

- [x] Step 1: Azure infrastructure provisioning with Bicep
- [x] Step 2: React frontend integration with Azure Static Web Apps
- [x] Step 3: Microsoft Entra ID authentication
- [x] Step 4: Data access
  - [x] Step 4.1: Azure SQL Database infrastructure
  - [x] Step 4.2: Azure SQL-backed Fortune data access
  - [x] Step 4.3: Fortune management
- [x] Step 5: Microsoft Entra ID authentication and authorization
  - [x] React authentication with MSAL
  - [x] Backend API access tokens with `access_as_user`
  - [x] Spring Security JWT authentication
  - [x] `Fortune.Admin` app-role authorization
  - [x] Role-based Fortune Management UI
- [x] Step 6: CI/CD
  - [x] Backend and frontend automated tests
  - [x] Backend OCI image build and ACR push
  - [x] Azure Container Apps backend deployment
  - [x] Azure Static Web Apps frontend deployment as the Step 6 architecture
  - [x] GitHub OIDC authentication with a User Assigned Managed Identity
  - [x] Resource-scoped Azure RBAC
  - [x] Deployment verification
- [x] Step 7: Software supply chain security / DevSecOps
  - [x] Syft SBOM generation and Grype vulnerability scanning
  - [x] Digest-resolved scanning of existing ACR images without rebuilding them
  - [x] Independent `.github/workflows/security-scan.yml` workflow
  - [x] Private Azure Blob Storage for detailed security reports
  - [x] Verified vulnerability remediation and re-scanning
- [x] Step 8: Frontend containerization with Cloud Native Buildpacks
  - [x] React/Vite frontend packaged as an OCI image
  - [x] NGINX static hosting and same-origin `/api` reverse proxy
  - [x] Frontend deployment to Azure Container Apps
  - [x] Frontend CI/CD using Git SHA-tagged OCI images
  - [x] Frontend Container App RBAC for GitHub Actions
  - [x] Backend and frontend OCI security scanning with Syft and Grype
  - [x] Azure Login upgraded to `azure/login@v3`
  - [x] Obsolete SWA deployment secret and legacy frontend script names removed
- [x] Step 9: Spring Boot local diagnostics
  - [x] Spring Boot Actuator health, metrics, and mapping inspection
  - [x] BootUI GUI and REST API diagnostics
  - [x] BootUI MCP Server access from JetBrains AI Assistant
  - [x] HTTPie + jq Architecture diagnostics with CSRF-aware POST requests
  - [x] `VersionController` migrated from field injection to constructor injection
  - [x] All 22 backend tests passed
  - [x] BootUI Architecture findings reduced from one to zero

Implementation details:

```text
docs/step04-data-access.md
docs/step05-entra-id-authentication-authorization.md
docs/step06-cicd.md
docs/step06-cicd.ja.md
docs/step07-software-supply-chain-security.md
docs/step07-software-supply-chain-security.ja.md
docs/step08-frontend-containerization.md
docs/step08-frontend-containerization.ja.md
docs/step09-spring-boot-local-diagnostics.md
docs/step09-spring-boot-local-diagnostics.ja.md
```

### Planned

- [ ] Step 10: Observability with OpenTelemetry and Apache SkyWalking across HTTP, Spring Boot, and Azure SQL
- [ ] Step 11: AI / RAG with Azure OpenAI, RAG, and OpenTelemetry tracing for AI processing
- [ ] Step 12: Identity lifecycle management

Future roadmap documents will use the following naming pattern:

```text
docs/step10-observability.md
docs/step11-ai-rag.md
docs/step12-identity-lifecycle.md
```

## Architecture

```text
Browser
  |
  | HTTPS
  v
Frontend Azure Container App
  |
  | NGINX
  |-- /      -> React + Vite static content
  |
  `-- /api/* -> Backend Azure Container App
                    |
                    | Spring Boot REST API
                    | Spring Security
                    |-- JWT validation
                    `-- Fortune.Admin authorization
                    |
                    | User Assigned Managed Identity
                    v
              Azure SQL Database
                    |
                    `-- dbo.fortunes
```

React uses MSAL for Microsoft Entra ID sign-in and for acquiring an access token whose audience is the backend API. The frontend sends the access token as a bearer token when calling same-origin `/api` endpoints.

NGINX serves the built React/Vite files and uses the runtime `BACKEND_URL` setting to proxy `/api` requests to the Spring Boot backend. The backend hostname is therefore not embedded into browser JavaScript.

Azure Container Apps hosts both frontend and backend. Spring Security independently validates bearer JWT access tokens before protected API requests reach the application. The `access_as_user` delegated scope represents signed-in user access to the backend API, while the `Fortune.Admin` app role is required for administrative API operations.

Azure SQL Database provides persistent Fortune data. The backend accesses Azure SQL through a User Assigned Managed Identity without storing a database password in the application.

For the detailed Step 8 frontend container architecture, see `docs/step08-frontend-containerization.md`.

Step 9 adds a local diagnostic plane to the Spring Boot backend without changing the deployed request path. Actuator supplies health, metrics, and mappings; BootUI provides GUI and REST-based diagnostics; and the BootUI MCP Server makes diagnostic operations available to MCP clients. JetBrains AI Assistant was used as the verified client to correlate runtime evidence with source code. Detailed operations and verification are documented in `docs/step09-spring-boot-local-diagnostics.md`.

```text
Developer / MCP client
        |
        +-- Actuator --------> health, metrics, mappings
        +-- BootUI GUI ------> interactive runtime diagnostics
        +-- BootUI REST API -> HTTPie + jq diagnostics
        `-- BootUI MCP ------> AI-assisted investigation
                                  |
                                  v
                         Local Spring Boot backend
```

## Repository Structure

```text
spring-azure-serverless-demo/
├── backend/       Spring Boot application
├── frontend/      React + Vite application, Buildpacks project, and NGINX configuration
├── database/      Azure SQL schema, seed data, and security configuration
├── config/        Environment-specific non-secret configuration
├── infra/         Azure infrastructure defined with Bicep
├── scripts/       Build, deployment, configuration, verification, and security scripts
├── docs/          Roadmap and reference documentation
└── README.md
```

The default development environment is defined in `config/dev.psd1`. It is the source of truth for environment-specific non-secret resource names used by the deployment and security scripts, including the resource group, Azure Container Registry, Container Apps environment, managed identities, backend and frontend Container Apps, Azure SQL resources, security-report storage, and digest-pinned builder images.

Secret values must not be stored in this file.

## Prerequisites

The following tools are required:

- Azure CLI
- Bicep CLI
- Azure Container Apps CLI extension
- Java 21
- Maven Wrapper
- Node.js 24 and npm
- Docker-compatible container runtime
- Cloud Native Buildpacks `pack` CLI
- Git
- PowerShell
- sqlcmd
- Syft
- Grype
- HTTPie and jq for command-line local diagnostics
- An MCP-capable client for MCP-assisted diagnostics; JetBrains AI Assistant was used for Step 9 verification

Verify the local container runtime:

```powershell
docker info
```

Neither the backend nor the frontend requires an application Dockerfile. Both OCI images are built with Cloud Native Buildpacks. A Docker-compatible runtime is required for local Buildpacks builds.

## Required Environment Variables

Backend deployment uses:

```text
ENTRA_TENANT_ID
```

`ENTRA_TENANT_ID` configures the Microsoft Entra JWT issuer used by Spring Security in the deployed backend.

Frontend Buildpacks builds use these Vite build-time values:

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

The frontend Container App receives the backend destination separately at runtime through:

```text
BACKEND_URL
```

CI/CD currently uses these GitHub Actions secrets:

```text
AZURE_CLIENT_ID
AZURE_SUBSCRIPTION_ID
AZURE_TENANT_ID
VITE_API_SCOPE
VITE_ENTRA_CLIENT_ID
VITE_ENTRA_TENANT_ID
```

`SWA_DEPLOYMENT_TOKEN` is no longer required by the current deployment path.

Do not commit secret values to the repository.

## Getting Started

The current deployment flow is:

```text
Verify prerequisites and Azure context
        |
        v
Provision shared Azure infrastructure
        |
        v
Deploy and verify Azure SQL
        |
        v
Build backend OCI image -> ACR -> Backend Container App
        |
        v
Configure Microsoft Entra ID and GitHub Actions RBAC
        |
        v
Build frontend OCI image -> ACR -> Frontend Container App
        |
        v
Verify sign-in, API access, authorization, and Fortune Management
        |
        v
Run Security Scan for backend and frontend OCI artifacts
```

Primary scripts include:

```text
scripts/whatif-infra.ps1
scripts/deploy-infra.ps1
scripts/deploy-database.ps1
scripts/verify-database.ps1
scripts/build-backend.ps1
scripts/deploy-backend.ps1
scripts/setup-github-actions.ps1
scripts/build-frontend.ps1
scripts/deploy-frontend.ps1
scripts/verify-backend-deployment.ps1
scripts/verify-frontend-deployment.ps1
scripts/scan-backend-image.ps1
scripts/download-security-report.ps1
```

For the complete deployment order and verification commands, see `docs/deployment.md`.

### GitHub Actions Azure access

GitHub Actions authenticates to Azure with OIDC and a User Assigned Managed Identity.

The identity has resource-scoped access for the operations performed by CI/CD and security scanning, including ACR push access, Container Apps update access for both backend and frontend, and private security-report storage access.

`scripts/setup-github-actions.ps1` assigns Container Apps Contributor independently at the backend and frontend Container App scopes. GitHub Actions deploys application changes to existing Azure resources; it does not provision the complete environment on every application build.

## Local Development

The Spring Boot backend normally runs on:

```text
http://localhost:8080
```

The React development server normally runs on:

```text
http://localhost:5173
```

When `VITE_API_BASE_URL` is not supplied, the frontend uses:

```text
http://localhost:8080
```

as the backend API base URL.

The backend supports two data-access profiles:

```text
resource
database
```

The `resource` profile reads Fortune data bundled with the application.

The `database` profile uses Azure SQL Database.

A frontend production build can also be tested locally through the Vite preview server:

```text
http://localhost:4173
```

The backend CORS configuration permits both local frontend origins:

```text
http://localhost:5173
http://localhost:4173
```

Protected API calls require a valid backend API access token. Local frontend authentication therefore also requires the React/MSAL redirect URI and backend API permission to be configured for the local origin.

For Step 9 diagnostics, start the backend locally with Java 21 and the intended Spring profile. The verified investigation used the `database` profile and a debug run from IntelliJ IDEA. With the application running on port `8080`, use Actuator for health and metrics, BootUI for interactive diagnostics, the BootUI REST API for HTTPie + jq workflows, or the BootUI MCP Server from an MCP client. The detailed startup, CSRF, MCP, code-improvement, and re-scan procedure is in `docs/step09-spring-boot-local-diagnostics.md`.

Step 4-specific local execution and data-access details are documented in:

```text
docs/step04-data-access.md
```

---

## Build and Deployment

Both application components use Cloud Native Buildpacks.

### Backend

The Spring Boot backend uses the digest-pinned Paketo Noble Java Tiny Builder configured through `BackendBuilderImage` in `config/dev.psd1`.

### Frontend

The React/Vite frontend uses the digest-pinned Paketo Ubuntu Noble Builder configured through `FrontendBuilderImage`.

`scripts/build-frontend.ps1` runs `pack build` and supplies the Microsoft Entra/Vite settings at build time. `VITE_API_BASE_URL` is intentionally empty for the deployed build because browser requests use same-origin `/api` routes.

`scripts/deploy-frontend.ps1` logs in to ACR, pushes the OCI image, and updates the frontend Azure Container App. NGINX receives `BACKEND_URL` at runtime and proxies `/api` traffic to the backend.

In GitHub Actions, both backend and frontend OCI images use `${{ github.sha }}` as the image tag.

Detailed frontend containerization and deployment behavior is documented in `docs/step08-frontend-containerization.md`.

## Software Supply Chain Security

Step 7 established the OCI image as the security assessment boundary. Step 8 extends the same model to the frontend now that both application components are OCI artifacts.

```text
CI/CD
  |
  +-- backend:<Git SHA>  -> ACR
  `-- frontend:<Git SHA> -> ACR
             |
             v
      Security Scan
             |
      +------+------+
      |             |
   backend       frontend
      |             |
   Resolve tag to OCI digest
      |             |
     Syft          Syft
      |             |
     SBOM          SBOM
      |             |
    Grype         Grype
      |             |
      +------+------+
             |
             v
   Private Azure Blob Storage
```

`.github/workflows/cicd.yml` builds and deploys the application. `.github/workflows/security-scan.yml` independently inventories and assesses existing ACR artifacts without rebuilding them.

The Security Scan uses a matrix for `backend` and `frontend`. A full 40-character Git SHA can be supplied to scan both repositories at that tag. When `image_tag` is left empty, each repository resolves its latest ACR tag independently. Each tag is then resolved to an OCI digest before Syft scans the immutable image reference.

Detailed reports are stored under repository-specific prefixes:

```text
security-reports/backend/<tag>/
security-reports/frontend/<tag>/
```

Each report set contains Syft JSON, SPDX JSON, the Grype report, and scan metadata. GitHub Actions displays severity counts only; detailed package and vulnerability information remains in private Azure Blob Storage.

### Scan an ACR image locally

Use the local inspection script to scan the latest `backend` tag in ACR:

```powershell
.\scripts\scan-backend-image.ps1
```

To scan a specific CI/CD artifact:

```powershell
.\scripts\scan-backend-image.ps1 `
  -ImageTag "<40-character Git SHA>"
```

The script obtains a short-lived ACR access token with `az acr login --expose-token`, resolves the tag to a digest, and lets Syft read the private registry directly with the `registry:` source. It does not require `docker pull` or a running Docker daemon. Local outputs are written to `security-reports/<SHA>/`, which must remain outside version control.

### Download a stored report

Download the newest completed report from private Blob Storage:

```powershell
.\scripts\download-security-report.ps1
```

Download the report for a specific artifact:

```powershell
.\scripts\download-security-report.ps1 `
  -ImageTag "<40-character Git SHA>"
```

The script uses the signed-in Azure identity through `--auth-mode login`; it does not use a Storage Account key.

### Verified remediation loop

The Step 7 case study exercised the complete `scan -> identify -> fix -> re-scan` loop:

```text
OpenJDK 21.0.12
  └── CVE-2026-114938 detected
          │
          ▼
Trace the runtime to the BellSoft Liberica buildpack and Paketo builder
          │
          ▼
Update and digest-pin the builder
          │
          ▼
BellSoft Liberica JRE 21.0.13.1+5
  └── CVE-2026-114938 not detected on re-scan
```

This verifies both remediation and provenance: the deployed runtime comes from the builder and its participating buildpacks, not only from Maven dependencies declared in `pom.xml`.

---

## Authentication

The application uses Microsoft Entra ID for authentication.

The React application uses MSAL as the application user authentication mechanism in both local and Azure environments.

The frontend Azure Container App provides application hosting; user authentication remains the responsibility of React/MSAL with Microsoft Entra ID.

After sign-in, MSAL acquires an access token for the Spring Boot backend API.

The authentication resources belong to an authentication tenant that can have a lifecycle independent from the Azure subscription resources.

### App registrations

The current identity architecture separates responsibilities across two app registrations:

- `spring-azure-serverless-demo-client`
  - Represents the React/MSAL public client.
  - Signs users in with Microsoft Entra ID.
  - Requests the backend API's `access_as_user` delegated permission.
- `spring-azure-serverless-demo-api`
  - Represents the Spring Boot resource server.
  - Exposes the `access_as_user` delegated scope.
  - Defines the `Fortune.Admin` app role.

### Backend API access token

After sign-in, MSAL acquires a token for the backend API. React sends it on API requests as a bearer token:

```http
Authorization: Bearer <access-token>
```

The backend API access token and the React client ID token have different purposes. The API token is the source for backend API scopes and roles; the UI must not use `account.idTokenClaims.roles` to decide whether the user has the API's `Fortune.Admin` role.

An administrative user's backend API access token contains claims equivalent to:

```json
{
  "scp": "access_as_user",
  "roles": [
    "Fortune.Admin"
  ]
}
```

A non-administrative user's token can contain `access_as_user` without `Fortune.Admin`.

### Spring Security JWT authentication

The Spring Boot application operates as an OAuth 2.0 Resource Server. Spring Security independently validates bearer JWT access tokens and establishes the authenticated principal before endpoint authorization is evaluated.

The JWT authority conversion includes the access token's `roles` values so the backend can enforce the `Fortune.Admin` app role. An invalid, expired, missing, incorrectly issued, or wrong-audience access token must not be treated as an authenticated API call.

For the backend API token flow and Step 5 implementation, see:

```text
docs/step05-entra-id-authentication-authorization.md
```

### Authentication before authorization

Authentication and authorization are implemented and verified incrementally.

The project first establishes and tests:

1. Microsoft Entra ID sign-in.
2. Backend access-token acquisition with MSAL.
3. Bearer-token API calls.
4. Spring Security JWT validation.
5. Authenticated access to the general API.

Only after that baseline works and is covered by tests is role-based authorization added:

1. `Fortune.Admin` app-role definition and assignment.
2. Backend authorization for `/api/admin/**`.
3. `403 Forbidden` verification for authenticated users without the role.
4. Role-based Fortune Management UI visibility.

This separation avoids mixing authentication failures with authorization failures during implementation and troubleshooting.

---

## Authorization

Authentication answers whether a request carries a valid backend API access token. Authorization then decides what the authenticated user can do.

The current authorization model is:

| Operation | Authenticated user without `Fortune.Admin` | User with `Fortune.Admin` |
|---|---:|---:|
| Get Fortune | Allowed | Allowed |
| View Fortune Management | Hidden | Visible |
| List managed Fortunes | Forbidden | Allowed |
| Add Fortune | Forbidden | Allowed |
| Delete Fortune | Forbidden | Allowed |

Spring Security requires `Fortune.Admin` for:

```text
/api/admin/**
```

The backend is the security boundary. Authenticated users without `Fortune.Admin` receive `403 Forbidden` when they call administrative endpoints.

The React frontend acquires the backend API access token and reads its `roles` claim. Fortune Management is rendered only when the token contains `Fortune.Admin`.

Frontend token parsing controls the user experience only; it does not validate the token signature and must not be used as a security boundary. Hiding the management UI does not replace backend authorization.

---
## Data Access

Azure SQL Database stores persistent Fortune data.

The deployed backend accesses Azure SQL through a User Assigned Managed Identity.

The application currently grants the Managed Identity the following object-level permissions on `dbo.fortunes`:

```text
SELECT
INSERT
DELETE
```

Broad fixed database role membership is not required by the current Fortune functionality.

The application provides:

```text
GET    /api/fortune                  authenticated user

GET    /api/admin/fortunes           Fortune.Admin
POST   /api/admin/fortunes           Fortune.Admin
DELETE /api/admin/fortunes/{id}      Fortune.Admin
```

For Azure SQL infrastructure, Spring profiles, repository design, database permissions, Fortune Management, and Step 4 verification details, see:

```text
docs/step04-data-access.md
```

---

## Testing and Verification

The project distinguishes between different verification purposes.

### Automated Tests

Backend and frontend automated tests verify application and component behavior without requiring the complete deployed user flow.

The Step 5 security coverage includes:

- Backend security tests for the Fortune Management GET, POST, and DELETE endpoints.
- Rejection of unauthenticated administrative requests.
- `403 Forbidden` for authenticated users without `Fortune.Admin`.
- Successful administrative requests when `Fortune.Admin` is present.
- Frontend tests that derive UI authorization from a test backend API access token rather than from the React client ID token.
- Fortune Management visibility when the access token contains `Fortune.Admin`.
- Fortune Management absence after token acquisition completes when the role is missing.
- Existing Fortune retrieval success and error behavior.

Step 9 added a focused `VersionControllerTest` that verifies `GET /api/version` returns HTTP 200 and the configured version after the controller was migrated to constructor injection. The completed backend run reported all 22 tests passing. A BootUI Architecture re-scan analyzed 17 application classes with 42 rules and reported zero findings, down from one field-injection finding before the change.

The frontend test suite contains four `App.test.tsx` tests and two `FortuneManagement.test.tsx` tests. The completed verification reported:

```text
npm test       6 tests passed
npm run build  succeeded
```

The production build emitted a non-blocking bundle-size warning for a chunk larger than 500 kB. The warning is separate from the authentication and authorization behavior.

### Deployment Verification

CI/CD builds backend and frontend OCI images from the same GitHub workflow commit and tags both images with `${{ github.sha }}`.

The deployment scripts update the corresponding Azure Container Apps to those image references. The backend and frontend deployment paths are therefore traceable from the Git commit to the OCI tag stored in ACR and deployed to Container Apps.

Frontend application verification additionally uses the build version published through `/version.json` when validating the deployed application.

These deployment checks are distinct from application E2E scenario verification. Step 6 documents the earlier SWA-based CI/CD stage; Step 8 documents the current frontend Container Apps deployment model.

### Local Feature Verification

Local feature verification confirms frontend and backend behavior during development.

The completed role-based UI check confirmed that Fortune Management is displayed for a user whose backend API access token contains `Fortune.Admin` and is not displayed for a user without that role.

### Deployed Backend Feature Verification

Direct API verification against Azure Container Apps confirms that the deployed backend, token validation, authorization, and Azure SQL access work correctly.

Individual API operations such as Fortune Management GET, POST, and DELETE are treated as deployed backend feature verification.

They are not treated as the complete application E2E verification.

### End-to-End Scenario Verification

E2E verification is based on a user scenario.

For Fortune Management, the frontend Azure Container App is the user entry point.

The verified scenario includes:

1. Signing in to the deployed application.
2. Acquiring a backend API access token.
3. Retrieving a Fortune through the authenticated API.
4. Confirming that Fortune Management is visible only for `Fortune.Admin`.
5. Viewing existing Fortune records as an administrator.
6. Adding a Fortune through the React UI.
7. Confirming that the Fortune appears in the management list.
8. Using the application with the updated Fortune data.
9. Deleting the added Fortune.
10. Confirming that the Fortune disappears from the management list.

The purpose of this verification is to confirm that the user's intended workflow succeeds through the deployed application and that frontend visibility agrees with backend authorization.

Step 4 data-access test and verification details are documented in:

```text
docs/step04-data-access.md
```

Step 5 authentication and authorization test details are documented in:

```text
docs/step05-entra-id-authentication-authorization.md
```

---

## Documentation

Documentation is divided into roadmap documents and cross-cutting reference documents.

### Roadmap Documentation

```text
docs/step04-data-access.md
docs/step05-entra-id-authentication-authorization.md
docs/step06-cicd.md
docs/step06-cicd.ja.md
docs/step07-software-supply-chain-security.md
docs/step07-software-supply-chain-security.ja.md
docs/step08-frontend-containerization.md
docs/step08-frontend-containerization.ja.md
docs/step09-spring-boot-local-diagnostics.md
docs/step09-spring-boot-local-diagnostics.ja.md
```

### Reference Documentation

- Current architecture: `docs/architecture.md`
- Deployment and environment setup: `docs/deployment.md`
- Authentication architecture: `docs/authentication.md`
- Authentication provisioning and configuration: `docs/authentication-setup.md`
- Known issues, diagnostics, and resolutions: `docs/troubleshooting.md`

## Security Notes

Authentication and authorization are enforced at multiple layers.

The frontend Azure Container App hosts the React/Vite application through NGINX.

Application user authentication is performed by React/MSAL with Microsoft Entra ID.

The React application acquires a backend API access token containing the `access_as_user` delegated scope. API requests send the token in the `Authorization: Bearer` header.

The Spring Boot backend independently validates bearer JWT access tokens through Spring Security.

Administrative endpoints under:

```text
/api/admin/**
```

require the `Fortune.Admin` app role.

The React frontend hides Fortune Management from users without `Fortune.Admin`, but frontend visibility is not a security boundary. The backend independently rejects authenticated administrative requests without the role with `403 Forbidden`.

The frontend reads roles from the backend API access token, not from the React client ID token. Frontend claim decoding does not perform signature validation and is used only to control presentation.

The backend uses a User Assigned Managed Identity for Azure SQL access and does not store a database password in application source.

The database identity follows a least-privilege, object-level permission model.

Detailed SBOMs and vulnerability reports are stored in a private Azure Blob container rather than published as GitHub artifacts. Access uses Microsoft Entra identities and container-scoped Azure RBAC. Storage Shared Key authorization is disabled, and local copies under `security-reports/` must not be committed.

Do not commit:

- Client Secrets
- Access tokens
- Refresh tokens
- ID tokens
- Real user identities
- Azure credentials
- SQL credentials
- Private certificates or keys
- Generated files containing environment-specific values
- Local environment files containing credentials
- BootUI heap dumps and other files under `backend/.bootui/`
- Local IDE or MCP-client state under `.ai/` unless a reviewed, portable configuration is intentionally adopted

Suitable secret-storage locations include:

- GitHub Actions secrets
- Azure Key Vault
- Local user environment variables

For authentication-specific security boundaries, see:

```text
docs/step05-entra-id-authentication-authorization.md
```

---

## Troubleshooting

Known issues, diagnostic procedures, and validated resolutions are documented in:

```text
docs/troubleshooting.md
```

Topics include:

- Azure CLI tenant and subscription context
- Bicep diagnostics
- Azure SQL authentication
- Managed Identity database permissions
- Container runtime connectivity
- Buildpacks architecture mismatch
- ACR authentication for Syft with `az acr login --expose-token`
- Syft registry scanning and SBOM generation
- Grype vulnerability-report generation
- Private Blob report access with Azure RBAC
- Azure Container Apps log retrieval
- Vite build-time environment variables
- Vite preview CORS
- Frontend Buildpacks and NGINX reverse-proxy diagnostics
- Vitest worker-pool behavior
- Authentication and redirect failures
- MSAL account and silent token-acquisition failures
- Backend API token audience, issuer, expiry, and signature failures
- Missing `access_as_user` scope or `Fortune.Admin` role claims
- Distinguishing `401 Unauthorized` authentication failures from `403 Forbidden` authorization failures
- ID token versus backend API access-token claim selection
- BootUI REST API endpoint discovery with Actuator mappings
- BootUI Architecture scan `403 Forbidden` responses caused by missing CSRF session and token headers
- BootUI MCP client connectivity and local diagnostic scope

---

## Next Steps

### Step 10: Distributed Tracing and Observability

With local Spring Boot diagnostics complete, the next step extends visibility across request boundaries with OpenTelemetry and Apache SkyWalking, covering HTTP, Spring Boot, and Azure SQL.

Later roadmap work includes:

- Step 10: Observability with OpenTelemetry and Apache SkyWalking across HTTP, Spring Boot, and Azure SQL
- Step 11: AI / RAG with Azure OpenAI, RAG, and OpenTelemetry tracing for AI processing
- Step 12: Identity lifecycle management, including user invitation and onboarding, self-service sign-up, and access reviews

## License

No license has been declared yet.

Until a license is added, standard copyright rules apply.

If reuse and contribution are intended, add an appropriate open-source license before publishing or accepting external contributions.
