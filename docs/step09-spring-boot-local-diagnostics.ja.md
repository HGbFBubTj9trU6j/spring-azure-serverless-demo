# Step 9: Spring BootのLocal診断

Step 9では、Spring Boot Actuator、BootUI、BootUI REST API、BootUI MCP Serverを組み合わせ、Spring Boot BackendのLocal診断Workflowを構築します。この導入の一部として、診断機能を有効にするSpring Boot Actuator StarterとBootUI Spring Boot Starter 2.6.0の依存関係を`backend/pom.xml`へ追加します。

このStepの目的は、実行中Applicationを観測し、Runtime EvidenceとSource Codeを照合し、対象を限定した改善を行い、その結果を検証することです。AI支援は診断経路の一つであり、Step 9の主題そのものではありません。

完成したLocal診断Architectureは次のとおりです。

```text
Developer
   |
   +-- Actuator -------------------> Health、Metrics、Mappings
   |
   +-- BootUI GUI -----------------> 対話的Runtime診断
   |
   +-- HTTPie + jq ----------------> BootUI REST API
   |                                  |
   |                                  `-- Architecture Scan
   |
   `-- MCP Client -----------------> BootUI MCP Server
                                      |
                                      `-- 支援分析用Runtime Evidence

                         Local Spring Boot Backend
                                      |
                                      `-- Application ClassとConfiguration
```

検証ではJetBrains AI AssistantをMCP Clientとして使用しました。MCP Server自体は特定のClientに依存せず、他の互換MCP Clientからも利用できます。

---

## 目標

このStepの目標は次のとおりです。

- Spring Boot ActuatorとBootUI 2.6.0の依存関係を`backend/pom.xml`へ追加する。
- ActuatorでLocal Spring BootのHealth、Metrics、Request Mappingを確認する。
- BootUI GUIで対話的にRuntime診断を行う。
- HTTPieとjqでBootUI REST Endpointを確認し、呼び出す。
- 状態を変更するBootUI操作でCSRF保護を維持する。
- BootUI MCP Serverを介して診断機能を公開する。
- JetBrains AI Assistantを使用し、Runtime EvidenceとSource Codeを照合する。
- `VersionController`をField InjectionからConstructor Injectionへ改善する。
- 専用MVC回帰テストでEndpointの動作を保護する。
- Backend全22テストの成功を確認する。
- Architecture Scanを再実行し、違反を1件から0件へ改善する。
- Local診断生成物をGit管理対象外にする。

---

## Step 9の依存関係設定

Step 9では、`backend/pom.xml`を通じて診断Libraryを導入します。Spring Boot Actuator Starterは、このWorkflowで使用する標準的なHealth、Metrics、Mapping Endpointを提供します。

```xml
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>
```

BootUI 2.6.0は、このDocumentの後半で使用するGUI、REST API、Architecture診断、MCP Serverを提供します。

```xml
<dependency>
    <groupId>com.julien-dubois.bootui</groupId>
    <artifactId>bootui-spring-boot-starter</artifactId>
    <version>2.6.0</version>
</dependency>
```

これらの依存関係はコミット`45f1a97`で追加済みであり、公開済みの`v0.9.0`タグにも含まれています。追加の`pom.xml`修正やRelease Tagの作り直しは不要です。このSectionでは、Step 9の導入内容として依存関係を明示的に記録します。

---

## 診断Interfaceの責務

Step 9では、目的が異なる複数のInterfaceを使用します。

| Interface | 責務 | 主な用途 |
|---|---|---|
| Spring Boot Actuator | ApplicationのHealth、Metrics、Endpoint Metadataを提供 | 直接確認とEndpoint特定 |
| BootUI GUI | 人が確認しやすい可視化と診断操作 | 対話的Local調査 |
| BootUI REST API | BootUI診断Dataと操作へのScript可能なAccess | HTTPie、jq、将来の自動化 |
| BootUI MCP Server | 実行中Applicationを利用するMCP Tool | 互換MCP Clientからの診断 |
| JetBrains AI Assistant | 検証で使用したMCP Clientの一例 | Runtime FindingとProject Sourceの照合 |

