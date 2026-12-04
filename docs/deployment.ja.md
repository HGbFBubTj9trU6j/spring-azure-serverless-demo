# デプロイ

このドキュメントでは、`spring-azure-serverless-demo` の現在のデプロイ構成を説明します。現在はSpring Boot BackendとReact/Vite Frontendの両方をOCIイメージとしてAzure Container Appsへデプロイします。

## デプロイ概要

```text
前提条件とAzure Contextを確認
  -> 共有Azure InfrastructureをProvision
  -> Azure SQLをDeployしてVerify
  -> Microsoft Entra IDを構成
  -> Backend OCI -> ACR -> Backend Container App
  -> Frontend OCI -> ACR -> Frontend Container App
  -> GitHub ActionsのResource-scope RBACを構成
  -> 認証・認可・Fortune ManagementをVerify
  -> Backend / Frontend OCIをSecurity Scan
```

環境固有の非Secret値は`config/dev.psd1`から読み込みます。

## 前提条件

次のToolが必要です。

- Azure CLIとBicep CLI
- Azure Container Apps CLI Extension
- Java 21とMaven Wrapper
- Node.js 24とnpm
- Docker互換Container Runtime
- Cloud Native Buildpacks `pack` CLI
- PowerShellとGit
- sqlcmd
- Local Security Scan用のSyftとGrype

LocalでBuildpacks Buildを行う前にContainer Runtimeを確認します。

```powershell
docker info
```

## 構成

`config/dev.psd1`には、ACR、Container Apps Environment、Backend / Frontend Container App、Azure SQL、Managed Identity、Security Report Storage、Digest固定のBuilder Imageなど、環境固有の非Secret Resource名を定義します。

FrontendのMSAL設定はBuild-time Configurationです。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

Backend側では必要な箇所で`ENTRA_TENANT_ID`を使用します。FrontendからBackendへの接続先は、Runtime Configurationである`BACKEND_URL`として設定します。

`SWA_DEPLOYMENT_TOKEN`は現在のDeployment経路では不要です。

## Step 1: Infrastructure変更をPreviewする

```powershell
.\scripts\whatif-infra.ps1
```

Infrastructure変更を適用する前に、Create、Modify、Delete、NoChange、Ignoreを確認します。

Azure側で管理されるPropertyが差分として表示されることがあるため、`Modify`と表示されたことだけを理由にResourceが再作成されるとは判断しません。Bicepで管理しているPropertyに実際の変更があるかを確認します。

## Step 2: 共有Azure InfrastructureをDeployする

```powershell
.\scripts\deploy-infra.ps1
```

共有Infrastructureには、ACR、Container Apps Environment、Managed Identity、Azure SQL Infrastructure、Security Report Storage、再利用可能なRole Assignmentなどが含まれます。

Application用Container Appは、それぞれ専用のDeployment経路で更新します。

## Step 3: DatabaseをDeployしてVerifyする

```powershell
.\scripts\deploy-database.ps1
.\scripts\verify-database.ps1
```

Database Deploymentでは、Fortune Schema、Seed Data、Managed Identity用Database Principal、必要なPermissionを作成または更新します。

Data Access設計の詳細は`docs/step04-data-access.md`を参照してください。

## Step 4: Microsoft Entra IDを構成する

React SPAとBackend APIには別々のApp Registrationを使用します。

Identity Deploymentでは主に次を構成します。

- Backend API Application ID URI
- `access_as_user` Delegated Scope
- `Fortune.Admin` App Role
- Backend API Service Principal
- React SPA Redirect URI
- React SPAからBackend APIへのDelegated Permission

Production用SPA Redirect URIには、Deploy済みFrontend Container AppのOriginを使用します。

Identity構成の詳細な手順は`docs/authentication-setup.md`を参照してください。

## Step 5: BackendをBuildしてDeployする

Buildします。

```powershell
.\scripts\build-backend.ps1
```

Deployします。

```powershell
.\scripts\deploy-backend.ps1
```

BackendはCloud Native BuildpacksでBuildし、OCI ImageとしてACRへPushした後、Backend Azure Container AppへDeployします。

Deploy済みBackendはユーザー割り当てマネージドIDを使用してAzure SQLへAccessします。

HTTP Responseだけでは、以前のRevisionが応答している可能性を排除できません。そのため、Deploy成否を確認するときは実際にContainer Appへ設定されたImageも確認します。

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1

az containerapp show `
  --name $config.ContainerAppName `
  --resource-group $config.ResourceGroup `
  --query properties.template.containers[0].image `
  --output tsv
