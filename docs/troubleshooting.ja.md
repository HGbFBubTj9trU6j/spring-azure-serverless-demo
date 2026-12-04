# トラブルシューティング

このドキュメントでは、`spring-azure-serverless-demo`で実際に確認したトラブルシューティング事例をまとめます。現在の実装を対象に、「症状」「確認」「原因」「解決」を分けて記載します。

設計やセットアップの詳細は次を参照してください。

```text
docs/architecture.md
docs/architecture.ja.md
docs/deployment.md
docs/deployment.ja.md
docs/authentication.md
docs/authentication.ja.md
docs/authentication-setup.md
docs/authentication-setup.ja.md
docs/step05-entra-id-authentication-authorization.md
docs/step06-cicd.md
docs/step08-frontend-containerization.md
docs/step08-frontend-containerization.ja.md
```

---

## Azure CLIのContextが正しくない

### 症状

存在しているはずのAzure ResourceをCLIで取得できない、またはMicrosoft Entra ID関連Commandが想定と異なるTenantを参照しているように見えます。

### 確認

```powershell
az account show `
  --query "{TenantId:tenantId,Subscription:name,SubscriptionId:id}" `
  -o table
```

必要に応じてSubscriptionを明示します。

```powershell
az account set --subscription "<subscription-id-or-name>"
```

### 原因

Azure Resourceを配置しているSubscription Tenantと、Microsoft Entra IDの認証用Tenantは別のLifecycleを持つため、現在のCLI Contextがどちらの操作を意図しているかを確認する必要があります。

### 解決

Resource操作の前に`az account show`でTenant IDとSubscriptionを確認します。Identity関連作業では、対象App Registrationが存在するTenantを確認してから操作します。

---

## GitHub ActionsでACRまたはContainer Appの認可に失敗する

### 症状

GitHub Actionsの`azure/login`自体は成功するものの、ACR PushやContainer App UpdateがAuthorization Errorになります。

### 確認

GitHub Actions用Managed IdentityのRole Assignmentを確認します。

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1

az role assignment list `
  --assignee $config.GitHubActionsIdentityClientId `
  --all `
  -o table
```

### 原因

OIDC Authenticationが成功することと、対象Resourceを変更できることは別です。Azure RBACによって必要なPermissionが付与されていない場合、Login後のResource操作が失敗します。

### 解決

`scripts/setup-github-actions.ps1`を使い、必要なResource ScopeへRole Assignmentを設定します。

現在の構成では、Backend Container AppとFrontend Container Appに対するRole Assignmentは別々に管理します。既存のRole Assignmentが存在する場合は、同じRoleを重複して追加しません。

---

## React / MSALのSign-inに失敗する

### 症状

React ApplicationからMicrosoft Entra IDへのSign-inが開始できない、Redirect後にErrorになる、またはToken取得に失敗します。

### 確認

Frontend Build時に使用した次の値を確認します。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

また、SPA App Registrationに現在のFrontend Container App Originに対応するRedirect URIが登録されていることを確認します。

### 原因

これらの`VITE_*`値はRuntimeではなくViteのBuild-time Configurationです。実行中のContainer App Environment Variableだけを変更しても、すでに生成済みのJavaScript Bundleは更新されません。

### 解決

値を修正した場合はFrontend OCI Imageを再Buildし、再Deployします。

```powershell
.\scriptsuild-frontend.ps1
.\scripts\deploy-frontend.ps1
```

---

## Protected Backend APIが401 Unauthorizedを返す

### 症状

Protected Backend APIへのRequestが`401 Unauthorized`になります。

### 解釈

有効なBackend API用Bearer TokenをRequestに含めていない場合、これは想定された動作です。Spring SecurityがBackend APIを独立して保護しています。

### 確認

- MSALがBackend API向けAccess Tokenを取得できているか。
- TokenのAudienceがBackend APIを指しているか。
- Issuer / TenantがBackendの`ENTRA_TENANT_ID`と整合しているか。
- Requestに`Authorization: Bearer <token>`が含まれているか。

### 解決

最初に認証を成立させます。`Fortune.Admin`などの認可問題と混ぜて調査しません。

```text
Sign-in
  -> Access Token取得
  -> 通常Protected APIを呼び出す
```

ここまでを確認してからRoleベース認可へ進みます。

---

## Backend APIが403 Forbiddenを返す

### 症状

Authenticationは成功していますが、管理APIが`403 Forbidden`を返します。

### 解釈

401と403を分けて考えます。403はAuthenticated Userに必要なAuthorizationがない場合に発生します。

管理操作では`Fortune.Admin` App Roleが必要です。

### 確認

Access Tokenの`roles` Claimに次が含まれていることを確認します。

```text
Fortune.Admin
```

### 解決

Microsoft Entra ID側でUserまたは対象PrincipalへのApp Role Assignmentを確認します。

Frontendで管理UIが表示されるかどうかはUX制御であり、Security Boundaryではありません。最終的な認可はSpring Securityを実装したBackendで行います。citeturn81search46

---