これらのInterfaceは相互補完します。Actuatorは標準的なSpring Boot運用DataのSourceです。BootUIはより高水準の診断を提供します。MCPはGUIやREST APIを置き換えるものではなく、診断操作をMCP Clientへ公開します。

---

## 前提条件

Step 9を開始する前に、それ以前のStepを完了してください。

検証した環境は次のとおりです。

- Java 21
- Spring Boot 4.1.3
- Maven Wrapper
- Local Debug実行用のIntelliJ IDEA
- Spring Boot Actuator
- GUI、REST API、Architecture診断、MCP Serverを含むBootUI
- MCP ClientとしてのJetBrains AI Assistant
- HTTPie
- jq

BackendはLocalで次のURLを使用します。

```text
http://localhost:8080
```

検証では`database` Spring Profileを使用しました。このProfileには、Step 4で準備したAzure SQL接続と設定が必要です。Azure SQLを必要としないLocal Application動作には、引き続き`resource` Profileを利用できます。

このStepのBootUI診断はLocal診断です。別途Security Reviewを実施せずに、Local専用Diagnostic EndpointをPublic公開しないでください。

---

## 9.1 BackendをLocal起動する

既存のIntelliJ IDEA Run Configurationを使用し、Java 21と目的のSpring ProfileでSpring Boot BackendをDebug起動します。完了した検証では次の設定を使用しました。

```text
Spring Profile: database
Port:           8080
```

保存済みIDE Configurationの代わりにMaven Wrapperを使用する場合は、`backend/`から実行し、IDEと同じProfileおよび環境設定を指定します。

Windows:

```powershell
cd backend
.\mvnw.cmd spring-boot:run -Dspring-boot.run.profiles=database
```

LinuxまたはmacOS:

```bash
cd backend
./mvnw spring-boot:run -Dspring-boot.run.profiles=database
```

Project Run ConfigurationがDatabaseまたはMicrosoft Entraの追加設定を供給する場合は、そのConfigurationを使用してください。SecretをRepositoryやこのDocumentへコピーしてはいけません。

次へ進む前に、ApplicationがPort `8080`でListenしていることを確認します。

---

## 9.2 ActuatorのHealthとMetricsを確認する

最初に標準Actuator Interfaceを確認します。

### Health

```bash
http --body GET :8080/actuator/health | jq .
```

Responseから、実行中Applicationが利用可能なHealth状態を報告しているか確認します。Health Componentに問題がある場合は、高水準診断を利用する前にそのComponentを調査します。

### 利用可能なMetrics

```bash
http --body GET :8080/actuator/metrics | jq .
```

個別Metricは名前をPathへ追加して確認します。

```bash
http --body GET :8080/actuator/metrics/jvm.memory.used | jq .
```

Runtime MetricsはBootUI GUIでも確認しました。GUIを使用せずに同じ情報を確認する必要がある場合、Actuatorが有効です。

### Request Mappings

Mappings全体のResponseは大きくなります。

```bash
http --body GET :8080/actuator/mappings | jq .
```

jqを使用し、BootUI Architecture Endpointだけに絞り込みます。

```bash
http --body GET :8080/actuator/mappings |
  jq '.contexts[].mappings.dispatcherServlets[].[]
      | select(.predicate | contains("/bootui/api/architecture"))
      | {predicate, handler}'
```

実行中Applicationから次のEndpointを確認しました。

| Method | Path | 用途 |
|---|---|---|
| `GET` | `/bootui/api/architecture` | 保存済みArchitecture結果の取得 |
| `POST` | `/bootui/api/architecture/scan` | 新しいArchitecture Scanの実行 |
| `GET` | `/bootui/api/architecture/rules/{ruleId}/violations` | Ruleごとの違反詳細取得 |

URLを推測したのではなく、実行中ApplicationのActuator MappingsからEndpointを特定しました。

