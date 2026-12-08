# spring-azure-serverless-demo

Spring Boot Webアプリケーションを、Microsoft Azure上のサーバーレスアーキテクチャへ段階的に発展させるハンズオンプロジェクトです。

現在の実装では、以下を組み合わせています。

- ReactとVite
- NGINX
- Spring Boot
- Spring Boot Actuator
- Local診断用のBootUI GUI、REST API、MCP Server
- 検証済みMCP ClientとしてのJetBrains AI Assistant
- フロントエンドとバックエンドの両方をホストするAzure Container Apps
- Azure Container Registry
- Azure Blob Storage
- Azure SQL Database
- Microsoft Entra ID認証
- MSALを使用したReactの認証とアクセストークン取得
- Spring Security OAuth 2.0 Resource Server
- ユーザー割り当てマネージドID
- BicepによるInfrastructure as Code
- フロントエンドとバックエンド双方のOCIイメージを作成するCloud Native Buildpacks
- ソフトウェアインベントリとSBOM生成のためのSyft
- 脆弱性スキャンのためのGrype

ReactフロントエンドとSpring Bootバックエンドは、どちらもCloud Native BuildpacksでOCIイメージ化し、Azure Container Appsへデプロイします。NGINXはReact/Viteの静的コンテンツを配信し、same-originの`/api`リクエストを実行時にバックエンドへReverse Proxyします。

アプリケーションデータはAzure SQL Databaseに保存されます。デプロイされたバックエンドは、ユーザー割り当てマネージドIDを使用してデータベースにアクセスします。

このリポジトリは、学習、実験、およびアーキテクチャ検証を目的としています。本番環境で使用する前に、すべての設定を確認してください。

## 現在の実装

現在、アプリケーションは以下をサポートしています。

- MSALを介したMicrosoft Entra IDによるReact認証
- MSALによるバックエンドAPIアクセストークンの取得
- Spring SecurityによるJWT検証
- `access_as_user`スコープを介した委任APIアクセス
- `Fortune.Admin`アプリロールによるロールベースのAPI認可
- ロールに基づくFortune管理UIの表示制御
- Azure SQLを使用したFortuneの取得・一覧・追加・削除
- マネージドIDを使用したAzure SQLアクセスと最小権限のオブジェクト権限
- BicepによるAzureインフラストラクチャのデプロイ
- Cloud Native BuildpacksによるバックエンドとフロントエンドのOCIイメージ作成
- Digest固定のPaketo Builder設定
- NGINXによる静的フロントエンド配信と実行時`/api` Reverse Proxy
- Backend / Frontend双方のAzure Container Appsへのデプロイ
- 両OCIイメージのAzure Container Registryへの保存
- GitHub ActionsによるCI/CD
- GitHub OIDCを使用したAzure認証
- ACRおよび両Container Appに対するリソーススコープのAzure RBAC
- `config/dev.psd1`による環境固有の非シークレット設定
- CI/CDでのGit SHAによるOCIイメージ識別
- ACR上の既存OCIイメージを再ビルドせずに評価する独立したSecurity Scan
- MatrixによるBackend / Frontend双方のSecurity Scan
- Syft JSONおよびSPDX JSON形式のSBOM生成
- Syft SBOMを入力にしたGrype脆弱性レポート
- Azure Blob StorageへのSecurity Reportの非公開保存
- Severity件数だけに限定したGitHub Actions Summary
- Spring Boot ActuatorによるHealth、Metrics、Endpoint診断
- BootUI GUIによる診断とArchitecture Scan
- HTTPie + jqを使用したBootUI REST API診断
- JetBrains AI AssistantからBootUI MCP Serverへの接続
- `VersionController`のConstructor Injection化と専用MVC回帰テスト
- Backend全22テスト成功とArchitecture違反1件から0件への改善

## ロードマップ

### 完了

- [x] Step 1: BicepによるAzureインフラストラクチャのプロビジョニング
- [x] Step 2: ReactフロントエンドとAzure Static Web Appsの統合
- [x] Step 3: Microsoft Entra ID認証
- [x] Step 4: データアクセス
  - [x] Step 4.1: Azure SQL Databaseインフラストラクチャ
  - [x] Step 4.2: Azure SQLを使用したFortuneデータアクセス
  - [x] Step 4.3: Fortune管理