## Backend APIへ到達できない

### 症状

Backend Container AppのFQDNへ接続できない、またはFrontendからAPI Callが成功しません。

### 確認

まずBackend Container AppのFQDNを確認します。

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1

az containerapp show `
  --name $config.ContainerAppName `
  --resource-group $config.ResourceGroup `
  --query properties.configuration.ingress.fqdn `
  --output tsv
```

次に、実際にDeployされているImageを確認します。

```powershell
az containerapp show `
  --name $config.ContainerAppName `
  --resource-group $config.ResourceGroup `
  --query properties.template.containers[0].image `
  --output tsv
```

### 注意点

単にHTTP Responseが返ることだけでは、目的のRevisionがDeployされた証明になりません。Deployment Failure時にも以前のRevisionが動作している場合があります。

期待しているOCI Image Tagと、Container Appに設定されているImageを比較します。これは過去のDeployment検証でも実際に確認したポイントです。citeturn81search45turn81search51

---

## Azure SQL接続に失敗する

### 症状

Backendが起動してもAzure SQLへのConnectionに失敗します。

### 確認

Deploy済みBackendのDatasource ConfigurationとManaged Identityを確認します。

Database側ではPrincipalを確認します。

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1

sqlcmd `
  -S "$($config.SqlServerName).database.windows.net" `
  -d $config.SqlDatabaseName `
  -G `
  -Q "SELECT CAST(name AS varchar(64)) AS name, CAST(type_desc AS varchar(32)) AS type FROM sys.database_principals WHERE name = '$($config.IdentityName)';"
```

### 解決

必要に応じてDatabase Configurationを再適用します。

```powershell
.\scripts\deploy-database.ps1
.\scriptserify-database.ps1
```

Deploy済みBackendはPasswordではなくユーザー割り当てマネージドIDでAzure SQLへAccessします。

---

## Managed IdentityにFixed Database Roleが表示されない

### 症状

Managed IdentityのDatabase Principalは存在するものの、`db_datareader`などのFixed Database Role Membershipが期待どおりに見えません。

### 解釈

現在の実装では最小権限のためObject-level Permissionを利用する場合があります。Fixed Role MembershipがないことだけでPermission不足とは判断しません。

### 確認

実際に必要な`SELECT`、`INSERT`、`DELETE`などが対象Objectに付与されているかを確認します。

---

## Container ImageのBuildに失敗する

### 症状

`pack build`が失敗する、または期待するOCI ImageがLocal Image Storeに生成されません。

### 確認

Docker互換Runtimeを最初に確認します。

```powershell
docker info
```

続いて`pack`を確認します。

```powershell
pack version
```

### 解決

Rancher DesktopなどDocker互換Runtimeが停止している場合は再起動します。

Backend / FrontendともBuilderは`config/dev.psd1`でDigest固定したImageを使用します。Floating Tagへ無闇に変更しません。

---

## Azure Container Apps APIがHTTP 500を返す

### 症状

Container Appは存在しますが、Application RequestがHTTP 500になります。

### 切り分け

次を順に確認します。

1. 目的のOCI ImageがDeployされているか。
2. RevisionがProvisionedになっているか。
3. Backend LogにApplication Errorがないか。
4. Azure SQL Connectionが成立しているか。
5. Managed Identity / Database Permissionが正しいか。

Infrastructure、Runtime、Databaseを一度に変更せず、既知の正常状態との差分を1つずつ確認します。

---

## `VITE_API_BASE_URL`が誤ったBackendを参照する

### 症状

Local Frontendから想定外のBackendへRequestが送られます。

### 解釈

Local DevelopmentとDeploy済みFrontendではAPI Routing Modelが異なります。

- Local React: 必要に応じてBackend URLを明示する。
- Deploy済みFrontend: same-origin `/api`を使用し、NGINXがRuntimeの`BACKEND_URL`へProxyする。

### 解決

Deploy用Frontend OCI Imageでは`VITE_API_BASE_URL`を空にします。

Backend接続先を変更する場合はFrontend JavaScriptへURLを埋め込むのではなく、Frontend Container Appの`BACKEND_URL`を確認します。Step 8ではこのRuntime Proxy方式へ正式に切り替えています。citeturn81search39

---

## Frontend Container AppからBackendへ到達できない

### 症状

Frontend自体は表示されますが、`/api/...`が失敗します。

### 確認

Frontend Container AppのRuntime Environment Variableを確認します。

```text
BACKEND_URL
```

次に`frontend/nginx.conf`の`/api/` Proxy Configurationを確認します。

### 解決

Deploy済みBrowser BundleではBackend Container Apps Hostnameを直接埋め込まず、same-origin `/api` URLを使用します。

```text
Browser
  -> Frontend Container App
  -> NGINX /api
  -> BACKEND_URL
  -> Backend Container App
```

---

## Frontend移行後にBrowser API RequestがCORSで拒否される

### 症状

Frontend Container AppからApplicationを開くと、Backend API RequestがCORS Errorになります。

### 原因

