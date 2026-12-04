# アーキテクチャ

このドキュメントでは、`spring-azure-serverless-demo` の現在のアーキテクチャを説明します。Roadmap各Stepにおける実装履歴は `docs/stepNN-*.md` に分けて記録します。

## アーキテクチャ概要

```text
Browser
  | HTTPS
  v
Frontend Azure Container App
  |
  | NGINX
  |-- /      -> React + Vite 静的コンテンツ
  `-- /api/* -> Backend Azure Container App
                    |
                    | Spring Boot / Spring Security
                    |-- JWT検証
                    |-- access_as_user
                    `-- Fortune.Admin
                    |
                    | ユーザー割り当てマネージドID
                    v
              Azure SQL Database
                    |
                    `-- dbo.fortunes
```

FrontendとBackendは、どちらもCloud Native BuildpacksでOCIイメージ化し、Azure Container Registryへ保存してAzure Container Appsへデプロイします。Step 8では、Frontendのデプロイ経路をAzure Static Web AppsからAzure Container Appsへ移行しました。

## Frontend

FrontendはReact、Vite、TypeScriptで実装しています。Cloud Native BuildpacksでFrontend OCIイメージを作成し、NGINXが生成済みVite AssetをPort `8080`で配信します。

NGINXはsame-originの`/api/*` Requestも、Runtime環境変数`BACKEND_URL`を使用してBackendへProxyします。そのため、デプロイ済みBackendのHostnameをBrowser JavaScriptへ埋め込みません。

ViteにはBuild時に次のMicrosoft Entra ID設定を渡します。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
VITE_BUILD_VERSION
```

デプロイ用Buildでは、Browserがsame-originの`/api`を使用するため、`VITE_API_BASE_URL`は意図的に空にします。

## Frontend認証

ReactはMSALを使用し、PKCE付きAuthorization Code FlowでMicrosoft Entra IDへ直接User認証を行います。React SPAはPublic Clientであり、Client Secretを保持しません。

現在のIdentity設計では、2つのSingle-tenant App Registrationを使用します。

```text
React SPA App Registration
  |-- SPA Redirect URI
  `-- access_as_userへのDelegated Permission

Backend API App Registration
  |-- Application ID URI
  |-- access_as_user Delegated Scope
  |-- Fortune.Admin App Role
  `-- Service Principal
```

Frontend Hostingは認証境界ではありません。Spring SecurityがProtected Backend Requestを独立して認証・認可します。

## Backend

BackendはAzure Container Apps上で動作するSpring Boot Applicationです。現在のFortune APIは次のとおりです。

```text
GET    /api/fortune
GET    /api/admin/fortunes
POST   /api/admin/fortunes
DELETE /api/admin/fortunes/{id}
```

Spring SecurityはBackendをOAuth 2.0 Resource Serverとして構成します。Microsoft Entra ID Access Tokenを検証し、Delegated API Accessには`access_as_user`、管理操作には`Fortune.Admin`を要求します。FrontendのUI表示制御はUXのための制御であり、Backendの認可を置き換えるものではありません。

## データアクセス

Backendは`resource`と`database`の2つのSpring Profileをサポートします。`database` ProfileではAzure SQL Databaseを使用し、Fortuneのランダム取得、一覧、追加、削除を行います。

デプロイ済みBackendはユーザー割り当てマネージドIDでAzure SQLへ認証します。End UserのIdentityはDatabaseへ伝播しません。Application Identityには、現在のFortune機能に必要なDatabase Permissionだけを付与します。

詳細は`docs/step04-data-access.md`を参照してください。

## OCI Artifactモデル

FrontendとBackendの両方をOCI Artifactとして扱います。

```text
Backend source  -> Cloud Native Buildpacks -> backend:<tag>  -> ACR -> Backend Container App
Frontend source -> Cloud Native Buildpacks -> frontend:<tag> -> ACR -> Frontend Container App
```

Local BuildではGit由来のTagを使用し、GitHub ActionsではBackend / FrontendともFull `${{ github.sha }}`をImage Tagとして使用します。Builder Imageは環境設定でDigest固定します。

## Azure Container Registry

Azure Container RegistryにはBackend / Frontend双方のOCI Imageを保存します。Container AppsはRegistry PasswordではなくManaged Identityを使用してImageを取得します。

両ComponentがOCI Artifactになったことで、独立したSecurity Scan WorkflowからSyft / Grypeを使って双方を評価できます。

## CORSとReverse Proxyの境界

デプロイ済み構成では、BrowserのAPI CallはFrontend Container Appへのsame-origin Requestです。NGINXが`/api/*`を`BACKEND_URL`へForwardし、Server-sideのBackend Requestを作る前にBrowserの`Origin` Headerを除去します。

Local React DevelopmentではFrontendとSpring Bootを別Originで実行するため、Backend CORS設定で`http://localhost:5173`や`http://localhost:4173`など想定するLocal Originを許可します。CORSは認証・認可の仕組みではありません。

## Infrastructure as Code

Azure Infrastructureは`infra/`配下のBicepで定義します。現在の主要Resourceは次のとおりです。

- Resource Group
- Azure Container Registry
- Azure Container Apps Environment
- Backend Azure Container App
- Frontend Azure Container App
- ユーザー割り当てマネージドID
- Azure SQL Resource
- Security Report用Private Azure Blob Storage

環境固有の非Secret値は`config/dev.psd1`へ集約します。

## CI/CDアーキテクチャ

GitHub Actionsでは同じWorkflow CommitからBackend / Frontend Jobを分けて実行します。

```text
Git commit SHA
  |-- Backend tests  -> Buildpacks -> backend:<SHA>  -> ACR -> Backend Container App
  `-- Frontend tests -> Buildpacks -> frontend:<SHA> -> ACR -> Frontend Container App
```

GitHub Actionsは専用のユーザー割り当てマネージドIDとOIDC Federationを使用してAzureへ認証します。GitHubに長期Azure Client Secretは保存しません。Deployment IdentityにはACRと2つのContainer Appに対するResource-scope Permissionを付与します。

CI/CD IdentityはApplication Runtime Identityから分離し、Azure SQL Database Permissionは付与しません。

## Software Supply Chain Security

独立した`.github/workflows/security-scan.yml`はApplicationを再Buildせず、ACRに存在するOCI ImageをScanします。Matrixで`backend`と`frontend`へ同じSyft / Grype Processingを適用します。

```text
ACR OCI image
  -> TagをOCI Digestへ解決
  -> Syft SBOM
  -> Grype脆弱性評価
  -> Private Azure Blob Storage Report
```

`image_tag`を指定した場合は両RepositoryのそのTagを評価します。空の場合はBackend / Frontendそれぞれで最新Image Tagを独立して解決します。詳細ReportはPrivate Storageに保存し、GitHub Actions SummaryにはSeverity件数のみを表示します。

## Tenant境界

Azure Subscription ResourceとMicrosoft Entra ID Application Resourceは独立したLifecycleを持てます。

```text
Azure Subscription Tenant
  |-- Azure Container Apps
  |-- Azure Container Registry
  |-- Azure SQL Database
  |-- Security-report Blob Storage
  |-- Runtime Managed Identities
  `-- GitHub Actions Managed Identity + Federated Credential

Authentication Tenant
  |-- React SPA App Registration
  |-- Backend API App Registration
  `-- Backend API Service Principal
```

Authentication TenantがUser Access Tokenを発行し、Azure Subscription TenantがApplication ResourceとDeployment / Runtime Identityを保持します。

## Localアーキテクチャ

Browserを使用したLocal Developmentは次の構成です。

```text
Browser -> React/Vite localhost:5173 -> Spring Boot localhost:8080
```

BackendはDeveloper自身のMicrosoft Entra認証を使用してAzure SQLへ接続できます。また、Production相当のFrontend OCI ImageをLocalで実行し、NGINX Reverse Proxyの接続先をAzure上のBackendにする検証も可能です。

## セキュリティ境界

Architectureでは次のIdentity / Boundaryを分離します。

- **User Identity:** React/MSALがMicrosoft Entra ID Tokenを取得する。
- **Backend API Boundary:** Spring SecurityがJWTを検証し、Scope / Roleによる認可を行う。
- **Deployment Identity:** GitHub ActionsがOIDCとResource-scope Azure RBACを使用する。
- **Runtime / Data Identity:** BackendがAzure SQLにユーザー割り当てマネージドIDを使用し、Container AppsがACR Image PullにManaged Identityを使用する。

## 現在の管理操作Request Flow

```text
User
  -> Frontend Container App / NGINX
  -> React / MSAL
  -> Access Token付きsame-origin /api Request
  -> NGINX Reverse Proxy
  -> Backend Container App
  -> Spring Security
     |-- Token検証
     |-- access_as_userを要求
     `-- 管理操作ではFortune.Adminを要求
  -> FortuneManagementController
  -> FortuneManagementService
  -> DatabaseFortuneRepository
  -> Backend Runtime Managed Identity
  -> Azure SQL Database
```

## 関連ドキュメント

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
