# Step 9: Spring Boot Local Diagnostics

In Step 9, the Spring Boot backend gains a local diagnostic workflow built around Spring Boot Actuator, BootUI, the BootUI REST API, and the BootUI MCP Server. As part of this introduction, `backend/pom.xml` adds the Spring Boot Actuator starter and BootUI Spring Boot starter 2.6.0 dependencies that enable these diagnostics.

The purpose of this step is to inspect a running application, connect runtime evidence to source code, make a focused improvement, and verify the result. AI assistance is one diagnostic path, not the primary subject of the step.

The completed local diagnostic architecture is:

```text
Developer
   |
   +-- Actuator -------------------> health, metrics, mappings
   |
   +-- BootUI GUI -----------------> interactive runtime diagnostics
   |
   +-- HTTPie + jq ----------------> BootUI REST API
   |                                  |
   |                                  `-- Architecture scan
   |
   `-- MCP client -----------------> BootUI MCP Server
                                      |
                                      `-- runtime evidence for assisted analysis

                         Local Spring Boot backend
                                      |
                                      `-- application classes and configuration
```

JetBrains AI Assistant was used as the verified MCP client. The MCP Server itself is client-independent and can be used by another compatible MCP client.

---

## Goals

The goals of this step are to:

- add the Spring Boot Actuator and BootUI 2.6.0 dependencies to `backend/pom.xml`;
- inspect local Spring Boot health, metrics, and request mappings with Actuator;
- use the BootUI GUI for interactive runtime diagnostics;
- discover and call BootUI REST endpoints with HTTPie and jq;
- preserve CSRF protection while invoking a state-changing BootUI operation;
- expose diagnostic capabilities through the BootUI MCP Server;
- use JetBrains AI Assistant to correlate runtime evidence with source code;
- improve `VersionController` from field injection to constructor injection;
- protect the behavior with a focused MVC regression test;
- verify that all 22 backend tests pass;
- re-run the Architecture scan and reduce findings from one to zero;
- keep local diagnostic artifacts out of Git.

---

## Step 9 dependency setup

Step 9 introduces the diagnostic libraries through `backend/pom.xml`. The Spring Boot Actuator starter supplies the standard health, metrics, and mapping endpoints used in this workflow:

```xml
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>
```

BootUI 2.6.0 supplies the GUI, REST API, Architecture diagnostics, and MCP Server used later in this document:

```xml
<dependency>
    <groupId>com.julien-dubois.bootui</groupId>
    <artifactId>bootui-spring-boot-starter</artifactId>
    <version>2.6.0</version>
</dependency>
```

These dependency additions were already committed in `45f1a97` and are included in the published `v0.9.0` tag. No additional `pom.xml` change or release-tag rewrite is required; this section records them explicitly as part of the Step 9 introduction.

---

## Diagnostic responsibilities

Step 9 uses several interfaces because they serve different purposes.

| Interface | Responsibility | Typical use |
|---|---|---|
| Spring Boot Actuator | Raw application health, metrics, and endpoint metadata | Direct inspection and endpoint discovery |
| BootUI GUI | Human-oriented visualization and diagnostic actions | Interactive local investigation |
| BootUI REST API | Scriptable access to BootUI diagnostic data and actions | HTTPie, jq, and future automation |
| BootUI MCP Server | MCP tools backed by the running application | Diagnostic access from compatible MCP clients |
| JetBrains AI Assistant | One verified MCP client | Correlate runtime findings with project source |

These interfaces complement one another. Actuator is the source of standard Spring Boot operational data. BootUI provides higher-level diagnostics. MCP does not replace the GUI or REST API; it exposes diagnostic operations to an MCP client.

---

## Prerequisites

Complete the previous steps before starting Step 9.

The verified environment used:

- Java 21;
- Spring Boot 4.1.3;
- the Maven Wrapper;
- IntelliJ IDEA for local debug execution;
- Spring Boot Actuator;
- BootUI with its GUI, REST API, Architecture diagnostics, and MCP Server;
- JetBrains AI Assistant as an MCP client;
- HTTPie;
- jq.

The backend runs locally at:

```text
http://localhost:8080
```

The verified investigation used the `database` Spring profile. That profile requires the existing Azure SQL connectivity and configuration from Step 4. The `resource` profile remains available for local application behavior that does not require Azure SQL.

BootUI diagnostics in this step are local diagnostics. Do not expose local-only diagnostic endpoints publicly without a separate security review.

---

## 9.1 Start the backend locally

Use the existing IntelliJ IDEA run configuration and start the Spring Boot backend in Debug mode with Java 21 and the intended Spring profile. The completed verification used:

```text
Spring profile: database
Port:           8080
```