---

## 9.3 BootUI GUIを使用する

Local Applicationが公開するBootUI Pageを開きます。このProjectで使用したDefault Integration Pathは次のとおりです。

```text
http://localhost:8080/bootui
```

GUIで実行中Process、Runtime Metrics、Architecture診断を確認します。複数のDiagnostic Viewが一つに整理されているため、探索的な作業にはGUIが適しています。

Architecture分析では次を行います。

1. Architecture Viewを開く。
2. Host Application Classに対してScanを実行する。
3. Rule、Severity、対象Class、Evidenceを確認する。
4. FindingとSource Codeを照合する。
5. 変更後にScanを再実行する。

Architecture RuleはProject非依存のHeuristicなHygiene Checkです。Project固有のArchUnit Test、Code Review、Architecture Reviewを置き換えるものではありません。

---

## 9.4 HTTPieとjqでArchitecture結果を取得する

REST APIを使用すると、GUIを開かずに同じDiagnostic Evidenceを取得できます。

保存済み結果全体を取得します。

```bash
http --body GET :8080/bootui/api/architecture | jq .
```

通常の確認では、Scan品質と件数を示すFieldだけに絞り込みます。

```bash
http --body GET :8080/bootui/api/architecture |
  jq '{
    status: .scan.status,
    classes: .classesAnalyzed,
    rules: .rulesEvaluated,
    violations: .violationsFound,
    analysisErrors: (.analysisErrors | length),
    usable: .evidence.usable,
    coverageComplete: .evidence.coverageComplete,
    truncated: .violationDetails.truncated
  }'
```

改善後の検証結果は次と同等でした。

```json
{
  "status": "SCANNED",
  "classes": 17,
  "rules": 42,
  "violations": 0,
  "analysisErrors": 0,
  "usable": true,
  "coverageComplete": true,
  "truncated": false
}
```

違反0件という値は、Scan自体が正常完了した場合にのみ意味があります。`violations`だけでなく、`status`、`analysisErrors`、`usable`、`coverageComplete`、`truncated`を同時に確認します。

---

## 9.5 CSRF保護を維持して新しいArchitecture Scanを実行する

`GET`は保存済みDataを取得し、Scan用`POST`は新しい操作を開始します。最初に直接POSTした結果は次のとおりでした。

```text
HTTP/1.1 403 Forbidden
Set-Cookie: XSRF-TOKEN=...
```

CSRFを無効化してはいけません。保護を有効なまま維持し、Session Cookieと対応するHeaderを送信します。

### 1. HTTPie Sessionを作成し、Tokenを取得する

```bash
http --session=bootui GET :8080/bootui/api/architecture
```

Responseには次のようなHeaderが含まれます。

```text
Set-Cookie: XSRF-TOKEN=<current-token>; Path=/
```

HTTPieはCookieを指定したSessionへ保存します。Responseから現在のToken値をコピーします。

### 2. 同じSessionでScanを実行する

```bash
http --session=bootui POST :8080/bootui/api/architecture/scan \
  X-XSRF-TOKEN:<current-token>
```

PowerShellでは1行で実行します。

```powershell
http --session=bootui POST :8080/bootui/api/architecture/scan X-XSRF-TOKEN:<current-token>
```

`<current-token>`を直前のGETで発行された値に置き換えます。TokenをSource ControlまたはDocumentへ保存しないでください。

### 3. 新しい結果を絞り込む

```bash
http --body --session=bootui POST :8080/bootui/api/architecture/scan \
  X-XSRF-TOKEN:<current-token> |
  jq '{
    status: .scan.status,
    classes: .classesAnalyzed,
    rules: .rulesEvaluated,
    violations: .violationsFound,
    usable: .evidence.usable,
    coverageComplete: .evidence.coverageComplete
  }'
```

成功した検証ではHTTP 200が返り、`scanId`と`scannedAt`が更新されました。保存済み結果を返しただけではなく、新しいScanが実行されたことを確認できます。

---