- [x] Step 5: Microsoft Entra IDによる認証と認可
- [x] Step 6: CI/CD
  - [x] Backend / Frontend自動テスト
  - [x] Backend OCIイメージのBuildとACRへのPush
  - [x] Step 6時点のFrontendをAzure Static Web AppsへDeploy
  - [x] GitHub OIDC認証とリソーススコープAzure RBAC
- [x] Step 7: Software Supply Chain Security / DevSecOps
  - [x] SyftによるSBOM生成
  - [x] Grypeによる脆弱性評価
  - [x] ACR上の既存OCIイメージをDigestで解決して再評価
  - [x] Private Azure Blob Storageへの詳細Report保存
  - [x] 脆弱性修正後の再スキャン
- [x] Step 8: Cloud Native BuildpacksによるFrontend Container化
  - [x] React/Vite FrontendをOCIイメージ化
  - [x] NGINXによる静的配信とsame-origin `/api` Reverse Proxy
  - [x] FrontendをAzure Container Appsへ移行
  - [x] Git SHAを使用したFrontend CI/CD
  - [x] GitHub Actions用Frontend Container App RBAC
  - [x] Backend / Frontend双方をSyft / Grype Security Scan対象化
  - [x] `azure/login@v3`へ更新
  - [x] 不要になったSWA Deployment Secretと旧Frontend Script名を整理
- [x] Step 9: Spring BootのLocal診断
  - [x] Spring Boot ActuatorによるHealth、Metrics、Mapping確認
  - [x] BootUI GUIとREST APIによる診断
  - [x] JetBrains AI AssistantからBootUI MCP Serverへ接続
  - [x] HTTPie + jqとCSRF対応によるArchitecture診断
  - [x] `VersionController`をField InjectionからConstructor Injectionへ改善
  - [x] Backend全22テスト成功
  - [x] BootUI Architecture違反を1件から0件へ改善

実装の詳細:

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

### 計画中

- [ ] Step 10: OpenTelemetryとApache SkyWalkingによるHTTP、Spring Boot、Azure SQLの可観測性
- [ ] Step 11: Azure OpenAI、RAG、およびAI処理のOpenTelemetry Trace
- [ ] Step 12: IDライフサイクル管理

今後のロードマップドキュメントは次の命名規則を使用します。

```text
docs/step10-observability.md
docs/step11-ai-rag.md
docs/step12-identity-lifecycle.md
```

## アーキテクチャ