If the Maven Wrapper is used instead of the saved IDE configuration, run it from `backend/` and supply the same profile and environment configuration used by the IDE.

Windows:

```powershell
cd backend
.\mvnw.cmd spring-boot:run -Dspring-boot.run.profiles=database
```

Linux or macOS:

```bash
cd backend
./mvnw spring-boot:run -Dspring-boot.run.profiles=database
```

Use the project run configuration when it supplies additional database or Microsoft Entra settings. Do not copy secrets into the repository or into this document.

Before continuing, confirm that the application is listening on port `8080`.

---

## 9.2 Inspect Actuator health and metrics

Start with the standard Actuator interfaces.

### Health

```bash
http --body GET :8080/actuator/health | jq .
```

The response confirms whether the running application reports a usable health state. When a health component reports a problem, investigate that component before relying on higher-level diagnostics.

### Available metrics

```bash
http --body GET :8080/actuator/metrics | jq .
```

Inspect an individual metric by appending its name. For example:

```bash
http --body GET :8080/actuator/metrics/jvm.memory.used | jq .
```

The BootUI GUI was also used to view runtime metrics. Actuator remains useful when the same information must be inspected without the GUI.

### Request mappings

The full mappings response is large:

```bash
http --body GET :8080/actuator/mappings | jq .
```

Use jq to restrict it to the BootUI Architecture endpoints:

```bash
http --body GET :8080/actuator/mappings |
  jq '.contexts[].mappings.dispatcherServlets[].[]
      | select(.predicate | contains("/bootui/api/architecture"))
      | {predicate, handler}'
```

The running application reported:

| Method | Path | Purpose |
|---|---|---|
| `GET` | `/bootui/api/architecture` | Retrieve the saved Architecture result |
| `POST` | `/bootui/api/architecture/scan` | Run a new Architecture scan |
| `GET` | `/bootui/api/architecture/rules/{ruleId}/violations` | Retrieve violation details for a rule |

This endpoint discovery came from the running application's Actuator mappings rather than from an assumed URL.

---

## 9.3 Use the BootUI GUI

Open the BootUI page exposed by the local application. With the default integration path used by the project, use:

```text
http://localhost:8080/bootui
```

Use the GUI to inspect the running process, runtime metrics, and Architecture diagnostics. The GUI is the most convenient path for exploratory work because it organizes multiple diagnostic views in one place.

For Architecture analysis:

1. open the Architecture view;
2. run a scan against the host application's classes;
3. inspect the rule, severity, affected class, and evidence;
4. correlate the finding with the source code;
5. re-run the scan after a change.

The Architecture rules are heuristic, project-agnostic hygiene checks. They complement, but do not replace, project-specific ArchUnit tests, code review, or an architecture review.

---

## 9.4 Retrieve an Architecture result with HTTPie and jq

The REST API provides the same diagnostic evidence without requiring the GUI.

Retrieve the full saved result:

```bash
http --body GET :8080/bootui/api/architecture | jq .
```

For routine checks, reduce the response to the fields that establish scan quality and result counts:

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

The completed post-improvement verification returned the equivalent of:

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

A zero finding count is meaningful only when the scan itself completed successfully. Check `status`, `analysisErrors`, `usable`, `coverageComplete`, and `truncated` together with `violations`.

---

## 9.5 Run a new Architecture scan with CSRF protection

A `GET` retrieves saved data, while the scan `POST` starts a new operation. The first direct POST returned:

```text
HTTP/1.1 403 Forbidden
Set-Cookie: XSRF-TOKEN=...
```

The correct response is not to disable CSRF. Keep the protection enabled and send the session cookie and matching header.

### 1. Create an HTTPie session and obtain a token

```bash
http --session=bootui GET :8080/bootui/api/architecture
```

The response includes a header similar to:

```text
Set-Cookie: XSRF-TOKEN=<current-token>; Path=/
```

HTTPie stores the cookie in the named session. Copy the current token value from the response.

### 2. Run the scan with the same session

```bash
http --session=bootui POST :8080/bootui/api/architecture/scan \
  X-XSRF-TOKEN:<current-token>
```

In PowerShell, run the command on one line:

```powershell
http --session=bootui POST :8080/bootui/api/architecture/scan X-XSRF-TOKEN:<current-token>
```

Replace `<current-token>` with the value issued by the preceding GET. Do not store a token in source control or documentation.

### 3. Reduce the new result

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

The successful verification returned HTTP 200. Its `scanId` and `scannedAt` changed, confirming that a new scan ran rather than merely returning the saved result.

---

## 9.6 Connect an MCP client

The BootUI MCP Server exposes diagnostic operations to an MCP-compatible client. It is not tied to a specific assistant.

The verified client was JetBrains AI Assistant.

