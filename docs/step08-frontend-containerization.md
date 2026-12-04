# Step 8: Frontend Containerization with Cloud Native Buildpacks

In Step 8, the React/Vite frontend is moved from Azure Static Web Apps to Azure Container Apps and packaged as an OCI image using Cloud Native Buildpacks.

This extends the container-based application model established for the Spring Boot backend to the frontend. Both application components can now be built, stored in Azure Container Registry, deployed to Azure Container Apps, and assessed as OCI artifacts with the same software supply chain security workflow.

The completed application architecture is:

```text
Browser
   |
   | HTTPS
   v
Frontend Azure Container App
   |
   | NGINX
   |-- /          -> React/Vite static content
   |
   `-- /api/*     -> Backend Azure Container App
                         |
                         | Spring Boot
                         v
                    Azure SQL Database
```

The frontend image is built with Cloud Native Buildpacks rather than a Dockerfile.

---

## Goals

The goals of this step are to:

- package the React/Vite frontend as an OCI image with Cloud Native Buildpacks;
- serve the generated static content with NGINX;
- use same-origin `/api` requests from the browser;
- proxy API requests from NGINX to the Spring Boot backend;
- deploy the frontend OCI image to Azure Container Apps;
- reuse Azure Container Registry for both backend and frontend images;
- automate frontend build and deployment with GitHub Actions;
- use Microsoft Entra ID configuration correctly across build-time and runtime boundaries;
- extend the Step 7 Syft/Grype security scan from the backend OCI image to both backend and frontend OCI images;
- remove obsolete deployment secrets and scripts left from the Azure Static Web Apps deployment model.

---

## Why containerize the frontend

Before this step, the application used different deployment models:

```text
Backend
  Spring Boot
      |
      v
Cloud Native Buildpacks
      |
      v
OCI image
      |
      v
Azure Container Registry
      |
      v
Azure Container Apps

Frontend
  React / Vite
      |
      v
Azure Static Web Apps
```

This is functional, but the frontend is outside the OCI artifact boundary used by the backend.

After Step 8:

```text
Backend                           Frontend
   |                                  |
Buildpacks                         Buildpacks
   |                                  |
OCI image                          OCI image
   |                                  |
   +---------------+------------------+
                   |
                   v
        Azure Container Registry
                   |
          +--------+--------+
          |                 |
          v                 v
    Backend ACA        Frontend ACA
```

This gives the frontend the same important properties as the backend:

- an OCI artifact that can be identified by tag and digest;
- storage in Azure Container Registry;
- deployment to Azure Container Apps;
- compatibility with OCI tooling;
- SBOM generation with Syft;
- vulnerability assessment with Grype.

Containerization is not used merely to replace static hosting. It establishes a common artifact and operational boundary across both application components.

---

## Architecture and responsibility boundaries

Step 8 deliberately separates browser configuration, image build configuration, and runtime routing.

### Build-time configuration

The following Vite values are provided while building the frontend:

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
VITE_BUILD_VERSION
```

Vite substitutes these values into the generated frontend assets at build time.

They are therefore not runtime configuration for the NGINX container.

### Runtime configuration

The backend destination is intentionally different:

```text
BACKEND_URL
```

`BACKEND_URL` is supplied to the frontend Container App at runtime and is consumed by the NGINX configuration.

The browser does not need to know the backend hostname.

The effective request flow is:

```text
Browser
   |
   | /api/...
   v
Frontend NGINX
   |
   | BACKEND_URL
   v
Backend Container App
```

This preserves same-origin requests from the browser and allows the backend endpoint to remain runtime configuration.

---

## Prerequisites

Complete the previous steps before starting Step 8.

The environment must include:

- Azure Container Registry;
- Azure Container Apps environment;
- deployed Spring Boot backend;
- Microsoft Entra ID application configuration;
- GitHub Actions OIDC identity;
- Cloud Native Buildpacks `pack` CLI;
- Docker-compatible local image runtime;
- Syft and Grype security scanning workflow from Step 7.

The project configuration is stored in:

```text
config/dev.psd1
```

Important frontend-related configuration includes:

```text
AcrName
ContainerAppsEnvironmentName
FrontendBuilderImage
FrontendContainerAppName
```

The frontend builder is pinned by OCI digest rather than using an unpinned floating builder reference.

---

## 8.1 Prepare the frontend for containerization

The frontend requires two additional files:

```text
frontend/project.toml
frontend/nginx.conf
```

### Buildpacks project configuration

`frontend/project.toml` defines the Cloud Native Buildpacks project:

```toml
[_]
schema-version = "0.2"

[project]
id = "spring-azure-serverless-demo-frontend"
name = "spring-azure-serverless-demo-frontend"

[io.buildpacks]
exclude = [
  "node_modules",
  "dist"
]

[[io.buildpacks.build.env]]
name = "BP_NODE_RUN_SCRIPTS"
value = "build"
```

The existing local `node_modules` and `dist` directories are excluded from the Buildpacks build context.

The Node.js buildpack runs the frontend `build` script and produces the Vite `dist` output inside the OCI image build process.

---

## 8.2 Serve the frontend with NGINX

The resulting frontend is a static Vite application.

NGINX serves the generated content from:

```text
/workspace/dist
```

and listens on:

```text
8080
```

The Container App ingress uses the same target port.

The relevant server behavior is:

```nginx
server {
    listen 8080 default_server;
    server_name _;

    root /workspace/dist;

    location /api/ {
        proxy_pass {{ env "BACKEND_URL" }};

        proxy_http_version 1.1;
        proxy_set_header Host $proxy_host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Origin "";
    }

    location / {
        try_files $uri $uri/ /index.html;
    }
}
```

### SPA routing

The following directive provides React single-page application fallback behavior:

```nginx
try_files $uri $uri/ /index.html;
```

Routes that do not map to physical static files are returned through `index.html`.

### API reverse proxy

Requests under:

```text
/api/
```

are forwarded to:

```text
BACKEND_URL
```

The frontend JavaScript therefore uses same-origin API URLs instead of embedding the Azure Container Apps backend hostname.

### Origin header handling

During Step 8 validation, forwarding the browser `Origin` header to the backend caused the backend CORS policy to reject requests originating from the new frontend Container App.

The NGINX proxy therefore removes the browser `Origin` header:

```nginx
proxy_set_header Origin "";
```

The browser communicates with the frontend through the same origin, while NGINX performs the server-side request to the backend.

---

## 8.3 Build the frontend OCI image

The build is performed by:

```text
scripts/build-frontend.ps1
```

Example:

```powershell
.\scripts\build-frontend.ps1
```

The script loads environment-specific project configuration:

```text
config/dev.psd1
```

and produces an image in the following form:

```text
<acr>.azurecr.io/frontend:<build-version>
```

### Build version

When `-BuildVersion` is supplied, that value becomes the OCI image tag.

GitHub Actions supplies the full Git commit SHA:

```text
${{ github.sha }}
```

For local builds without an explicitly supplied build version, the script derives the tag from the current short Git SHA.

If the local working tree contains changes, the tag receives a `-dirty` suffix.

### Build metadata

Before the image is built, the script temporarily creates:

```text
frontend/public/version.json
```

containing the build version.

The file is removed after the image build completes.

### Buildpacks invocation

The build uses `pack build` with the builder configured by:

```text
FrontendBuilderImage
```

The build receives:

```text
VITE_API_BASE_URL=
VITE_BUILD_VERSION=<build-version>
VITE_ENTRA_TENANT_ID=<tenant>
VITE_ENTRA_CLIENT_ID=<client>
VITE_API_SCOPE=<scope>
```

`VITE_API_BASE_URL` is intentionally empty because the deployed application accesses the API through same-origin `/api` requests.

### Build performance

During Step 8 validation, the frontend Buildpacks build took approximately three minutes in GitHub Actions.

This is accepted as the current baseline.

Buildpacks supports caching strategies that may reduce build time in ephemeral CI environments, but cache optimization is not introduced in this step. Performance optimization should be based on measured build phases rather than changing the artifact model solely because of the current build duration.

---

## 8.4 Deploy the frontend image

Deployment is performed by:

```text
scripts/deploy-frontend.ps1
```

Example:

```powershell
.\scripts\deploy-frontend.ps1
```

The script:

1. resolves the image tag;
2. verifies that the image exists in the local Docker image store;
3. signs in to Azure Container Registry;
4. pushes the frontend OCI image to ACR;
5. updates the frontend Azure Container App to the new image;
6. displays the resulting Container App FQDN and active image.

The expected image format is:

```text
<acr>.azurecr.io/frontend:<tag>
```

The build and deployment responsibilities are therefore intentionally separated:

```text
build-frontend.ps1
        |
        | pack build
        v
Local OCI image
        |
        v
deploy-frontend.ps1
        |
        | docker push
        v
Azure Container Registry
        |
        | az containerapp update
        v
Frontend Container App
```

---

## 8.5 Frontend Azure Container App

The frontend infrastructure is defined by:

```text
infra/modules/frontend-container-app.bicep
```

The Container App is configured with:

```text
external ingress: true
target port:      8080
transport:        HTTP
allow insecure:   false
revision mode:    Single
CPU:              0.25
memory:           0.5 GiB
min replicas:     0
max replicas:     1
```

### ACR authentication

The frontend Container App uses a user-assigned managed identity.

The same identity is configured for Azure Container Registry image pull authentication.

No ACR password is embedded in the application configuration.

### Backend routing

The Container App supplies:

```text
BACKEND_URL
```

as a runtime environment variable.

NGINX consumes this value when forwarding `/api/` requests.

This is intentionally separate from the Vite configuration embedded into the frontend bundle at build time.

---

## 8.6 Verify application behavior

Validate the deployed frontend through the Azure Container App FQDN.

Verify at least the following user flows:

1. the React application loads;
2. Microsoft Entra ID sign-in succeeds;
3. authenticated Fortune retrieval succeeds;
4. a Fortune can be added;
5. a Fortune can be deleted;
6. `/api` requests are routed through the frontend origin;
7. the frontend displays the expected build version.

This is an application-level verification through the deployed frontend rather than a direct backend API smoke test.

---

## 8.7 Automate frontend CI/CD

The frontend is integrated into:

```text
.github/workflows/cicd.yml
```

The frontend job uses:

```text
actions/checkout@v7
actions/setup-node@v6
docker/setup-docker-action@v5
buildpacks/github-actions/setup-pack@v6.2.1
azure/login@v3
```

Node.js 24 is used for the frontend build.

The workflow performs:

```text
Checkout
   |
Set up Node.js 24
   |
Set up Docker
   |
npm ci
   |
Frontend tests
   |
Set up pack
   |
build-frontend.ps1
   |
Azure OIDC login
   |
deploy-frontend.ps1
```

### Git SHA artifact identity

The frontend build uses:

```text
${{ github.sha }}
```

as the image tag.

The backend and frontend jobs run within the same CI/CD workflow and use the same workflow commit SHA as their artifact identifier.

This gives the application artifacts a traceable relationship to source control:

```text
Git commit
    |
    +-- backend:<Git SHA>
    |
    `-- frontend:<Git SHA>
```

---

## 8.8 GitHub Actions authentication and RBAC

Azure authentication uses GitHub Actions OIDC rather than a stored Azure client secret.

The workflow requires:

```text
AZURE_CLIENT_ID
AZURE_TENANT_ID
AZURE_SUBSCRIPTION_ID
```

For the frontend build, it also requires:

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

The current repository therefore requires these six GitHub Actions secrets:

```text
AZURE_CLIENT_ID
AZURE_SUBSCRIPTION_ID
AZURE_TENANT_ID
VITE_API_SCOPE
VITE_ENTRA_CLIENT_ID
VITE_ENTRA_TENANT_ID
```

### Container Apps RBAC

`scripts/setup-github-actions.ps1` assigns the GitHub Actions identity access to both Container Apps.

The backend and frontend role assignments are separate:

```text
GitHub Actions identity
        |
        +-- Backend Container App
        |
        `-- Frontend Container App
```

This allows GitHub Actions to update the image deployed to each Container App without assigning broader permissions than required for the deployment workflow.

---

## 8.9 Workflow execution policy

The CI/CD workflow supports:

```yaml
workflow_dispatch:
```

for manual execution.

Pushes to `main` also trigger CI/CD, except when all changed files are excluded by the configured `paths-ignore` rules.

In particular, changes confined to:

```text
.github/**
```

do not trigger a full application build and deployment automatically.

This avoids expensive Backend and Frontend Buildpacks builds when only GitHub workflow definitions are being maintained.

When a workflow-only change itself must be validated, run CI/CD manually with `workflow_dispatch`.

---

## 8.10 Extend supply chain security to the frontend

Step 7 established the OCI image as the security assessment boundary for the Spring Boot backend.

Because the frontend is now also an OCI image, the same model can be applied without introducing a frontend-specific security scanning mechanism.

The Security Scan workflow is:

```text
.github/workflows/security-scan.yml
```

It remains manually triggered with:

```text
workflow_dispatch
```

and uses a matrix:

```yaml
strategy:
  fail-fast: false
  matrix:
    image_repository:
      - backend
      - frontend
```

GitHub Actions therefore executes the same security assessment logic for both OCI repositories.

Conceptually:

```text
Security Scan
     |
     +-- backend
     |      |
     |     Syft
     |      |
     |     SBOM
     |      |
     |     Grype
     |
     `-- frontend
            |
           Syft
            |
           SBOM
            |
           Grype
```

`fail-fast: false` allows one repository scan to continue even if the other repository scan fails.

---

## 8.11 Select the security scan target

The Security Scan accepts an optional:

```text
image_tag
```

### Scan a specific Git commit

Supply a full 40-character lowercase Git commit SHA.

The workflow scans:

```text
backend:<SHA>
frontend:<SHA>
```

This is appropriate when re-assessing the OCI artifacts corresponding to a specific application revision.

### Scan the latest images

Leave `image_tag` empty.

Each matrix job resolves the latest tag currently present in its ACR repository:

```text
backend  -> latest backend repository tag
frontend -> latest frontend repository tag
```

This mode is useful for routine assessment of the latest OCI artifact currently available for each application component.

The two repositories are resolved independently.

---

## 8.12 Resolve immutable OCI artifacts

Security assessment does not ultimately rely only on the mutable image tag.

For each repository and tag, the workflow resolves the OCI digest:

```text
backend:<tag>
      |
      v
backend@sha256:...

frontend:<tag>
      |
      v
frontend@sha256:...
```

Syft scans the digest-qualified image reference.

This preserves the Step 7 principle that a security report must identify the exact OCI artifact that was assessed.

---

## 8.13 Generate SBOMs and vulnerability reports

For each Backend and Frontend image, Syft generates:

```text
sbom.syft.json
sbom.spdx.json
```

Grype evaluates the Syft SBOM and generates:

```text
grype-report.json
```

The workflow also creates:

```text
scan-metadata.json
```

containing information such as:

- GitHub repository;
- image tag;
- image reference;
- OCI digest;
- scan timestamp.

The GitHub Actions Summary provides aggregate counts for:

```text
Critical
High
Medium
Low
Negligible
Unknown
```

The detailed reports remain in private Azure Blob Storage.

---

## 8.14 Private security report storage

Reports are stored under repository-specific prefixes:

```text
backend/<tag>/
    sbom.syft.json
    sbom.spdx.json
    grype-report.json
    scan-metadata.json

frontend/<tag>/
    sbom.syft.json
    sbom.spdx.json
    grype-report.json
    scan-metadata.json
```

This keeps backend and frontend findings separate while using the same report container and security workflow.

Step 8 validation confirmed successful security scanning for both Backend and Frontend OCI images.

---

## 8.15 Migration cleanup

After the frontend deployment moved from Azure Static Web Apps to Azure Container Apps, obsolete configuration was removed.

### Obsolete frontend scripts

The former ACA-specific script names were removed:

```text
scripts/build-frontend-acae.ps1
scripts/deploy-frontend-acae.ps1
```

The consolidated scripts are:

```text
scripts/build-frontend.ps1
scripts/deploy-frontend.ps1
```

Repository references to the removed script names were also cleaned up.

### Obsolete GitHub Secrets

The following GitHub Secrets were removed:

```text
SWA_DEPLOYMENT_TOKEN
ENTRA_TENANT_ID
```

`SWA_DEPLOYMENT_TOKEN` is no longer required because the frontend is no longer deployed to Azure Static Web Apps.

`ENTRA_TENANT_ID` is no longer required as a GitHub Secret.

The `ENTRA_TENANT_ID` environment-variable concept still exists where required by backend deployment and runtime configuration. Removing the GitHub Secret does not mean that the backend tenant configuration itself was removed.

---

## 8.16 GitHub Actions Node.js 24 compatibility

GitHub deprecated the Node.js 20 runtime used by older JavaScript Actions.

The workflows originally used:

```text
azure/login@v2
```

which produced a GitHub Actions Node.js 20 deprecation warning.

All Azure Login usages were upgraded to:

```text
azure/login@v3
```

including:

```text
.github/workflows/cicd.yml
.github/workflows/security-scan.yml
```

After the update:

- Backend CI/CD succeeded;
- Frontend CI/CD succeeded;
- Security Scan succeeded;
- the Node.js 20 Azure Login warning was no longer observed.

---

## 8.17 Verification checklist

Before considering Step 8 complete, verify the following.

### Frontend OCI build

- [ ] `pack build` successfully creates the frontend OCI image.
- [ ] The configured Paketo builder is digest-pinned.
- [ ] The Vite application is built inside the Buildpacks lifecycle.
- [ ] The expected Git/build version is embedded.

### Frontend runtime

- [ ] NGINX starts on port `8080`.
- [ ] React static content is served.
- [ ] SPA routing falls back to `index.html`.
- [ ] `/api/` is proxied to `BACKEND_URL`.
- [ ] Browser API requests use the frontend origin.

### Azure deployment

- [ ] The frontend image is stored in Azure Container Registry.
- [ ] Azure Container Apps can pull the image using managed identity.
- [ ] The Frontend Container App has external HTTPS ingress.
- [ ] The frontend is running the expected OCI image.

### Authentication and application behavior

- [ ] Microsoft Entra ID sign-in succeeds.
- [ ] Authenticated Fortune retrieval succeeds.
- [ ] Fortune creation succeeds.
- [ ] Fortune deletion succeeds.

### CI/CD

- [ ] Backend CI/CD succeeds.
- [ ] Frontend CI/CD succeeds.
- [ ] GitHub Actions uses OIDC for Azure authentication.
- [ ] `azure/login@v3` runs without the Node.js 20 deprecation warning.
- [ ] The Git commit SHA is used as the CI/CD image tag.

### Software supply chain security

- [ ] Security Scan starts Backend and Frontend matrix jobs.
- [ ] Backend SBOM generation succeeds.
- [ ] Frontend SBOM generation succeeds.
- [ ] Backend Grype scan succeeds.
- [ ] Frontend Grype scan succeeds.
- [ ] Security scan summaries are generated.
- [ ] Reports are stored under separate Backend and Frontend Blob prefixes.

### Cleanup

- [ ] No repository references remain to `build-frontend-acae.ps1`.
- [ ] No repository references remain to `deploy-frontend-acae.ps1`.
- [ ] `SWA_DEPLOYMENT_TOKEN` is no longer registered as a GitHub Secret.
- [ ] `ENTRA_TENANT_ID` is no longer registered as a GitHub Secret unless a future workflow explicitly requires it.

---

## Troubleshooting

### Frontend image is not found locally

Build the image before running the deployment script:

```powershell
.\scripts\build-frontend.ps1
```

Make sure the build and deployment scripts resolve the same image tag.

### Frontend cannot call the backend

Verify:

```text
BACKEND_URL
```

on the Frontend Container App.

Then confirm the NGINX `/api/` proxy configuration.

Do not embed the Azure backend URL into the browser bundle when same-origin `/api` routing is intended.

### Browser requests receive a backend CORS error

Verify the NGINX proxy configuration, especially:

```nginx
proxy_set_header Origin "";
```

The browser should call `/api/...` on the frontend origin and NGINX should perform the server-side backend request.

### Authentication configuration is missing

Remember that:

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

are Vite build-time settings.

Changing only the running Container App environment does not rewrite values already embedded into built JavaScript assets.

Rebuild the frontend OCI image after changing these values.

### Security Scan cannot find an image

For an explicitly supplied SHA, verify that both of the following tags exist if both matrix jobs are expected to succeed:

```text
backend:<SHA>
frontend:<SHA>
```

When `image_tag` is empty, each repository resolves its own latest tag.

### Security Scan fails to access ACR

Verify:

- GitHub OIDC authentication;
- Azure RBAC assignments;
- ACR access-token acquisition;
- the resolved repository name and tag.

### Security report upload fails

Verify access to the private security report Storage Account and container.

The upload uses Azure authentication rather than storage-account keys.

---

## Related files

Step 8 primarily uses or introduces:

```text
.github/workflows/cicd.yml
.github/workflows/security-scan.yml
config/dev.psd1
frontend/nginx.conf
frontend/project.toml
frontend/src/App.tsx
infra/modules/frontend-container-app.bicep
scripts/build-frontend.ps1
scripts/deploy-frontend.ps1
scripts/setup-github-actions.ps1
```

The Azure SQL configuration change made during the same development period is not part of the Step 8 frontend-containerization scope.

---

## Outcome

After Step 8, both major application components use a consistent OCI-centered deployment model:

```text
Source
  |
  +-----------------------+
  |                       |
Backend                 Frontend
  |                       |
Buildpacks              Buildpacks
  |                       |
OCI image               OCI image
  |                       |
  +-----------+-----------+
              |
              v
     Azure Container Registry
              |
       +------+------+
       |             |
       v             v
 Backend ACA    Frontend ACA
       |             |
       +------+------+
              |
              v
       Syft / Grype
```

The frontend is no longer outside the container security boundary.

Build, deployment, artifact identity, Azure authentication, and OCI security assessment are now aligned across both the Spring Boot backend and React/Vite frontend.

This completes the frontend containerization and Azure Container Apps migration introduced in Step 8.
