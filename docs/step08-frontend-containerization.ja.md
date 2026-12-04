# Step 8: Cloud Native BuildpacksによるFrontendのContainer化

Step 8では、React/Vite FrontendをAzure Static Web AppsからAzure Container Appsへ移行し、Cloud Native Buildpacksを使用してOCI ImageとしてPackage化します。

これにより、Spring Boot Backendですでに確立しているContainerベースのApplication ModelをFrontendにも拡張します。BackendとFrontendの両方をOCI ImageとしてBuildし、Azure Container Registryへ保存し、Azure Container AppsへDeployし、同じSoftware Supply Chain Security Workflowによって評価できるようにします。

完成後のApplication Architectureは次のとおりです。

```text
Browser
   |
   | HTTPS
   v
Frontend Azure Container App
   |
   | NGINX
   |-- /          -> React/Vite Static Content
   |
   `-- /api/*     -> Backend Azure Container App
                         |
                         | Spring Boot
                         v
                    Azure SQL Database
```

Frontend ImageはDockerfileではなくCloud Native BuildpacksによってBuildします。

---

## 目標

このStepでは、次の状態を実現します。

- React/Vite FrontendをCloud Native BuildpacksでOCI Image化する。
- 生成されたStatic ContentをNGINXで配信する。
- Browserからはsame-originの`/api` Requestを使用する。
- NGINXからSpring Boot BackendへAPI RequestをReverse Proxyする。
- Frontend OCI ImageをAzure Container AppsへDeployする。
- BackendとFrontendの両方でAzure Container Registryを利用する。
- FrontendのBuildとDeployをGitHub Actionsで自動化する。
- Microsoft Entra ID設定をBuild-timeとRuntimeの責務に正しく分離する。
- Step 7で構築したSyft/Grype Security ScanをBackend OCI ImageだけでなくFrontend OCI Imageにも拡張する。
- Azure Static Web AppsによるDeployment Modelから残った不要なSecretやScriptを整理する。

---

## なぜFrontendをContainer化するのか

このStepより前では、BackendとFrontendで異なるDeployment Modelを使用していました。

```text
Backend
  Spring Boot
      |
      v
Cloud Native Buildpacks
      |
      v
OCI Image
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

この構成でもApplicationは動作しますが、FrontendはBackendで使用しているOCI Artifactの境界外にあります。

Step 8完了後は次の構成になります。

```text
Backend                           Frontend
   |                                  |
Buildpacks                         Buildpacks
   |                                  |
OCI Image                          OCI Image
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

これにより、FrontendもBackendと同じ次の性質を持ちます。

- TagとDigestで識別可能なOCI Artifact
- Azure Container Registryへの保存
- Azure Container AppsへのDeployment
- OCI Toolingとの互換性
- SyftによるSBOM生成
- Grypeによる脆弱性評価

FrontendのContainer化は、単にStatic Hostingを別Serviceへ置き換えることが目的ではありません。

BackendとFrontendの両方について、共通したArtifact境界と運用境界を確立することが目的です。

---

## Architectureと責務の境界

Step 8では、Browser向け設定、Image Build時の設定、Runtime Routingを明確に分離します。

### Build-time設定

Frontend Build時には、次のVite設定を渡します。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
VITE_BUILD_VERSION
```

Viteはこれらの値をBuild時に生成されるFrontend Assetへ組み込みます。

したがって、これらはNGINX ContainerのRuntime設定ではありません。

### Runtime設定

Backendの接続先は異なる扱いにします。

```text
BACKEND_URL
```

`BACKEND_URL`はFrontend Container AppにRuntime環境変数として渡され、NGINX Configurationから参照されます。

BrowserがBackend Hostnameを知る必要はありません。

実際のRequest Flowは次のとおりです。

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

Browserからはsame-origin Requestを維持しながら、Backend EndpointをRuntime Configurationとして管理できます。

---

## 前提条件

Step 8を開始する前に、それ以前のStepを完了していることを前提とします。

環境には次のResourceとToolが必要です。

- Azure Container Registry
- Azure Container Apps Environment
- Deploy済みSpring Boot Backend
- Microsoft Entra ID Application設定
- GitHub Actions OIDC Identity
- Cloud Native Buildpacks `pack` CLI
- Docker互換のLocal Image Runtime
- Step 7で構築したSyft / Grype Security Scan Workflow

Project設定は次のFileにあります。

```text
config/dev.psd1
```

Frontendに関連する主な設定は次のとおりです。

```text
AcrName
ContainerAppsEnvironmentName
FrontendBuilderImage
FrontendContainerAppName
```

Frontend BuilderはFloating TagではなくOCI Digestで固定します。

---

## 8.1 FrontendをContainer化できるように準備する

Frontendには次のFileを追加します。

```text
frontend/project.toml
frontend/nginx.conf
```

### Buildpacks Project設定

`frontend/project.toml`でCloud Native Buildpacks Projectを定義します。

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

Localの`node_modules`および`dist`はBuildpacksのBuild Contextから除外します。

Node.js BuildpackはFrontendの`build` Scriptを実行し、OCI ImageのBuild Process内でViteの`dist`を生成します。

---

## 8.2 NGINXでFrontendを配信する

Build後のFrontendはStatic Vite Applicationです。

NGINXは次のDirectoryから生成済みContentを配信します。

```text
/workspace/dist
```

Listen Portは次のとおりです。

```text
8080
```

Azure Container AppのIngressも同じTarget Portを使用します。

主要なServer設定は次のとおりです。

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

### SPA Routing

次の設定によってReact Single Page ApplicationのFallbackを実現します。

```nginx
try_files $uri $uri/ /index.html;
```

実Fileに対応しないRouteへのRequestは`index.html`へFallbackします。

### API Reverse Proxy

次のPathへのRequestは、

```text
/api/
```

`BACKEND_URL`へForwardします。

そのため、Frontend JavaScriptにAzure Container Apps BackendのHostnameを埋め込まず、same-originのAPI URLを使用できます。

### Origin Headerの扱い

Step 8の検証では、Browserの`Origin` HeaderをBackendへそのままForwardした場合、新しいFrontend Container App OriginがBackendのCORS Policyによって拒否されることを確認しました。

このため、NGINX ProxyではBrowser由来の`Origin` Headerを削除します。

```nginx
proxy_set_header Origin "";
```

BrowserはFrontendとsame-originで通信し、NGINXがServer-sideでBackendへRequestします。

---

## 8.3 Frontend OCI ImageをBuildする

Buildには次のScriptを使用します。

```text
scripts/build-frontend.ps1
```

例:

```powershell
.\scripts\build-frontend.ps1
```

ScriptはEnvironment固有のProject設定を読み込みます。

```text
config/dev.psd1
```

生成するImageは次の形式です。

```text
<acr>.azurecr.io/frontend:<build-version>
```

### Build Version

`-BuildVersion`を指定した場合、その値をOCI Image Tagとして使用します。

GitHub ActionsではFull Git Commit SHAを指定します。

```text
${{ github.sha }}
```

Local BuildでBuild Versionを明示しなかった場合、現在のShort Git SHAからTagを決定します。

Local Working Treeに未Commitの変更が存在する場合は、Tagに`-dirty`を付加します。

### Build Metadata

OCI ImageをBuildする前に、Scriptは一時的に次のFileを生成します。

```text
frontend/public/version.json
```

このFileにはBuild Versionを保存します。

Image Build完了後にFileを削除します。

### Buildpacksの実行

Buildでは、`FrontendBuilderImage`に設定されたBuilderを使用して`pack build`を実行します。

Build時には次の値を渡します。

```text
VITE_API_BASE_URL=
VITE_BUILD_VERSION=<build-version>
VITE_ENTRA_TENANT_ID=<tenant>
VITE_ENTRA_CLIENT_ID=<client>
VITE_API_SCOPE=<scope>
```

`VITE_API_BASE_URL`は意図的に空にしています。

Deploy後のApplicationはsame-originの`/api`経由でBackendへAccessするためです。

### Build Performance

Step 8の検証では、GitHub Actions上でFrontendのBuildpacks Buildにおよそ3分かかりました。

Step 8ではこれを現在のBaselineとして受け入れます。

Cloud Native BuildpacksにはEphemeralなCI Environment向けのCache戦略もありますが、このStepではCache最適化を導入しません。

Artifact Modelを変更する前に、実際のBuild Phaseごとの時間を計測し、必要になった時点でPerformance Optimizationを検討します。

---

## 8.4 Frontend ImageをDeployする

Deploymentには次のScriptを使用します。

```text
scripts/deploy-frontend.ps1
```

例:

```powershell
.\scripts\deploy-frontend.ps1
```

Scriptは次の処理を行います。

1. Image Tagを決定する。
2. 対象ImageがLocal Docker Image Storeに存在することを確認する。
3. Azure Container RegistryへSign-inする。
4. Frontend OCI ImageをACRへPushする。
5. Frontend Azure Container Appを新しいImageへUpdateする。
6. Container AppのFQDNと実際のImageを表示する。

Image形式は次のとおりです。

```text
<acr>.azurecr.io/frontend:<tag>
```

BuildとDeploymentの責務は明確に分離されています。

```text
build-frontend.ps1
        |
        | pack build
        v
Local OCI Image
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

Frontend Infrastructureは次のBicep Moduleで定義します。

```text
infra/modules/frontend-container-app.bicep
```

Container Appの主な設定は次のとおりです。

```text
External Ingress: true
Target Port:      8080
Transport:        HTTP
Allow Insecure:   false
Revision Mode:    Single
CPU:              0.25
Memory:           0.5 GiB
Min Replicas:     0
Max Replicas:     1
```

### ACR Authentication

Frontend Container AppにはUser-assigned Managed Identityを割り当てます。

同じIdentityをAzure Container RegistryからのImage Pull Authenticationにも使用します。

Application ConfigurationへACR Passwordを埋め込む必要はありません。

### Backend Routing

Container Appは次のRuntime環境変数を渡します。

```text
BACKEND_URL
```

NGINXは`/api/` RequestをForwardするときにこの値を使用します。

これはFrontend BundleへBuild時に組み込まれるVite設定とは意図的に分離されています。

---

## 8.6 Application Behaviorを検証する

DeployしたFrontend Container AppのFQDNからApplicationを検証します。

少なくとも次のUser Flowを確認します。

1. React Applicationが表示される。
2. Microsoft Entra ID Sign-inが成功する。
3. Authentication後にFortuneを取得できる。
4. Fortuneを追加できる。
5. Fortuneを削除できる。
6. `/api` RequestがFrontend Originを経由してRoutingされる。
7. 想定したBuild VersionがFrontendに表示される。

これはBackend APIを直接呼び出す単機能のSmoke Testではなく、Deploy済みFrontendを入口としたApplication Levelの検証です。

---

## 8.7 Frontend CI/CDを自動化する

Frontendは次のWorkflowへ統合します。

```text
.github/workflows/cicd.yml
```

Frontend Jobでは次を使用します。

```text
actions/checkout@v7
actions/setup-node@v6
docker/setup-docker-action@v5
buildpacks/github-actions/setup-pack@v6.2.1
azure/login@v3
```

Frontend BuildではNode.js 24を使用します。

Workflowの流れは次のとおりです。

```text
Checkout
   |
Set up Node.js 24
   |
Set up Docker
   |
npm ci
   |
Frontend Tests
   |
Set up pack
   |
build-frontend.ps1
   |
Azure OIDC Login
   |
deploy-frontend.ps1
```

### Git SHAによるArtifact Identity

Frontend Buildでは次の値をImage Tagとして使用します。

```text
${{ github.sha }}
```

Backend JobとFrontend Jobは同じCI/CD Workflow内で実行され、同じWorkflow Commit SHAをArtifact Identifierとして使用します。

Source ControlとArtifactの関係は次のようになります。

```text
Git Commit
    |
    +-- backend:<Git SHA>
    |
    `-- frontend:<Git SHA>
```

---

## 8.8 GitHub Actions AuthenticationとRBAC

AzureへのAuthenticationには、保存されたAzure Client SecretではなくGitHub Actions OIDCを使用します。

Workflowには次のGitHub Actions Secretsが必要です。

```text
AZURE_CLIENT_ID
AZURE_TENANT_ID
AZURE_SUBSCRIPTION_ID
```

Frontend Buildにはさらに次のSecretを使用します。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

したがって、現在Repositoryで必要なGitHub Actions Secretsは次の6個です。

```text
AZURE_CLIENT_ID
AZURE_SUBSCRIPTION_ID
AZURE_TENANT_ID
VITE_API_SCOPE
VITE_ENTRA_CLIENT_ID
VITE_ENTRA_TENANT_ID
```

### Container Apps RBAC

`scripts/setup-github-actions.ps1`は、GitHub Actions IdentityへBackendとFrontend両方のContainer Appに対するAccessを設定します。

Role AssignmentはBackendとFrontendで分離します。

```text
GitHub Actions Identity
        |
        +-- Backend Container App
        |
        `-- Frontend Container App
```

これにより、Deployment Workflowで必要なContainer App Image Updateを可能にしながら、不要に広い権限を割り当てることを避けます。

---

## 8.9 Workflow実行Policy

CI/CD Workflowは次をサポートします。

```yaml
workflow_dispatch:
```

これにより手動実行できます。

`main`へのPushでもCI/CDは起動しますが、変更されたFileがすべて`paths-ignore`で除外される場合は実行しません。

特に、

```text
.github/**
```

だけの変更では、Application全体のBuildとDeploymentを自動実行しません。

Workflow DefinitionだけのMaintenanceによって、BackendとFrontendのBuildpacks Buildを不要に実行することを避けるためです。

Workflow自体の変更を検証する必要がある場合は、`workflow_dispatch`からCI/CDを手動実行します。

---

## 8.10 Software Supply Chain SecurityをFrontendへ拡張する

Step 7では、Spring Boot BackendについてOCI ImageをSecurity Assessment Boundaryとして定義しました。

Step 8ではFrontendもOCI Imageになったため、Frontend専用のSecurity Scan方式を新しく作る必要はありません。

同じOCI Security ModelをFrontendにも適用します。

Security Scan Workflowは次のFileです。

```text
.github/workflows/security-scan.yml
```

Workflowは引き続き、

```text
workflow_dispatch
```

による手動実行です。

Scan対象はMatrixで定義します。

```yaml
strategy:
  fail-fast: false
  matrix:
    image_repository:
      - backend
      - frontend
```

これによって同じSecurity Assessment LogicをBackendとFrontendの両方へ適用します。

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

`fail-fast: false`により、一方のRepository Scanが失敗しても、もう一方のScanを途中でCancelしません。

---

## 8.11 Security Scan対象を選択する

Security Scanでは、次の入力を任意で指定できます。

```text
image_tag
```

### 特定Git CommitをScanする

40文字のLowercase Full Git Commit SHAを指定します。

Workflowは次のImageをScanします。

```text
backend:<SHA>
frontend:<SHA>
```

特定Application Revisionに対応するOCI Artifactを再評価する場合に使用します。

### 最新ImageをScanする

`image_tag`を空欄にします。

各Matrix Jobは、それぞれのACR Repository上に存在する最新Tagを解決します。

```text
backend  -> Backend Repositoryの最新Tag
frontend -> Frontend Repositoryの最新Tag
```

各Application Componentの最新OCI Artifactを日常的に評価する場合に使用します。

BackendとFrontendのRepositoryは独立して最新Tagを解決します。

---

## 8.12 Immutable OCI Artifactを特定する

Security Assessmentでは、最終的に変更可能なImage Tagだけには依存しません。

各RepositoryとTagについてOCI Digestを解決します。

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

SyftにはDigest付きImage Referenceを渡します。

これによりStep 7で定義した、

> どのOCI Artifactを評価したのかを明確にする

という原則をFrontendにも維持できます。

---

## 8.13 SBOMとVulnerability Reportを生成する

BackendとFrontendそれぞれについて、Syftは次のFileを生成します。

```text
sbom.syft.json
sbom.spdx.json
```

GrypeはSyft SBOMを評価し、次を生成します。

```text
grype-report.json
```

さらにWorkflowは次を生成します。

```text
scan-metadata.json
```

Metadataには次の情報を含めます。

- GitHub Repository
- Image Tag
- Image Reference
- OCI Digest
- Scan Timestamp

GitHub Actions Summaryには次のSeverityごとの集計件数を表示します。

```text
Critical
High
Medium
Low
Negligible
Unknown
```

詳細ReportはPrivate Azure Blob Storageに保存します。

---

## 8.14 Private Security Report Storage

ReportはRepositoryごとのPrefixへ保存します。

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

これにより、同じSecurity WorkflowとReport Containerを使いながら、BackendとFrontendのSecurity Findingsを明確に分離できます。

Step 8の実動検証では、Backend OCI ImageとFrontend OCI Imageの両方についてSecurity Scanが正常終了することを確認しました。

---

## 8.15 Migration Cleanup

Frontend DeploymentをAzure Static Web AppsからAzure Container Appsへ移行したため、不要になった構成を整理します。

### 不要になったFrontend Script

旧ACAE専用Scriptは削除しました。

```text
scripts/build-frontend-acae.ps1
scripts/deploy-frontend-acae.ps1
```

統合後は次を使用します。

```text
scripts/build-frontend.ps1
scripts/deploy-frontend.ps1
```

Repository内に残っていた旧Script名への参照も削除しました。

### 不要になったGitHub Secrets

次のGitHub Secretsを削除しました。

```text
SWA_DEPLOYMENT_TOKEN
ENTRA_TENANT_ID
```

FrontendをAzure Static Web AppsへDeployしなくなったため、`SWA_DEPLOYMENT_TOKEN`は不要です。

`ENTRA_TENANT_ID`もGitHub Secretとしては不要になりました。

ただし、Backend DeploymentやRuntime Configurationで必要となる`ENTRA_TENANT_ID`という環境変数の概念自体を廃止したわけではありません。

ここで削除したのはGitHub Actions Secretとしての`ENTRA_TENANT_ID`です。

---

## 8.16 GitHub ActionsのNode.js 24対応

GitHub Actionsでは、旧JavaScript Actionが使用していたNode.js 20 RuntimeがDeprecatedになりました。

Workflowでは当初、

```text
azure/login@v2
```

を使用していたため、Node.js 20 Deprecation Warningが発生しました。

すべてのAzure Loginを次へUpgradeしました。

```text
azure/login@v3
```

対象は次のWorkflowです。

```text
.github/workflows/cicd.yml
.github/workflows/security-scan.yml
```

更新後、次を確認しました。

- Backend CI/CDが正常終了する。
- Frontend CI/CDが正常終了する。
- Security Scanが正常終了する。
- Azure Loginに関するNode.js 20 Warningが発生しない。

---

## 8.17 検証Checklist

Step 8完了前に次を確認します。

### Frontend OCI Build

- [ ] `pack build`でFrontend OCI Imageを正常に生成できる。
- [ ] Paketo BuilderがDigestで固定されている。
- [ ] Buildpacks Lifecycle内でVite ApplicationがBuildされる。
- [ ] 想定したGit / Build Versionが組み込まれる。

### Frontend Runtime

- [ ] NGINXがPort `8080`で起動する。
- [ ] React Static Contentが表示される。
- [ ] SPA Routingが`index.html`へFallbackする。
- [ ] `/api/`が`BACKEND_URL`へProxyされる。
- [ ] BrowserのAPI RequestがFrontend Originを使用する。

### Azure Deployment

- [ ] Frontend ImageがAzure Container Registryに保存される。
- [ ] Azure Container AppsがManaged IdentityでImageをPullできる。
- [ ] Frontend Container AppにExternal HTTPS Ingressが設定されている。
- [ ] Frontendが想定したOCI Imageで動作している。

### AuthenticationとApplication Behavior

- [ ] Microsoft Entra ID Sign-inが成功する。
- [ ] Authentication後にFortuneを取得できる。
- [ ] Fortuneを追加できる。
- [ ] Fortuneを削除できる。

### CI/CD

- [ ] Backend CI/CDが成功する。
- [ ] Frontend CI/CDが成功する。
- [ ] Azure AuthenticationにGitHub Actions OIDCを使用する。
- [ ] `azure/login@v3`がNode.js 20 Deprecation Warningなしで動作する。
- [ ] CI/CD OCI Image TagとしてGit Commit SHAを使用する。

### Software Supply Chain Security

- [ ] Security ScanでBackendとFrontendのMatrix Jobが起動する。
- [ ] Backend SBOM生成が成功する。
- [ ] Frontend SBOM生成が成功する。
- [ ] Backend Grype Scanが成功する。
- [ ] Frontend Grype Scanが成功する。
- [ ] Security Scan Summaryが生成される。
- [ ] BackendとFrontendそれぞれのBlob PrefixへReportが保存される。

### Cleanup

- [ ] `build-frontend-acae.ps1`への参照がRepositoryに残っていない。
- [ ] `deploy-frontend-acae.ps1`への参照がRepositoryに残っていない。
- [ ] `SWA_DEPLOYMENT_TOKEN`がGitHub Secretに残っていない。
- [ ] 将来のWorkflowで明示的に必要とならない限り、`ENTRA_TENANT_ID`がGitHub Secretに残っていない。

---

## Troubleshooting

### Frontend ImageがLocalに存在しない

Deployment Scriptを実行する前にImageをBuildします。

```powershell
.\scripts\build-frontend.ps1
```

Build ScriptとDeployment Scriptが同じImage Tagを解決していることも確認します。

### FrontendからBackendへ接続できない

Frontend Container Appの次の設定を確認します。

```text
BACKEND_URL
```

次にNGINXの`/api/` Proxy設定を確認します。

same-origin `/api` Routingを使用する場合は、Azure Backend URLをBrowser Bundleへ直接埋め込まないでください。

### Browser RequestがBackend CORS Errorになる

NGINX Proxy設定、特に次を確認します。

```nginx
proxy_set_header Origin "";
```

BrowserはFrontend Originの`/api/...`を呼び出し、NGINXがServer-sideでBackend Requestを行う構成にします。

### Authentication設定が反映されない

次の値はViteのBuild-time設定です。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

実行中のContainer App Environmentだけを変更しても、すでにBuildされたJavaScript Asset内の値は変更されません。

値を変更した場合はFrontend OCI Imageを再Buildします。

### Security ScanでImageが見つからない

SHAを明示指定した場合、両方のMatrix Jobを成功させるには次のTagが存在することを確認します。

```text
backend:<SHA>
frontend:<SHA>
```

`image_tag`が空欄の場合は、各Repositoryについて独立して最新Tagを解決します。

### Security ScanがACRへAccessできない

次を確認します。

- GitHub OIDC Authentication
- Azure RBAC Assignment
- ACR Access Token取得
- 解決されたRepository名とTag

### Security ReportのUploadに失敗する

Private Security Report Storage AccountおよびContainerへのAccessを確認します。

UploadではStorage Account KeyではなくAzure Authenticationを使用します。

---

## 関連File

Step 8で主に使用または追加したFileは次のとおりです。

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

同じ開発期間中に実施したAzure SQL Configurationの変更は、Step 8のFrontend Containerization Scopeには含めません。

---

## 完了状態

Step 8完了後、Applicationの主要Componentは共通したOCI中心のDeployment Modelになります。

```text
Source
  |
  +-----------------------+
  |                       |
Backend                 Frontend
  |                       |
Buildpacks              Buildpacks
  |                       |
OCI Image               OCI Image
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

FrontendもContainer Security Boundaryの内側に入りました。

Build、Deployment、Artifact Identity、Azure Authentication、OCI Security Assessmentが、Spring Boot BackendとReact/Vite Frontendの両方で統一されています。

これでStep 8で実施するFrontend Container化とAzure Container Appsへの移行は完了です。