## 9.6 MCP Clientを接続する

BootUI MCP Serverは、Diagnostic操作をMCP互換Clientへ公開します。特定のAssistantに依存しません。

検証ではJetBrains AI AssistantをClientとして使用しました。

次の順序で接続します。

1. Spring Boot Backendを起動し、ActuatorとBootUIが利用可能であることを確認する。
2. MCP対応IDE ClientのMCP Server設定を開く。
3. 起動中BootUI Integrationが公開する接続情報を使用し、BootUI MCP Serverを登録する。
4. MCP Clientを開始または再接続する。
5. BootUI Diagnostic Toolが一覧に表示されることを確認する。
6. 最初にRead-onlyな診断Requestを実行する。
7. Code変更前に、MCP結果をActuator、BootUI GUI、REST APIのいずれかと比較する。

JetBrains IDEおよびAI AssistantのVersionによって、設定PanelとTransport Fieldは異なる可能性があります。Machine固有ConfigurationをCommitするのではなく、実行中BootUI Versionが示す接続情報を使用します。

次の空Local Fileが確認されました。

```text
.ai/mcp/mcp.json
```

PortableなServer定義は含まれていなかったため、Project Configurationとして扱いませんでした。Local IDE Stateを誤ってCommitしないよう、Repositoryでは`/.ai/`をIgnoreします。

### AI支援診断に適した質問例

MCP Clientへ依頼する範囲を限定した質問例:

- 現在問題を報告しているHealth Componentは何か。
- このLocal Processで通常と異なるRuntime Metricは何か。
- `com.example.backend`配下のClassに影響するArchitecture Findingは何か。
- 報告されたRuleを発生させたSource構造は何か。
- Code変更後の新しいScanでも同じFindingが残っているか。

回答は調査支援として扱います。ActionにつながるClaimはRuntime ResponseとSource Codeで確認します。

---

## 9.7 Runtime EvidenceとSource Codeを照合する

検証済みWorkflowは次を組み合わせました。

```text
BootUI Architecture Evidence
            +
IntelliJ IDEAで参照できるProject Source
            +
MCP ClientとしてのJetBrains AI Assistant
            |
            v
対象を限定したCode改善
```

最初のArchitecture Scanは1件の違反を報告しました。調査では、`VersionController`のField Injectionに対する`ARCH-SPRING-001`として特定されました。

変更前は、設定済みVersionをField Injectionで保持していました。

```java
@Value("${application.version}")
private String version;
```

改善後は、依存関係を明示し、FieldをImmutableにしました。

```java
private final String version;

public VersionController(
        @Value("${application.version}") String version) {
    this.version = version;
}
```

Endpointの動作は変更していません。

```text
GET /api/version
```

これは意図的に小さな改善です。Diagnostic FindingからSource Levelの仮説を作り、Codeを変更し、回帰テストで保護してから新しいRuntime Scanで検証しました。

---

## 9.8 専用回帰テストを追加する

`VersionControllerTest`は、Injection方式に依存せず、外部から観測できるAPI動作を検証します。

このTestでは次を使用します。

- `VersionController`用の`@WebMvcTest`
- 検証済みLocal設定と同じ`database` Profile
- Test値`application.version=test-version`
- `GET /api/version`を呼び出す`MockMvc`
- HTTP 200 Assertion
- `version`が`test-version`であることを確認するJSON Assertion

中心となるAssertion:

```java
mockMvc.perform(get("/api/version"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.version")
                .value("test-version"));
```

このTestにより、Field InjectionからConstructor Injectionへ変更してもEndpoint Contractが変化しないことを確認できます。API全体のAuthenticationとAuthorizationは既存Security Testで別途検証します。

---

## 9.9 Backend Testを実行する

`backend/`から実行します。

Windows:

```powershell
.\mvnw.cmd test
```

LinuxまたはmacOS:

```bash
./mvnw test
```

完了したStep 9検証の結果:

```text
22 tests passed
```

