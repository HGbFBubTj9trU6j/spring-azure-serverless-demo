# Authentication

このドキュメントでは、spring-azure-serverless-demoの現在のUser認証とApplication認可Architectureを説明します。

認証環境のセットアップおよび再現手順は、次のドキュメントに分けて記載しています。

```text
docs/authentication-setup.md
```

デプロイ手順は、次のドキュメントに記載しています。

```text
docs/deployment.md
```

Step 5の実装詳細は、次のドキュメントに記載しています。

```text
docs/step05-entra-id-authentication-authorization.md
```

---

## Overview

ApplicationはUser認証にMicrosoft Entra IDを使用します。

React SPAはMSALを使用してサインインとアクセストークン取得を行います。Frontend Azure Container AppはNGINXを介して生成済みFrontendをHostしますが、Applicationの認証境界ではありません。

現在のUserからAPIまでのFlowは次のとおりです。

```text
User
  │
  ▼
React + MSAL
  │
  ▼
Microsoft Entra ID
  │
  ├─ ID token / authenticated SPA session
  │
  └─ Backend API access token
            │
            ▼
Azure Container Apps
            │
            ▼
Spring Security OAuth 2.0 Resource Server
            │
            ├─ JWT validation
            ├─ access_as_user
            └─ Fortune.Admin
```

認証と認可は意図的に分離します。

- 認証はSign-inしたUserが誰かを確立します。
- Delegated Scopeである`access_as_user`は、Sign-inしたUserを代理してBackend APIへAccessすることを表します。
- `Fortune.Admin` App RoleはFortuneの管理操作を保護します。
- UI表示はUser Roleに合わせますが、Security BoundaryはBackend認可です。

---

## 認証 Architecture

デプロイ環境の認証Flowは次のとおりです。

```text
Browser
  │
  ▼
Azure Static Web Apps
  │
  └─ React + Vite frontend
          │
          ▼
        MSAL
          │
          ▼
   Microsoft Entra ID
          │
          ▼
   Backend API access token
          │ HTTPS / CORS
          ▼
Azure Container Apps
          │
          ▼
Spring Boot REST API
          │
          ▼
Spring Security JWT validation
```

Frontend Azure Container AppとNGINXがFrontend Hostingを担当し、Azure Container Registry上のOCI ImageをDeployします。対話的なUser認証とAccess Token取得はReact/MSALが担当します。

Spring BootはMicrosoft Entra ID Access Tokenを検証し、Protected API Requestを独立して認証します。

---

## Microsoft Entra IDのApp Registration

現在の設計では2つのApp Registrationを使用します。

### Backend API Application

Backend API用App RegistrationはSpring Boot APIを表します。

It:

- Exposes the delegated `access_as_user` scope.
- Defines the `Fortune.Admin` app role.
- Spring Security Resource Serverが期待するAudienceを提供します。

### React SPA Application

React用App RegistrationはBrowserで動作するSPAを表します。

It:

- MSALを介してPKCE付きAuthorization Code Flowを使用します。
- Contains SPA redirect URIs for supported local and deployed frontend origins.
- Is granted delegated permission to the backend API's `access_as_user` scope.

React SPAの認証FlowにClient Secretは不要です。

---

## 認証 Flow

Sign-in Flowは次のとおりです。

```text
Unauthenticated user
  │
  ▼
React application
  │
  ▼
MSAL
  │
  ▼
Microsoft Entra ID authorization endpoint
  │
  ▼
User authentication
  │
  ▼
Authorization Code Flow with PKCE
  │
  ▼
Authenticated React application
```

Sign-in後、MSALは設定済みのAPI Scopeを要求し、Backend API用Access Tokenを取得できます。

Local DevelopmentとAzure上のFrontendで同じMSALベースのModelを使用し、環境固有の認証差異を減らします。

---

## Backend API Authentication

Protected requests include a bearer access token:

```text
Authorization: Bearer <access-token>
```

Spring Boot BackendはOAuth 2.0 Resource Serverとして構成します。