Use this sequence:

1. start the Spring Boot backend and confirm Actuator and BootUI are available;
2. open the MCP server configuration in the MCP-capable IDE client;
3. register the BootUI MCP Server using the connection information exposed by the active BootUI integration;
4. start or reconnect the MCP client;
5. confirm that BootUI diagnostic tools are listed;
6. run a read-only diagnostic request first;
7. compare the MCP result with Actuator, the BootUI GUI, or the REST API before changing code.

The exact settings panel and transport fields can vary by JetBrains IDE and AI Assistant version. Use the connection information reported by the running BootUI version instead of committing a machine-specific configuration.

An empty local file was observed at:

```text
.ai/mcp/mcp.json
```

It did not contain a portable server definition and was not treated as project configuration. The repository ignores `/.ai/` so local IDE state is not committed accidentally.

### Useful assisted diagnostic questions

Examples of bounded questions for an MCP client include:

- What health components are currently reporting a problem?
- Which runtime metrics are unusual for this local process?
- What Architecture findings affect classes under `com.example.backend`?
- Which source construct triggered the reported rule?
- After the code change, does a new scan still report the same finding?

Treat the answer as an investigation aid. Confirm actionable claims against the runtime response and source code.

---

## 9.7 Correlate runtime evidence with source code

The verified workflow combined:

```text
BootUI Architecture evidence
            +
project source available in IntelliJ IDEA
            +
JetBrains AI Assistant as the MCP client
            |
            v
focused code improvement
```

The initial Architecture scan reported one finding, identified during the investigation as `ARCH-SPRING-001`, for field injection in `VersionController`.

Before the change, the controller stored the configured version with field injection:

```java
@Value("${application.version}")
private String version;
```

The improvement made the dependency explicit and the field immutable:

```java
private final String version;

public VersionController(
        @Value("${application.version}") String version) {
    this.version = version;
}
```

The endpoint behavior was unchanged:

```text
GET /api/version
```

This is a deliberately small improvement. The diagnostic finding led to a source-level hypothesis; the code change was then protected by a regression test and verified by a new runtime scan.

---

## 9.8 Add a focused regression test

`VersionControllerTest` verifies the observable API behavior independently of the injection style.

The test uses:

- `@WebMvcTest` for `VersionController`;
- the `database` profile used by the verified local setup;
- `application.version=test-version` as the test value;
- `MockMvc` to call `GET /api/version`;
- an HTTP 200 assertion;
- a JSON assertion that `version` is `test-version`.

The core assertion is:

```java
mockMvc.perform(get("/api/version"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.version")
                .value("test-version"));
```

This test confirms that migration from field injection to constructor injection does not change the endpoint contract. Authentication and authorization for the complete API are covered separately by the existing security tests.

---

## 9.9 Run the backend tests

From `backend/`, run:

Windows:

```powershell
.\mvnw.cmd test
```

Linux or macOS:

```bash
./mvnw test
```

The completed Step 9 verification reported:

```text
22 tests passed
```

A successful Architecture scan is not a replacement for tests. The tests verify application behavior; the BootUI scan evaluates architecture hygiene rules against compiled application classes.

---

## 9.10 Re-scan and compare the result

After the controller change and successful tests:

1. restart or rebuild the local application so the scan sees the updated compiled class;
2. obtain a current CSRF token with the session GET;
3. run a new Architecture scan;
4. check scan quality fields and finding counts;
5. confirm that the original rule is no longer reported.

The verified comparison was:

| Check | Before improvement | After improvement |
|---|---:|---:|
| Backend tests | Existing suite plus the new regression test | 22 passed |
| Architecture findings | 1 | 0 |
| Classes analyzed | 17 | 17 |
| Rules evaluated | 42 | 42 |
| Analysis errors after re-scan | — | 0 |
| Evidence usable after re-scan | — | `true` |
| Coverage complete after re-scan | — | `true` |

The result establishes a complete local loop:

```text
Observe -> investigate -> change -> test -> re-scan -> verify
```

---

## 9.11 Keep generated diagnostic data out of Git

Local diagnostics created machine-specific files:

```text
.ai/mcp/mcp.json
backend/.bootui/heap-dumps/*.hprof
```

The observed heap dump was approximately 66 MiB. Heap dumps can contain application data, credentials, tokens, and other in-memory values. They must not be committed.

The repository uses scoped ignore rules:

Root `.gitignore`:

```gitignore
/.ai/
```

`backend/.gitignore`:

```gitignore
/.bootui/
```

Keeping the rules near their responsibility boundary makes the intent clear: root-level IDE state is repository-wide local state, while BootUI output belongs to the backend module.

---

## 9.12 Verification checklist

Before considering Step 9 complete, verify the following.