Architecture ScanはTestの代替ではありません。TestはApplication Behaviorを検証し、BootUI ScanはCompile済みApplication Classに対してArchitecture Hygiene Ruleを評価します。

---

## 9.10 再Scanして結果を比較する

Controller変更とTest成功後、次を行います。

1. 更新済みCompile ClassをScanするため、Local ApplicationをRestartまたはRebuildする。
2. Session GETで現在のCSRF Tokenを取得する。
3. 新しいArchitecture Scanを実行する。
4. Scan品質Fieldと違反件数を確認する。
5. 元のRuleが報告されないことを確認する。

検証済みの比較結果:

| 確認項目 | 改善前 | 改善後 |
|---|---:|---:|
| Backend Test | 既存Suiteと新規回帰テスト | 22件成功 |
| Architecture違反 | 1 | 0 |
| 分析Class | 17 | 17 |
| 評価Rule | 42 | 42 |
| 再Scan後のAnalysis Error | — | 0 |
| 再Scan後のEvidence Usable | — | `true` |
| 再Scan後のCoverage Complete | — | `true` |

これにより、完全なLocal Loopを確認できました。

```text
Observe -> Investigate -> Change -> Test -> Re-scan -> Verify
```

---

## 9.11 Diagnostic生成物をGit管理対象外にする

Local診断ではMachine固有Fileが生成されました。

```text
.ai/mcp/mcp.json
backend/.bootui/heap-dumps/*.hprof
```

確認したHeap Dumpは約66 MiBでした。Heap DumpにはApplication Data、Credential、Token、その他Memory上の値が含まれる可能性があります。Commitしてはいけません。

Repositoryでは責務ごとにIgnore Ruleを配置します。

Root `.gitignore`:

```gitignore
/.ai/
```

`backend/.gitignore`:

```gitignore
/.bootui/
```

責務に近い場所でRuleを管理することで意図が明確になります。Root-level IDE StateはRepository全体のLocal Stateであり、BootUI OutputはBackend Moduleに属します。

---

## 9.12 検証Checklist

Step 9完了前に次を確認します。

### Local起動

- [ ] Java 21が有効である。
- [ ] 目的のSpring Profileが有効である。
- [ ] Backendが`http://localhost:8080`でListenしている。
- [ ] `database` Profile使用時に必要なDatabase接続が利用可能である。

### Actuator

- [ ] `/actuator/health`が利用可能なResponseを返す。
- [ ] `/actuator/metrics`にRuntime Metricsが表示される。
- [ ] `/actuator/mappings`に期待するBootUI Architecture Routeが含まれる。

### BootUI GUI

- [ ] Local BootUI Pageが開く。
- [ ] Runtime情報とMetricsを確認できる。
- [ ] Architecture ViewでScanを実行し、Findingを確認できる。

### REST API

- [ ] `GET /bootui/api/architecture`が保存済み結果を返す。
- [ ] jqでScan品質と件数Fieldを抽出できる。
- [ ] CSRF StateなしのPOSTが拒否される。
- [ ] Session GETで`XSRF-TOKEN`を取得できる。
- [ ] 対応する`X-XSRF-TOKEN` HeaderでScan POSTが成功する。
- [ ] 成功したPOSTで新しい`scanId`または`scannedAt`を確認できる。

### MCPと支援調査

- [ ] MCP ClientがBootUI MCP Serverへ接続できる。
- [ ] BootUI Diagnostic ToolがClientから見える。
- [ ] Runtime Claimを直接取得したDiagnostic Evidenceと照合する。
- [ ] JetBrains AI AssistantをClientの一例として扱い、BootUIの依存関係とはしない。

### CodeとTest

- [ ] `VersionController`がConstructor Injectionを使用する。
- [ ] `VersionControllerTest`が`/api/version` Contractを保護する。
- [ ] Backend全22テストが成功する。
- [ ] 新しいArchitecture Scanが違反0件を報告する。
- [ ] ScanがAnalysis Errorなし、Evidence Usable、Coverage Completeを報告する。