```text
Browser
  |
  | HTTPS
  v
Frontend Azure Container App
  |
  | NGINX
  |-- /      -> React + Vite Static Content
  |
  `-- /api/* -> Backend Azure Container App
                    |
                    | Spring Boot REST API
                    | Spring Security
                    |-- JWT検証
                    `-- Fortune.Admin認可
                    |
                    | ユーザー割り当てマネージドID
                    v
              Azure SQL Database
                    |
                    `-- dbo.fortunes
```

ReactはMicrosoft Entra IDへのSign-inとBackend API向けAccess Token取得にMSALを使用します。Frontendはsame-originの`/api`を呼び出す際にAccess TokenをBearer Tokenとして送信します。

NGINXはReact/ViteのBuild済みFileを配信し、Runtime設定`BACKEND_URL`を使って`/api` RequestをSpring Boot BackendへForwardします。そのため、Backend HostnameをBrowser JavaScriptへ埋め込む必要はありません。

Azure Container AppsはFrontendとBackendの両方をHostします。Spring SecurityはProtected API RequestがApplicationに到達する前にBearer JWT Access Tokenを検証します。`access_as_user`はSigned-in UserによるBackend API Accessを表し、`Fortune.Admin`は管理API操作に必要です。

Azure SQL Databaseは永続的なFortune Dataを提供します。BackendはDatabase PasswordをApplicationに保存せず、ユーザー割り当てマネージドIDでAzure SQLへAccessします。

Step 8のFrontend Container Architectureの詳細は`docs/step08-frontend-containerization.ja.md`を参照してください。

Step 9では、Deploy済みRequest Pathを変更せず、Spring Boot BackendへLocal Diagnostic Planeを追加しました。ActuatorはHealth、Metrics、Mappingを提供し、BootUIはGUIとRESTによる診断を提供します。BootUI MCP Serverは診断操作をMCP Clientへ公開し、検証ではJetBrains AI Assistantを使用してRuntime EvidenceとSource Codeを照合しました。操作と検証の詳細は`docs/step09-spring-boot-local-diagnostics.ja.md`を参照してください。

```text
Developer / MCP Client
        |
        +-- Actuator --------> Health、Metrics、Mappings
        +-- BootUI GUI ------> 対話的Runtime診断
        +-- BootUI REST API -> HTTPie + jq診断
        `-- BootUI MCP ------> AI支援調査
                                  |
                                  v
                         Local Spring Boot Backend
```

## リポジトリ構成

```text
spring-azure-serverless-demo/
├── backend/       Spring Boot Application
├── frontend/      React + Vite、Buildpacks Project、NGINX Configuration
├── database/      Azure SQL Schema、Seed Data、Security Configuration
├── config/        環境固有の非シークレット設定
├── infra/         Bicepで定義されたAzure Infrastructure
├── scripts/       Build、Deploy、Configuration、Verification、Security Script
├── docs/          RoadmapおよびReference Documentation
└── README.md
```

既定の開発環境は`config/dev.psd1`で定義します。このFileは、Resource Group、Azure Container Registry、Container Apps Environment、Managed Identity、Backend / Frontend Container App、Azure SQL、Security Report Storage、Digest固定Builder Imageなど、DeploymentとSecurity Scriptが使用する環境固有の非Secret値の正本です。

Secret値をこのFileへ保存してはいけません。

## 前提条件

以下のToolが必要です。

- Azure CLI
- Bicep CLI
- Azure Container Apps CLI Extension
- Java 21
- Maven Wrapper
- Node.js 24とnpm
- Docker互換のContainer Runtime
- Cloud Native Buildpacks `pack` CLI
- Git
- PowerShell
- sqlcmd
- Syft
- Grype
- Command Line Local診断用のHTTPieとjq
- MCP支援診断用のMCP対応Client。Step 9の検証ではJetBrains AI Assistantを使用

Local Container Runtimeを確認します。

```powershell
docker info
```

Backend / FrontendともApplication Dockerfileは不要です。両OCI ImageをCloud Native BuildpacksでBuildします。Local Buildpacks実行にはDocker互換Runtimeが必要です。

## 必要な環境変数

Backend Deploymentでは次を使用します。

```text
ENTRA_TENANT_ID
```

`ENTRA_TENANT_ID`はDeploy済みBackendのSpring SecurityがMicrosoft Entra JWT Issuerを構成するために使用します。

Frontend Buildpacks Buildでは次のVite Build-time値を使用します。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

Frontend Container AppにはBackend接続先をRuntime設定として別途渡します。

```text
BACKEND_URL
```

現在CI/CDで使用するGitHub Actions Secretsは次の6個です。

```text
AZURE_CLIENT_ID
AZURE_SUBSCRIPTION_ID
AZURE_TENANT_ID
VITE_API_SCOPE
VITE_ENTRA_CLIENT_ID
VITE_ENTRA_TENANT_ID
```

`SWA_DEPLOYMENT_TOKEN`は現在のDeployment経路では不要です。

Secret値をRepositoryへCommitしてはいけません。

## はじめに

現在の全体的なDeployment Flowは次のとおりです。

```text
前提条件とAzure Contextを確認
        |
        v
共有Azure InfrastructureをProvision
        |
        v
Azure SQLをDeployしてVerify
        |
        v
Backend OCI Image -> ACR -> Backend Container App
        |
        v
Microsoft Entra IDとGitHub Actions RBACを構成
        |
        v
Frontend OCI Image -> ACR -> Frontend Container App
        |
        v
Sign-in、API Access、Authorization、Fortune ManagementをVerify
        |
        v
Backend / Frontend OCI ArtifactをSecurity Scan
```

主要Script:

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

完全なDeployment順序とVerification Commandは`docs/deployment.md`を参照してください。

### GitHub ActionsからAzureへのアクセス

GitHub ActionsはOIDCとユーザー割り当てマネージドIDを使用してAzureへAuthenticationします。

Identityには、CI/CDとSecurity Scanに必要な操作を実行するため、ACR Push、Backend / Frontend Container App Update、Private Security Report StorageなどResource単位のRBACを設定します。

`scripts/setup-github-actions.ps1`はBackendとFrontendそれぞれのContainer App ScopeでContainer Apps Contributorを割り当てます。GitHub Actionsは既存Azure ResourceへのApplication変更をDeployします。Application BuildごとにInfrastructure全体をProvisionするものではありません。

## ローカル開発

Spring Bootバックエンドは通常、以下で実行されます。

```text
http://localhost:8080
```

React開発サーバーは通常、以下で実行されます。

```text
http://localhost:5173
```

`VITE_API_BASE_URL`が指定されていない場合、フロントエンドは以下をバックエンドAPIのベースURLとして使用します。

```text
http://localhost:8080
```

バックエンドは、次の2つのデータアクセスプロファイルをサポートします。

```text
resource
database
```

`resource`プロファイルは、アプリケーションにバンドルされたFortuneデータを読み取ります。

`database`プロファイルはAzure SQL Databaseを使用します。

フロントエンドの本番ビルドは、Viteプレビューサーバーを介してローカルでテストすることもできます。

```text
http://localhost:4173
```

バックエンドのCORS構成では、以下の両方のローカルフロントエンドオリジンが許可されています。

```text
http://localhost:5173
http://localhost:4173
```

保護されたAPIの呼び出しには、有効なバックエンドAPIアクセストークンが必要です。そのため、ローカルフロントエンド認証でも、ローカルオリジンに対するReact/MSALリダイレクトURIとバックエンドAPIアクセス許可の構成が必要です。

Step 9の診断では、Java 21と目的のSpring Profileを使用してBackendをLocal起動します。検証では`database` ProfileとIntelliJ IDEAからのDebug実行を使用しました。ApplicationをPort `8080`で起動した後、ActuatorでHealth / Metrics、BootUIで対話的診断、BootUI REST APIでHTTPie + jq、またはMCP ClientからBootUI MCP Serverを利用できます。起動、CSRF、MCP、Code改善、再診断の詳細は`docs/step09-spring-boot-local-diagnostics.ja.md`を参照してください。

Step 4固有のローカル実行とデータアクセスの詳細は、以下に記載されています。

```text
docs/step04-data-access.md
```

---

## ビルドとデプロイ

Backend / Frontendの両方でCloud Native Buildpacksを使用します。

### Backend

Spring Boot Backendは`config/dev.psd1`の`BackendBuilderImage`で指定したDigest固定Paketo Noble Java Tiny Builderを使用します。

### Frontend

React/Vite Frontendは`FrontendBuilderImage`で指定したDigest固定Paketo Ubuntu Noble Builderを使用します。

`scripts/build-frontend.ps1`は`pack build`を実行し、Microsoft Entra / Vite設定をBuild-timeに渡します。Deploy時はsame-origin `/api`を使用するため、`VITE_API_BASE_URL`は意図的に空です。

`scripts/deploy-frontend.ps1`はACRへLoginしてOCI ImageをPushし、Frontend Azure Container AppをUpdateします。NGINXはRuntimeの`BACKEND_URL`を使用して`/api` TrafficをBackendへProxyします。

GitHub ActionsではBackend / Frontend双方のOCI Image Tagに`${{ github.sha }}`を使用します。

Frontend Container化とDeploymentの詳細は`docs/step08-frontend-containerization.ja.md`を参照してください。

## Software Supply Chain Security

Step 7ではOCI ImageをSecurity Assessment Boundaryとして確立しました。Step 8でFrontendもOCI Artifactになったため、同じModelをFrontendにも拡張しています。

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
   TagをOCI Digestへ解決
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

`.github/workflows/cicd.yml`はApplicationをBuild / Deployします。`.github/workflows/security-scan.yml`はApplicationを再Buildせず、ACRに存在するArtifactを独立して棚卸し・評価します。

Security Scanは`backend`と`frontend`のMatrixを使用します。40文字のFull Git SHAを指定した場合は、そのTagを両Repositoryで評価します。`image_tag`を空欄にした場合は、Backend / FrontendそれぞれのRepositoryでACR上の最新Tagを独立して解決します。その後、TagをOCI Digestへ解決し、SyftはImmutableなImage ReferenceをScanします。

詳細ReportはRepository別に保存します。

```text
security-reports/backend/<tag>/
security-reports/frontend/<tag>/
```

各Report SetにはSyft JSON、SPDX JSON、Grype Report、Scan Metadataが含まれます。GitHub ActionsにはSeverity件数のみを表示し、詳細なPackage・Vulnerability情報はPrivate Azure Blob Storageに保存します。

### ACRイメージをローカルでスキャン

ACRの最新`backend` Tagをスキャンするには、ローカル調査用スクリプトを実行します。

```powershell
.\scripts\scan-backend-image.ps1
```

特定のCI/CD成果物をスキャンする場合は、Git SHAを指定します。

```powershell
.\scripts\scan-backend-image.ps1 `
  -ImageTag "<40-character Git SHA>"
```

このスクリプトは、`az acr login --expose-token`で短期ACR Access Tokenを取得し、TagをDigestへ解決してから、Syftの`registry:` SourceでPrivate Registryを直接読み取ります。`docker pull`も、実行中のDocker daemonも必要ありません。ローカルの出力先は`security-reports/<SHA>/`です。このディレクトリはGit管理外のままにしてください。

### 保存済みレポートをダウンロード

Private Blob Storage上の最新の完了済みレポートを取得します。

```powershell
.\scripts\download-security-report.ps1
```

特定成果物のレポートを取得する場合は、Git SHAを指定します。

```powershell
.\scripts\download-security-report.ps1 `
  -ImageTag "<40-character Git SHA>"
```

このスクリプトは、`--auth-mode login`を介してサインイン済みAzure IDを使用し、Storage Account Keyは使用しません。

### 検証済みの修正ループ

Step 7のケーススタディでは、`scan -> identify -> fix -> re-scan`の一連の流れを実行しました。

```text
OpenJDK 21.0.12
  └── CVE-2026-114938を検出
          │
          ▼
RuntimeをBellSoft Liberica BuildpackとPaketo Builderまで追跡
          │
          ▼
Builderを更新し、Digestで固定
          │
          ▼
BellSoft Liberica JRE 21.0.13.1+5
  └── 再スキャンでCVE-2026-114938が非検出
```

この検証では、脆弱性を修正できたことに加え、デプロイされるRuntimeの出所も確認しています。OCI ImageのRuntimeは、`pom.xml`に宣言したMaven依存関係だけでなく、Builderと参加Buildpackからも構成されます。

---

## 認証

アプリケーションは、認証にMicrosoft Entra IDを使用します。

Reactアプリケーションは、ローカル環境とAzure環境の両方で、アプリケーションユーザーの認証メカニズムとしてMSALを使用します。

Frontend Azure Container AppはApplication Hostingを担当します。Application Userの認証は引き続きMicrosoft Entra IDを使用するReact/MSALが担当します。

サインイン後、MSALはSpring BootバックエンドAPI用のアクセストークンを取得します。

認証リソースは、Azureサブスクリプションのリソースとは独立したライフサイクルを持つことができる認証テナントに属します。

### アプリ登録

現在のIDアーキテクチャでは、2つのアプリ登録に責務を分離しています。

- `spring-azure-serverless-demo-client`
  - React/MSALパブリッククライアントを表します。
  - Microsoft Entra IDでユーザーをサインインさせます。
  - バックエンドAPIの`access_as_user`委任アクセス許可を要求します。
- `spring-azure-serverless-demo-api`
  - Spring Bootリソースサーバーを表します。
  - `access_as_user`委任スコープを公開します。
  - `Fortune.Admin`アプリロールを定義します。

### バックエンドAPIアクセストークン

サインイン後、MSALはバックエンドAPI用のトークンを取得します。Reactは、APIリクエストでこのトークンをBearerトークンとして送信します。

```http
Authorization: Bearer <access-token>
```

バックエンドAPIアクセストークンとReactクライアントIDトークンの用途は異なります。APIトークンはバックエンドAPIのスコープとロールの情報源です。ユーザーがAPIの`Fortune.Admin`ロールを持っているかどうかをUIで判断するために、`account.idTokenClaims.roles`を使用してはいけません。

管理者ユーザーのバックエンドAPIアクセストークンには、次と同等のクレームが含まれます。

```json
{
  "scp": "access_as_user",
  "roles": [
    "Fortune.Admin"
  ]
}
```

管理者ではないユーザーのトークンには、`Fortune.Admin`なしで`access_as_user`が含まれる場合があります。

### Spring SecurityによるJWT認証

Spring BootアプリケーションはOAuth 2.0 Resource Serverとして動作します。Spring Securityは、エンドポイントの認可が評価される前に、Bearer JWTアクセストークンを独立して検証し、認証済みプリンシパルを確立します。

JWTの権限変換にはアクセストークンの`roles`値が含まれるため、バックエンドで`Fortune.Admin`アプリロールを適用できます。無効、期限切れ、欠落、発行者が不正、または対象ユーザーが不正なアクセストークンを、認証済みAPI呼び出しとして扱ってはいけません。

バックエンドAPIのトークンフローとStep 5の実装については、以下を参照してください。

```text
docs/step05-entra-id-authentication-authorization.md
```

### 認可より先に認証

認証と認可は、段階的に実装および検証します。

プロジェクトでは、まず以下を確立してテストします。

1. Microsoft Entra IDへのサインイン。
2. MSALによるバックエンドアクセストークンの取得。
3. Bearerトークンを使用したAPI呼び出し。
4. Spring SecurityによるJWT検証。
5. 一般APIへの認証済みアクセス。

この基準が機能し、テストでカバーされた後にのみ、ロールベースの認可を追加します。

1. `Fortune.Admin`アプリロールの定義と割り当て。
2. `/api/admin/**`に対するバックエンド認可。
3. ロールを持たない認証済みユーザーに対する`403 Forbidden`の検証。
4. ロールに基づくFortune管理UIの表示制御。

この分離により、実装およびトラブルシューティング中に、認証エラーと認可エラーが混在することを防ぎます。

---

## 認可

認証では、リクエストに有効なバックエンドAPIアクセストークンが含まれているかどうかを判断します。その後、認可によって、認証済みユーザーが実行できる操作を決定します。

現在の認可モデルは以下のとおりです。

| 操作 | `Fortune.Admin`を持たない認証済みユーザー | `Fortune.Admin`を持つユーザー |
|---|---:|---:|
| Fortuneを取得 | 許可 | 許可 |
| Fortune管理を表示 | 非表示 | 表示 |
| 管理対象のFortuneを一覧表示 | 禁止 | 許可 |
| Fortuneを追加 | 禁止 | 許可 |
| Fortuneを削除 | 禁止 | 許可 |

Spring Securityでは、以下に対して`Fortune.Admin`が必要です。

```text
/api/admin/**
```

バックエンドがセキュリティ境界です。`Fortune.Admin`を持たない認証済みユーザーが管理エンドポイントを呼び出すと、`403 Forbidden`が返されます。

ReactフロントエンドはバックエンドAPIアクセストークンを取得し、その`roles`クレームを読み取ります。Fortune管理は、トークンに`Fortune.Admin`が含まれている場合にのみ表示されます。

フロントエンドでのトークン解析はユーザーエクスペリエンスの制御にのみ使用されます。トークンの署名は検証されないため、セキュリティ境界として使用してはいけません。管理UIを非表示にしても、バックエンドでの認可の代わりにはなりません。

---
## データアクセス

Azure SQL Databaseには永続的なFortuneデータが保存されます。

デプロイされたバックエンドは、ユーザー割り当てマネージドIDを介してAzure SQLにアクセスします。

現在、アプリケーションは`dbo.fortunes`に対して、マネージドIDに以下のオブジェクトレベルの権限を付与します。

```text
SELECT
INSERT
DELETE
```

現在のFortune機能では、広範な固定データベースロールへのメンバーシップは必要ありません。

アプリケーションは以下を提供します。

```text
GET    /api/fortune                  認証済みユーザー

GET    /api/admin/fortunes           Fortune.Admin
POST   /api/admin/fortunes           Fortune.Admin
DELETE /api/admin/fortunes/{id}      Fortune.Admin
```

Azure SQLインフラストラクチャ、Springプロファイル、リポジトリ設計、データベース権限、Fortune管理、およびStep 4の検証の詳細については、以下を参照してください。

```text
docs/step04-data-access.md
```

---

## テストと検証

このプロジェクトでは、検証の目的を区別しています。

### 自動テスト

バックエンドとフロントエンドの自動テストは、デプロイ済みの完全なユーザーフローを必要とせずに、アプリケーションとコンポーネントの動作を検証します。

Step 5のセキュリティテストは以下を対象としています。

- Fortune管理のGET、POST、DELETEエンドポイントに対するバックエンドセキュリティテスト。
- 未認証の管理リクエストの拒否。
- `Fortune.Admin`を持たない認証済みユーザーに対する`403 Forbidden`。
- `Fortune.Admin`が存在する場合の管理リクエストの成功。
- ReactクライアントIDトークンではなく、テスト用バックエンドAPIアクセストークンからUI認可を導出するフロントエンドテスト。
- アクセストークンに`Fortune.Admin`が含まれる場合のFortune管理の表示。
- トークン取得完了後、ロールが存在しない場合のFortune管理の非表示。
- 既存のFortune取得における成功時とエラー時の動作。

Step 9では、`VersionController`をConstructor Injectionへ変更した後も`GET /api/version`がHTTP 200と設定済みVersionを返すことを検証する`VersionControllerTest`を追加しました。Backend Testは全22件が成功しました。BootUI Architecture再診断では17 Application Classに対して42 Ruleを評価し、変更前のField Injection違反1件から違反0件へ改善したことを確認しました。

フロントエンドのテストスイートには、4つの`App.test.tsx`テストと2つの`FortuneManagement.test.tsx`テストが含まれています。完了した検証では、以下の結果が報告されています。

```text
npm test       6 tests passed
npm run build  succeeded
```

本番ビルドでは、500 kBを超えるチャンクに対する、処理を妨げないバンドルサイズの警告が出力されました。この警告は、認証および認可の動作とは別のものです。

### デプロイ検証

CI/CDは同じGitHub Workflow CommitからBackend / FrontendのOCI ImageをBuildし、両方のImage Tagに`${{ github.sha }}`を使用します。

Deployment Scriptは対応するAzure Container AppsをそのImage ReferenceへUpdateします。そのため、Git CommitからACR上のOCI Tag、さらにContainer AppsへDeployされたImageまで追跡できます。

Frontend Applicationの検証では、必要に応じて`/version.json`で公開されるBuild Versionも利用します。

これらのDeployment確認はApplicationのE2E Scenario Verificationとは区別します。Step 6 DocumentはSWAを使用していた当時のCI/CD段階を記録し、現在のFrontend Container Apps Deployment ModelはStep 8で説明します。

### ローカル機能検証

ローカル機能検証では、開発中のフロントエンドとバックエンドの動作を確認します。

完了したロールベースUIの確認では、バックエンドAPIアクセストークンに`Fortune.Admin`が含まれるユーザーにはFortune管理が表示され、このロールを持たないユーザーには表示されないことを確認しました。

### デプロイ済みバックエンドの機能検証

Azure Container Appsに対する直接のAPI検証では、デプロイ済みバックエンド、トークン検証、認可、およびAzure SQLアクセスが正しく動作することを確認します。

Fortune管理のGET、POST、DELETEなどの個別API操作は、デプロイ済みバックエンドの機能検証として扱います。

これらは、アプリケーション全体のE2E検証としては扱いません。

### エンドツーエンドのシナリオ検証

E2E検証はユーザーシナリオに基づきます。

Fortune管理では、Frontend Azure Container AppがユーザーのEntry Pointです。

検証済みのシナリオには、以下が含まれます。

1. デプロイ済みアプリケーションにサインインする。
2. バックエンドAPIアクセストークンを取得する。
3. 認証済みAPIを介してFortuneを取得する。
4. `Fortune.Admin`を持つ場合にのみFortune管理が表示されることを確認する。
5. 管理者として既存のFortuneレコードを表示する。
6. React UIからFortuneを追加する。
7. Fortuneが管理一覧に表示されることを確認する。
8. 更新されたFortuneデータでアプリケーションを使用する。
9. 追加したFortuneを削除する。
10. Fortuneが管理一覧から消えることを確認する。

この検証の目的は、デプロイ済みアプリケーションを介してユーザーが意図したワークフローが成功し、フロントエンドの表示制御とバックエンドの認可が一致していることを確認することです。

Step 4のデータアクセステストおよび検証の詳細は、以下に記載されています。

```text
docs/step04-data-access.md
```

Step 5の認証および認可テストの詳細は、以下に記載されています。

```text
docs/step05-entra-id-authentication-authorization.md
```

---

## ドキュメント

DocumentationはRoadmap Documentと横断的なReference Documentに分かれています。

### ロードマップドキュメント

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

### リファレンスドキュメント

- 現在のArchitecture: `docs/architecture.md`
- Deploymentと環境設定: `docs/deployment.md`
- Authentication Architecture: `docs/authentication.md`
- Authentication ProvisioningとConfiguration: `docs/authentication-setup.md`
- 既知の問題、診断、解決策: `docs/troubleshooting.md`

## セキュリティに関する注意事項

認証と認可は複数のレイヤーで適用されます。

Frontend Azure Container AppはNGINXを介してReact/Vite ApplicationをHostします。

アプリケーションユーザーの認証は、Microsoft Entra IDを使用したReact/MSALによって実行されます。

Reactアプリケーションは、`access_as_user`委任スコープを含むバックエンドAPIアクセストークンを取得します。APIリクエストは、このトークンを`Authorization: Bearer`ヘッダーで送信します。

Spring Bootバックエンドは、Spring Securityを介してBearer JWTアクセストークンを独立して検証します。

以下の管理エンドポイントには、

```text
/api/admin/**
```

`Fortune.Admin`アプリロールが必要です。

Reactフロントエンドは、`Fortune.Admin`を持たないユーザーに対してFortune管理を非表示にしますが、フロントエンドの表示制御はセキュリティ境界ではありません。バックエンドは、このロールを持たない認証済みユーザーからの管理リクエストを独立して拒否し、`403 Forbidden`を返します。

フロントエンドは、ReactクライアントIDトークンではなく、バックエンドAPIアクセストークンからロールを読み取ります。フロントエンドでのクレームのデコードでは署名を検証せず、表示の制御にのみ使用します。

バックエンドはAzure SQLへのアクセスにユーザー割り当てマネージドIDを使用し、アプリケーションのソースにデータベースパスワードを保存しません。

データベースIDは、最小権限に基づくオブジェクトレベルのアクセス許可モデルに従います。

詳細なSBOMと脆弱性レポートはGitHub Artifactとして公開せず、Private Azure Blob Containerへ保存します。アクセスにはMicrosoft Entra IDとContainerスコープのAzure RBACを使用します。Storage Shared Key認証は無効です。`security-reports/`配下のローカルコピーをコミットしないでください。

以下をコミットしないでください。

- クライアントシークレット
- アクセストークン
- リフレッシュトークン
- IDトークン
- 実在するユーザーのID情報
- Azure資格情報
- SQL資格情報
- 秘密証明書または秘密鍵
- 環境固有の値を含む生成ファイル
- 資格情報を含むローカル環境ファイル
- `backend/.bootui/`配下のBootUI Heap Dumpとその他の生成物
- Review済みでPortableな設定として意図的に採用する場合を除く、`.ai/`配下のLocal IDE / MCP Client State

シークレットの保存に適した場所には、以下があります。

- GitHub Actions secrets
- Azure Key Vault
- ローカルユーザーの環境変数

認証固有のセキュリティ境界については、以下を参照してください。

```text
docs/step05-entra-id-authentication-authorization.md
```

---

## トラブルシューティング

既知の問題、診断手順、および検証済みの解決策は、以下に記載されています。

```text
docs/troubleshooting.md
```

トピックには以下が含まれます。

- Azure CLIのテナントおよびサブスクリプションコンテキスト
- Bicepの診断
- Azure SQL認証
- マネージドIDのデータベース権限
- コンテナーランタイムの接続
- Buildpacksのアーキテクチャ不一致
- `az acr login --expose-token`を使用したSyft向けACR認証
- SyftによるRegistry ScanとSBOM生成
- Grypeによる脆弱性レポート生成
- Azure RBACを使用したPrivate Blob Reportへのアクセス
- Azure Container Appsのログ取得
- Viteのビルド時環境変数
- ViteプレビューのCORS
- Frontend BuildpacksとNGINX Reverse Proxyの診断
- Vitestワーカープールの動作
- 認証およびリダイレクトの失敗
- MSALアカウントおよびサイレントトークン取得の失敗
- バックエンドAPIトークンの対象ユーザー、発行者、有効期限、署名の失敗
- `access_as_user`スコープまたは`Fortune.Admin`ロールクレームの欠落
- `401 Unauthorized`認証エラーと`403 Forbidden`認可エラーの区別
- IDトークンとバックエンドAPIアクセストークンのクレーム選択
- Actuator Mappingsを使用したBootUI REST API Endpointの確認
- CSRF SessionまたはToken Header不足によるBootUI Architecture Scanの`403 Forbidden`
- BootUI MCP Client接続とLocal診断Scope

---

## 次のStep

### Step 10: Distributed TracingとObservability

Spring BootのLocal診断が完了したため、次のStepではOpenTelemetryとApache SkyWalkingを使用し、HTTP、Spring Boot、Azure SQLを横断する可視性へ拡張します。

その後のRoadmap:

- Step 10: OpenTelemetryとApache SkyWalkingによるHTTP、Spring Boot、Azure SQLの可観測性
- Step 11: Azure OpenAI、RAG、およびAI処理のOpenTelemetry Trace
- Step 12: ユーザー招待・Onboarding、Self-service Sign-up、Access Reviewを含むID Lifecycle Management

## ライセンス

ライセンスはまだ宣言されていません。

ライセンスが追加されるまでは、標準の著作権規則が適用されます。

再利用やコントリビューションを想定する場合は、公開または外部からのコントリビューションを受け付ける前に、適切なオープンソースライセンスを追加してください。