Spring SecurityはProtected RequestがApplication Logicへ到達する前にJWTを検証します。Microsoft Entra IDのIssuer設定と、Backend APIが期待するToken Audienceも検証対象です。

`ENTRA_TENANT_ID`をDeploy済みBackendへ渡し、ApplicationがMicrosoft EntraのIssuer設定を構成できるようにします。

したがって、未認証RequestがProtected Backend APIを呼び出した場合、次のResponseになることを想定します。

```text
401 Unauthorized
```

これは意図した動作であり、Frontend Hostingとは独立してBackend認証が強制されていることを確認できます。

---

## Delegated API Access

Backend APIでは次のScopeを公開します。

```text
access_as_user
```

React SPAはこのDelegated Permissionを含むAccess Tokenを要求し、Protected Backend APIを呼び出す際にそのTokenを送信します。

このScopeはSign-in済みUserによる通常のBackend API Accessを表します。管理操作の認可とは別です。

---

## Role-Based Authorization

Fortuneの管理操作は次のApp Roleで保護します。

```text
Fortune.Admin
```

RoleはBackend APIのApp Registrationに定義し、Microsoft Entra IDを介して割り当てます。

BackendはTokenの`roles` Claimを確認し、Spring Securityで管理操作の境界を強制します。

Conceptually:

```text
Signed-in user
  │
  ├─ access_as_user
  │      └─ normal protected API access
  │
  └─ Fortune.Admin
         └─ Fortune Management operations
```

React FrontendもRole情報を使用し、Fortune管理UIを表示するかどうかを制御します。Frontendの表示制御はUXのためのものであり、認可の責任はBackendにあります。

---

## Backend API Boundary

Backendは独立して到達可能なAzure Container Apps EndpointとしてDeployします。

したがって、Security BoundaryはFrontend Container Appを経由したという事実ではなく、Backend自身のSpring Security設定です。

CORS permits the expected local and deployed frontend origins. CORSはBrowserのAccess Controlであり、認証・認可には使用しません。

現在のRequest Flowは次のとおりです。

```text
Authenticated user
  │
  ▼
React + MSAL
  │
  ▼
Backend API access token
  │
  ▼
Azure Container Apps ingress
  │
  ▼
Spring Security
  │
  ├─ authenticate JWT
  └─ authorize scope / role
```

---

## Tenant Boundary

Azure Subscription ResourceとMicrosoft Entra ID Resourceは、それぞれ独立したLifecycleを持てます。

```text
Azure Subscription
  │
  ├─ Azure Static Web Apps
  ├─ Azure Container Apps
  ├─ Azure Container Registry
  ├─ Azure SQL Database
  └─ User Assigned Managed Identities

Microsoft Entra tenant used by the application
  │
  ├─ React SPA App Registration
  ├─ Backend API App Registration
  ├─ Service Principals
  ├─ Delegated API scope
  ├─ App role
  └─ Users / role assignments
```

Azure環境を再構築する場合でも、Microsoft Entra App Registrationは必要に応じて再利用または再設定できます。

---

## User Identity and Database Identity

User認証とBackendのDatabase認証は別のSecurity Boundaryです。

### User Identity

```text
User
  │
  ▼
Microsoft Entra ID
  │
  ▼
MSAL access token
  │
  ▼
Spring Security
```

このIdentityはBackend API認証とApplication認可に使用します。

### Application Database Identity

```text
Azure Container Apps
  │
  ▼
User Assigned Managed Identity
  │
  ▼
Microsoft Entra authentication
  │
  ▼
Azure SQL Database
```

Deploy済みBackendはDatabase Passwordを保持しません。

DatabaseにはEnd UserのIdentityではなくApplicationのManaged Identityが提示されます。Managed IdentityにはFortune機能に必要なObject-level Permissionのみを付与します。

```text
SELECT
INSERT
DELETE
```

on:

```text
dbo.fortunes
```

For data-access architecture and database permissions, see:

```text
docs/step04-data-access.md
```

---

## Build-Time Authentication Configuration

Frontend Buildには、MSALが必要とするMicrosoft Entra設定をEnvironment Variableとして渡します。

関連するVite設定値は次のとおりです。

```text
VITE_ENTRA_TENANT_ID
VITE_ENTRA_CLIENT_ID
VITE_API_SCOPE
```

Deployment Scriptは環境固有のIdentity値をApplication SourceへHard-codeせずにFrontend Buildを準備します。

Generated files under:

```text
frontend/dist
```

はBuild Artifactであり、Commitしてはいけません。

---

## 認証 Setup and Reproduction

2つのApp Registration、Delegated API Permission、App RoleのSetup手順は次のドキュメントで管理します。

```text
docs/authentication-setup.md
```

Setup Processには、次の構成を再現するために必要な情報を含みます。

- Backend API用App Registration
- React SPA用App Registration
- `access_as_user` Delegated Scope
- Delegated permission from the SPA to the backend API.
- `Fortune.Admin` App Role
- Required SPA redirect URIs.
- Frontend / Backendで使用するApplication Configuration

---

## 認証と認可の検証

現在の実装は、次の動作を確認できた状態を検証完了とします。

- 設定済みUserがReact ApplicationからMSALを使用してSign-inできる。
- React ApplicationがBackend API用Access Tokenを取得できる。
- A protected backend endpoint rejects unauthenticated requests with `401 Unauthorized`.
- 有効なAccess Tokenで通常のProtected APIへAccessできる。
- `Fortune.Admin` Roleを持つUserが保護されたFortune管理操作を実行できる。
- A user without the administrative role cannot perform protected administrative operations.
- 必要なRoleを持たないUserにはFrontendの管理UIを表示しない。
- Logout completes successfully.
- Access Token、Refresh Token、Client SecretなどのCredentialがRepositoryへCommitされていない。

Deployment VerificationおよびApplicationのE2E Scenario Verificationは、これらの認証・認可確認とは分けて実施します。

---

## 現在の制約

現在のIdentity設計では、意図的に次の境界を維持しています。

- End UserのIdentityはAzure SQL Databaseへ伝播しません。
- Database AccessにはBackend Applicationのユーザー割り当てマネージドIDを使用します。
- Identity Lifecycleの自動化はまだ実装していません。
- User招待とOnboardingはまだ自動化していません。
- Access Reviewはまだ実装していません。

これらは今後のRoadmapで扱う課題であり、現在の実装にBackend API認証やRole-based Authorizationが欠けていることを意味しません。

---

## Future Direction

今後のIdentity関連作業では、すでに実装済みのBackend認証境界を追加するのではなく、Lifecycle Managementを中心に扱います。

Planned areas include:

- User招待
- Onboarding
- Offboarding
- Self-service sign-up
- Access Review

---

## セキュリティ要件

Do not commit:

- Access Token
- Refresh tokens
- Client secrets used by tools or other integrations
- Tenant-specific secret values
- 廃止済みAzure Static Web Apps Deployment Token
- Real user identities
- Private certificates or keys
- Local environment files containing credentials

Avoid placing real identity values in:

- README files
- Example output
- Test fixtures
- Screenshots
- Generated files tracked by Git
- Git commit messages

Use appropriate secret-storage locations such as:

- GitHub Actions secrets
- Azure Key Vault
- Local user environment variables

---

## Related Documentation

認証環境のセットアップと再現:

```text
docs/authentication-setup.md
```

現在のSystem Architecture:

```text
docs/architecture.md
```

Deployment手順:

```text
docs/deployment.md
```

Step 4のData AccessとManaged Identityの詳細:

```text
docs/step04-data-access.md
```

Step 5のMicrosoft Entra ID認証・認可:

```text
docs/step05-entra-id-authentication-authorization.md
```

Step 6 CI/CD and deployment verification:

```text
docs/step06-cicd.md
```

Troubleshooting:

```text
docs/troubleshooting.md
```