```

期待するTagのOCI Imageが設定されていることを確認します。

## Step 6: FrontendをBuildしてDeployする

Buildします。

```powershell
.\scripts\build-frontend.ps1
```

FrontendもCloud Native BuildpacksでOCI Image化します。

Microsoft Entra ID / Vite設定はBuild-timeに渡します。Deploy後のBrowser Trafficはsame-origin `/api`を使用するため、`VITE_API_BASE_URL`は意図的に空にします。

Deployします。

```powershell
.\scripts\deploy-frontend.ps1
```

Deployment Scriptは次のOCI ImageをACRへPushし、Frontend Azure Container Appを更新します。

```text
<acr>.azurecr.io/frontend:<tag>
```

NGINXはRuntimeの`BACKEND_URL`を使用し、React/ViteのStatic Contentを配信しながら`/api/*` RequestをBackendへProxyします。

Deploy後はFrontend Container AppのFQDNと実際に設定されたOCI Imageを`az containerapp show`で確認し、その後`/version.json`とApplication UIを検証します。

## Step 7: GitHub ActionsからAzureへのAccessを構成する

```powershell
.\scripts\setup-github-actions.ps1
```

GitHub ActionsはOIDCを使用してAzureへAuthenticationします。

GitHub Actions用Managed Identityには、ACRおよびBackend / Frontend Container Appに対してResource-scopeのAccessを設定します。BackendとFrontendには、それぞれ個別のContainer Apps Contributor Role Assignmentを設定します。

CI/CD IdentityにはAzure SQL Database Permissionを付与しません。

現在CI/CDで使用するGitHub Actions Secretsは次の6個です。

```text
AZURE_CLIENT_ID
AZURE_SUBSCRIPTION_ID
AZURE_TENANT_ID
VITE_API_SCOPE
VITE_ENTRA_CLIENT_ID
VITE_ENTRA_TENANT_ID
```

## Step 8: Deploy済みApplicationをVerifyする

UserのEntry PointとしてFrontend Container Appを使用し、少なくとも次を確認します。

- React Applicationが表示される。
- Microsoft Entra ID Sign-inが成功する。
- 通常のProtected Fortune取得が成功する。
- `Fortune.Admin`によって管理操作が制御される。
- Authorized UserでFortuneの一覧・追加・削除が成功する。
- `/api` TrafficがFrontend Originを経由する。
- 想定したBuild Versionが配信されている。

Backendに対する直接のGET / POST / DELETE確認は「Deploy済みBackendの機能検証」です。それだけではApplicationのE2E Scenario Verificationとは扱いません。

E2Eでは、UserがFrontendを入口としてSign-inし、目的のApplication操作を完了できることを確認します。

## CI/CD Deployment

`.github/workflows/cicd.yml`ではBackendとFrontendを別Jobとして実行します。

どちらのOCI ImageにもWorkflowを実行したGit CommitのFull SHAをTagとして使用します。

```text
backend:<github.sha>
frontend:<github.sha>
```

AzureへのOIDC Sign-inには`azure/login@v3`を使用します。

現在の`paths-ignore`設定では、`.github/**`だけを変更した場合にApplication全体のBuild / Deploymentを自動実行しません。Workflow Definition自体を検証する場合は`workflow_dispatch`から手動実行します。

## Security Scan

`.github/workflows/security-scan.yml`はCI/CDとは分離されています。

Applicationを再Buildするのではなく、ACRに存在するOCI ArtifactそのものをScanします。

Matrixで次の両Repositoryを対象にします。

```text
backend
frontend
```

処理の流れは次のとおりです。

```text
ACR OCI Image
  -> TagをOCI Digestへ解決
  -> SyftでSBOM生成
  -> Grypeで脆弱性評価
  -> Private Azure Blob StorageへReport保存
```

詳細なSecurity ReportはPrivate Storageに保存し、GitHub Actions SummaryにはSeverityごとの件数のみを表示します。

## Component単位の再Deploy

### Frontendのみ

```powershell
.\scripts\build-frontend.ps1
.\scripts\deploy-frontend.ps1
```

BackendやDatabase Configurationに変更がなければ、それらを再Deployする必要はありません。

### Backendのみ

```powershell
.\scripts\build-backend.ps1
.\scripts\deploy-backend.ps1
```

Frontendに変更がなければFrontendを再Build / Deployする必要はありません。

### Databaseのみ

```powershell
.\scripts\deploy-database.ps1
.\scripts\verify-database.ps1
```

SchemaやDatabase Permissionだけを変更する場合は、Application OCI Imageを再Buildする必要はありません。

## Secretの取り扱い

次の情報をRepositoryへCommitしてはいけません。

- Access Token
- Refresh Token
- Azure Credential
- SQL Credential
- Private Certificate / Key
- Client Secret

React SPAはPublic Clientであり、Client Secretを持たせません。

AzureへのCI/CD Authenticationには、保存型のAzure Client SecretではなくOIDCを使用します。

Secretが必要な場合は、用途に応じてGitHub Actions Secrets、Azure Key Vault、Local User Environment Variableなど承認された保存先を使用します。

## 関連ドキュメント

- `docs/architecture.md`
- `docs/architecture.ja.md`
- `docs/authentication.md`
- `docs/authentication.ja.md`
- `docs/authentication-setup.md`
- `docs/authentication-setup.ja.md`
- `docs/troubleshooting.md`
- `docs/troubleshooting.ja.md`
- `docs/step04-data-access.md`
- `docs/step06-cicd.md`
- `docs/step07-software-supply-chain-security.md`
- `docs/step08-frontend-containerization.md`
- `docs/step08-frontend-containerization.ja.md`