Browserの`Origin` HeaderをNGINXからBackendへそのままForwardすると、BackendのCORS Policyが新しいFrontend Originを拒否する場合があります。

### 解決

現在の構成ではBrowserはFrontend Originの`/api/...`を呼び、NGINXがServer-sideでBackendへRequestします。

`frontend/nginx.conf`で次を確認します。

```nginx
proxy_set_header Origin "";
```

CORS問題を解決するためにSpring SecurityのToken Validationを弱めてはいけません。

---

## Frontend Buildpacks Imageが見つからない

### 症状

`scripts/deploy-frontend.ps1`が対象Frontend Imageを見つけられません。

### 確認

Deployment前にBuildを実行します。

```powershell
.\scriptsuild-frontend.ps1
```

Build ScriptとDeployment Scriptが同じImage Tagを解決していることを確認します。

GitHub ActionsではFull `${{ github.sha }}`をTagとして使用します。Step 8で正式なFrontend CI/CD経路を`build-frontend.ps1` / `deploy-frontend.ps1`へ統一しています。citeturn81search39

---

## Security Scanが想定したImageを対象にしない

### 症状

BackendまたはFrontendのSecurity Scanが想定と異なるTagをScanしているように見えます。

### 確認

`image_tag`を指定した場合、そのTagが必要なRepositoryに存在することを確認します。

```text
backend:<SHA>
frontend:<SHA>
```

`image_tag`を空欄にした場合、BackendとFrontendはそれぞれのACR Repositoryから最新Tagを独立して解決します。

### 重要な点

ScanではTagをそのまま最終的な評価対象にせず、OCI Digestへ解決してからSyftを実行します。

```text
repository:<tag>
  -> repository@sha256:...
  -> Syft
  -> SBOM
  -> Grype
```

CI/CDとはSecurity Scanの目的と実行Timingが異なるため、Workflowを分離しています。既存のACR OCI Imageを再Buildせず、そのArtifact自体を後から再評価する設計です。citeturn81search40

---

## Private Security Report Storageを参照できない

### 症状

Azure Storage ExplorerやIDE PluginからSecurity Report Storageを開くと次のようなErrorになります。

```text
KeyBasedAuthenticationNotPermitted
Key based authentication is not permitted on this storage account.
```

### 原因

Security Report StorageはKey-based Authenticationを許可しない構成です。

### 確認

Azure CLIではMicrosoft Entra Authenticationを使用します。

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1

az storage container list `
  --account-name $config.SecurityReportStorageAccountName `
  --auth-mode login `
  -o table
```

設定済みのContainerとして`security-reports`を確認できます。実際の検証でも`--auth-mode login`による参照が成功しています。citeturn81search41

### 注意点

`$config.SecurityReportStorageAccountName`が空の場合、Storage側の問題と決めつける前に`config/dev.psd1`を読み込んでいるか確認します。

```powershell
$config = Import-PowerShellDataFile .\config\dev.psd1
$config.SecurityReportStorageAccountName
```

---

## Verificationの境界

異なる種類のVerificationを混同しないことが重要です。

### Deployment Verification

「目的のArtifactが実際にDeployされたか」を確認します。

例:

- Container Appに設定されたOCI Image Tag / Digest
- Frontendの`version.json`
- 対象Revision

### Deploy済みBackendの機能検証

Backend APIのGET / POST / DELETEなど、個別機能がDeploy環境で動作することを確認します。

### E2E Scenario Verification

UserがFrontendを入口として目的を完了できることを確認します。

```text
Frontend
 -> Sign-in
 -> Access Token
 -> same-origin /api
 -> Backend認証・認可
 -> Database
 -> Userの目的達成
```

単一APIの疎通だけをE2Eとは扱いません。

---

## 診断の基本原則

このProjectでは、問題発生時に次の順序で切り分けます。

1. **既知の正常状態を再現する。**
2. 正常状態も失敗するなら、その基準Stepとの差分を調べる。
3. 正常状態が成功するなら、現在のStep内のRegressionとして調べる。
4. 原因を確定する前に複数の修正を重ねない。
5. 1変更ごとに実行・確認する。

特にDeploymentでは、「HTTPで応答した」だけを成功判定にせず、目的のImageやRevisionが実際に反映されているかを確認します。citeturn81search45turn81search51

認証・認可では、まず401につながるAuthenticationを成立させ、その後403につながるAuthorizationを確認します。両方を同時に変更しない方針です。citeturn81search46

---

## 関連ドキュメント

- `docs/architecture.md`
- `docs/architecture.ja.md`
- `docs/deployment.md`
- `docs/deployment.ja.md`
- `docs/authentication.md`
- `docs/authentication.ja.md`
- `docs/authentication-setup.md`
- `docs/authentication-setup.ja.md`
- `docs/step04-data-access.md`
- `docs/step05-entra-id-authentication-authorization.md`
- `docs/step06-cicd.md`
- `docs/step07-software-supply-chain-security.md`
- `docs/step08-frontend-containerization.md`
- `docs/step08-frontend-containerization.ja.md`