### Repository Hygiene

- [ ] `.ai/`をCommitしない。
- [ ] `backend/.bootui/`をCommitしない。
- [ ] Heap DumpをSensitiveなLocal Diagnostic Artifactとして扱う。

---

## Troubleshooting

### `bootui` Commandが見つからない

Spring Boot Application内のBootUI Integrationは、Workstationに別の`bootui` CommandがInstallされていることを意味しません。

Step 9ではStandalone CLIを必要としませんでした。実行中ApplicationのBootUI REST APIをHTTPieとjqで使用します。

### Actuator Mappingsの出力が多すぎる

Response全体を表示せず、JSONをFilterします。

```bash
http --body GET :8080/actuator/mappings |
  jq '.contexts[].mappings.dispatcherServlets[].[]
      | select(.predicate | contains("/bootui/api/architecture"))
      | {predicate, handler}'
```

### Architecture Scanが`403 Forbidden`を返す

次をすべて確認します。

- GETとPOSTが同じHTTPie Sessionを使用している。
- GET Responseが`XSRF-TOKEN`を発行している。
- POSTがTokenを`X-XSRF-TOKEN`として送信している。
- Token値が現在のものである。
- Token値へ`Path`属性または末尾Semicolonを含めていない。

Diagnostic POSTを成功させるためだけにCSRFを無効化してはいけません。

### jqのすべてのFieldが`null`になる

最初にHTTP StatusとFilter前Responseを確認します。

```bash
http POST :8080/bootui/api/architecture/scan
```

検証では、`403 Forbidden` Error Responseへ成功時用jq Filterを適用したため、すべて`null`になっていました。

### Source変更後もFindingが残る

次を確認します。

- 変更済みSourceがCompileされている。
- 更新済みClassでApplicationをRestartしている。
- POSTが保存済み結果取得ではなく新しいScanを実行している。
- `scanId`または`scannedAt`が更新されている。
- Scanが引き続きUsableかつCompleteなEvidenceを報告している。

### MCP ClientからBootUI Toolが見えない

次を確認します。

- Spring Boot Applicationが起動している。
- BootUI MCP Serverが有効なLocal Configurationで有効になっている。
- Clientが実行中BootUI Version用の接続情報を使用している。
- Application起動後にClientを再接続した。
- Local FirewallまたはProxyがTransportをBlockしていない。

Local `.ai/mcp/mcp.json`を有効なProject Configurationだと仮定してはいけません。確認したFileは空であり、Machine固有Stateは意図的にIgnoreしました。

---

## 関連File

Step 9で主に使用または変更するFile:

```text
.gitignore
backend/.gitignore
backend/pom.xml
backend/src/main/java/com/example/backend/VersionController.java
backend/src/test/java/com/example/backend/VersionControllerTest.java
docs/step09-spring-boot-local-diagnostics.md
docs/step09-spring-boot-local-diagnostics.ja.md
README.md
README.ja.md
```

Spring Boot、Actuator、BootUI、Local Runの正確なConfigurationはBackend Projectで管理します。このDocumentはSecretやMachine固有MCP設定を複製せず、検証済みの操作と診断Workflowを記録します。

---

## 完了状態

Step 9完了後、Projectには再現可能なSpring Boot Local診断Loopがあります。

```text
Actuator / BootUI / REST API / MCP
                |
                v
        Runtime Evidence
                |
                v
       Source Investigation
                |
                v
    Focused Code Improvement
                |
                v
       22 Tests Passed
                |
                v
Architecture Findings: 1 -> 0
```

Local診断をGUI、Script可能なREST Interface、MCP Clientのいずれからも実行できることを確認しました。また、支援診断は、提案した変更をTestで保護し、新しいRuntime Scanで検証するまで完了とは扱いません。

Step 10では、このLocalかつ単一Applicationの可視性を、OpenTelemetryとApache SkyWalkingによるHTTP、Spring Boot、Azure SQLを横断するDistributed Tracingへ拡張できます。