### Local startup

- [ ] Java 21 is active.
- [ ] The intended Spring profile is active.
- [ ] The backend listens on `http://localhost:8080`.
- [ ] Required database connectivity is available when the `database` profile is used.

### Actuator

- [ ] `/actuator/health` returns a usable response.
- [ ] `/actuator/metrics` lists runtime metrics.
- [ ] `/actuator/mappings` exposes the expected BootUI Architecture routes.

### BootUI GUI

- [ ] The local BootUI page opens.
- [ ] Runtime information and metrics can be inspected.
- [ ] The Architecture view can run a scan and show findings.

### REST API

- [ ] `GET /bootui/api/architecture` returns a saved result.
- [ ] jq reduces the result to scan quality and count fields.
- [ ] A POST without the required CSRF state is rejected.
- [ ] A session GET obtains `XSRF-TOKEN`.
- [ ] The matching `X-XSRF-TOKEN` header allows the scan POST.
- [ ] The successful POST returns a new `scanId` or `scannedAt`.

### MCP and assisted investigation

- [ ] The MCP client connects to the BootUI MCP Server.
- [ ] BootUI diagnostic tools are visible to the client.
- [ ] Runtime claims are checked against direct diagnostic evidence.
- [ ] JetBrains AI Assistant is treated as one client, not as a BootUI dependency.

### Code and tests

- [ ] `VersionController` uses constructor injection.
- [ ] `VersionControllerTest` protects the `/api/version` contract.
- [ ] All 22 backend tests pass.
- [ ] A fresh Architecture scan reports zero findings.
- [ ] The scan reports no analysis errors, usable evidence, and complete coverage.

### Repository hygiene

- [ ] `.ai/` is not committed.
- [ ] `backend/.bootui/` is not committed.
- [ ] Heap dumps are handled as sensitive local diagnostic artifacts.

---

## Troubleshooting

### `bootui` is not recognized as a command

The BootUI integration inside the Spring Boot application does not imply that a separate `bootui` command is installed on the workstation.

A standalone CLI was not required for this step. Use the running application's BootUI REST API with HTTPie and jq.

### Actuator mappings output is too large

Filter the JSON instead of printing the complete response:

```bash
http --body GET :8080/actuator/mappings |
  jq '.contexts[].mappings.dispatcherServlets[].[]
      | select(.predicate | contains("/bootui/api/architecture"))
      | {predicate, handler}'
```

### Architecture scan returns `403 Forbidden`

Confirm all of the following:

- the GET and POST use the same HTTPie session;
- the GET response issued `XSRF-TOKEN`;
- the POST sends the token as `X-XSRF-TOKEN`;
- the token value is current;
- the token is copied without the `Path` attribute or trailing semicolon.

Do not disable CSRF merely to make the diagnostic POST succeed.

### jq returns `null` for every field

First inspect the HTTP status and unfiltered response:

```bash
http POST :8080/bootui/api/architecture/scan
```

In the verified investigation, the nulls came from applying the success-response jq filter to a `403 Forbidden` error response.

### The finding remains after the source change

Verify that:

- the changed source was compiled;
- the application was restarted with the new class;
- the POST ran a new scan rather than retrieving the saved result;
- `scanId` or `scannedAt` changed;
- the scan still reports usable and complete evidence.

### The MCP client cannot see BootUI tools

Verify that:

- the Spring Boot application is running;
- the BootUI MCP Server is enabled in the active local configuration;
- the client uses the connection information for the running BootUI version;
- the client was reconnected after the application started;
- local firewall or proxy settings do not block the transport.

Do not assume that a local `.ai/mcp/mcp.json` file is valid project configuration. The observed file was empty and machine-specific state was intentionally ignored.

---

## Related files

Step 9 primarily uses or changes:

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

The exact Spring Boot, Actuator, BootUI, and local run configuration remains in the backend project. This document records the verified operating and diagnostic workflow without duplicating secrets or machine-specific MCP settings.

---

## Outcome

After Step 9, the project has a repeatable local Spring Boot diagnostic loop:

```text
Actuator / BootUI / REST API / MCP
                |
                v
        Runtime evidence
                |
                v
       Source investigation
                |
                v
    Focused code improvement
                |
                v
       22 tests passed
                |
                v
Architecture findings: 1 -> 0
```

The completed work demonstrates that local diagnostics can be performed through a GUI, a scriptable REST interface, or an MCP client. It also demonstrates that an assisted diagnosis is not considered complete until the proposed change is protected by tests and verified with a fresh runtime scan.

Step 10 can now extend this local, single-application visibility into distributed tracing across HTTP, Spring Boot, and Azure SQL with OpenTelemetry and Apache SkyWalking.
