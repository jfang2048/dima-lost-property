# DIMA Lost Property — Project Design and Implementation Instructions

## 1. Objective and constraints

Build a small, working mobile prototype for the Trenord Lost Property proposal (Politecnico di Milano, DIMA). Connect passenger loss reports to staff records of recovered items, suggest matches, and let an operator verify ownership and arrange return. Demonstrate the complete process on a real device or emulator.

Use the Unix philosophy as the engineering rule: each component does one thing well; compose small components through explicit interfaces; use simple data formats; prefer working software over speculative abstractions. Keep the system easy to read, run, test and change.

Implement **one Flutter application, one HTTP server and one SQLite database**. Do not build a second application for staff or operators. Do not integrate Trenord production systems. Use synthetic data and a limited collection of journeys and storage locations. No microservices, message broker, Redis, PostGIS, AI model, map SDK, separate admin website, or real-time chat is needed. Add no dependency or feature without a concrete requirement.

The course slides specify evaluation criteria and prototype functionality, not a mandatory backend stack. The choices in this document are implementation decisions, not additional course requirements. Do not claim that course requirements are satisfied until demonstrated and tested.

## 2. Source of truth

Follow these materials, in this order for their respective scope:

| Course material | Relevant content |
| --- | --- |
| Introduction.pdf, pp. 6–9, 20, 34–35 | Project negotiation; evaluation and deliverables; client-server systems; concise UI and user control |
| TreNord.pdf, pp. 11–14 | Lost Property essential prototype features, scope, data access, learning challenge and final demonstration |
| Flutter.pdf, “Better architectures”, “The Riverpod mental model”, “Repository, Notifier, and AsyncNotifier” | Separate UI, state and HTTP; immutable models; asynchronous state |
| Lab 1 Stateless Widgets | Widget composition and Material UI |
| Lab 2 Stateful Widgets | Local state, navigation, screens |
| Lab 3 State and Real Data | HTTP, JSON, asynchronous data and error states |
| Lab 4 One App, Every Screen | Riverpod, adaptive layout, navigation rail, wide screens |
| Lab 5 An App That Remembers, “The whole app, from above” | Four layers: widgets → providers → repositories → outside; persistence, permissions, notifications and tests |

Lab examples are teaching patterns, not a requirement to reproduce every weather-app feature. The course requires a significant test campaign, multiple threads, external services (not just Firebase), meaningful screens, appropriate data use, multiple device classes and design/test documentation. Trenord requires the five functions in Section 3. AI matching is optional; the operator makes the final return decision.

Administrative requirements: negotiate the project with the teacher; the introductory slides specify three members per team and in-person presentations (exceptions noted there), on official dates. Confirm any exception and additional submission instructions separately. Do not invent a repository naming rule, deadline, grading weight or coverage threshold.

## 3. Essential functionality

| ID | Actor | Acceptance requirement |
| --- | --- | --- |
| FR1 | Passenger | Submit a lost-item report: category, description, distinguishing details, journey, date and approximate time. View own cases only. |
| FR2 | Staff | Register a recovered item: category, photo, journey, on-board location when known, and storage location. Search authorized records. |
| FR3 | System | Suggest ranked matches based on category, journey, time and descriptive features. A suggestion never establishes ownership. |
| FR4 | Operator | Search and review candidate matches, contact passenger, verify ownership, arrange collection and record return/closure. Reject incorrect matches. |
| FR5 | Passenger | Privately check case status and receive notifications; never receive full inventory or confidential verification details. |

Use three roles: `passenger`, `staff`, `operator`. Enforce authorization in the server for every relevant operation; hiding UI controls is not security. Staff record finds; operators review reports and inventory and manage returns. Passenger access is limited to their own reports and public-facing status/collection instructions.

## 4. Architecture

```mermaid
flowchart TD
    subgraph App[Flutter app]
        W[Widgets and screens] --> P[Riverpod providers and notifiers]
        P --> R[Repositories]
        R --> L[Local settings JSON]
        R --> D[Device camera and photo processing]
    end
    R -->|HTTPS / JSON| A[REST API]
    subgraph Server[Single Python server]
        A --> S[Business logic and authorization]
        S --> M[Matching function]
        S --> B[(SQLite)]
        S --> F[Private photo files]
        S --> N[Notification adapter]
    end
    N --> E[External email API]
```

The client follows the exact four-layer separation presented in Lab 5: widgets → providers → repositories → outside. Local UI state (form inputs, selected tab) stays in the widget; shared or remote state belongs in Riverpod. Use immutable Dart models, `Notifier` for ordinary shared state, `AsyncNotifier` for remote state and mutations. Use `ref.watch` for rendering, `ref.read` for actions; handle loading, data and error explicitly. No network calls from widget `build()` methods. The server is the authoritative source of business data and validates state changes.

### Technology choices

| Concern | Implementation |
| --- | --- |
| Mobile | Flutter/Dart, Material 3, Riverpod, `http` |
| Local persistence | `path_provider` and JSON for non-sensitive preferences, as in Lab 5 |
| Backend | Python/FastAPI, standard SQLite support, parameterized SQL |
| Photos | Camera/gallery selection, private server filesystem; photo metadata in SQLite |
| External service | One real transactional email HTTP API (e.g. Resend; choose/configure only one) |
| Tests | `flutter_test`, Flutter `integration_test`, pytest |

Use stable versions compatible with the installed SDK; commit the Flutter lockfile and pin Python dependencies. Use HTTPS when deployed; plain HTTP only for documented local development. No credentials in Git, app source or URLs. A test email adapter is allowed for deterministic tests, but a real external API integration and a successful live test are needed for the external-service demonstration. Provider account/API key is an external prerequisite; do not fabricate one. Verify the provider's actual API contract when implementing it.

## 5. Data and workflow

Keep four principal data models. A small additional session table may be used for authentication.

| Model | Minimum fields |
| --- | --- |
| User | id, email, password_hash, role |
| LostReport | id, passenger_id, category, description, private_distinguishing_details, journey_id, occurred_at, status, collection_instructions, created_at, updated_at |
| FoundItem | id, staff_id, category, description/observed features, journey_id, found_at, on_board_location (nullable), storage_location, photo_path, status |
| Match | id, report_id, found_item_id, score, status, operator_id (nullable), verification_note (nullable), updated_at |

Use ISO 8601 timestamps with timezone; normalize timestamps before comparison. Use a small fixture of journey IDs, names and stations for selection; no timetable engine. Preserve distinguishing details and staff photos for authorized staff/operator use only; omit them from passenger responses. Use opaque IDs, unique report/item pair constraints, foreign keys and transactions. Photo files are private, served only after server authorization; validate content type and size, generate filenames server-side and strip metadata during processing.

### Case lifecycle

```mermaid
stateDiagram-v2
    [*] --> Open: Loss reported
    Open --> Verifying: Operator selects candidate
    Verifying --> Open: Candidate rejected
    Verifying --> ReadyForReturn: Ownership verified
    ReadyForReturn --> Closed: Physical return confirmed
    Closed --> [*]
```

Suggested matches are separate records and do not automatically advance a case. Candidate states: `suggested`, `reviewing`, `rejected`, `verified`, `returned`. Item states: `stored`, `reserved`, `returned`. Reserve an item atomically on verification; prevent one recovered item from being returned twice, and prevent multiple active verified matches for a report. Reject invalid transitions at the server, including closure before verification. An operator records the verification outcome and collection instructions; close only after actual return is confirmed. On rejection the report remains searchable and other candidates remain available. Do not expose internal verification notes to passengers.

### Matching (small deterministic function)

When a loss or found item is registered, generate suggestions for eligible opposite records; allow operator search even if no suggestion is generated. Initially filter by same category and compatible journey (same fixture journey ID in the prototype), then rank by approximate time and simple normalized keyword overlap between descriptions. Use fixed, documented scoring rules, deterministic tie-breaking, and a configurable time window; define fixture cases and test expected ranking. Missing descriptions contribute no text similarity. Never compare private verification answers in public-facing results. Keep rejected pairs rejected and exclude reserved/returned items from new suggestions. No AI or machine learning dependency.

### Notifications and privacy

On operator selection/contact and collection readiness (and optionally closure), send a minimal email through the external adapter; no secret ownership details in the message. Keep case state separate from email delivery. Record delivery outcome without sensitive content; show failure and allow an authorized retry. Do not mark an email sent if the provider failed. Avoid duplicate notifications on ordinary retries; document any remaining ambiguity after a network timeout. In tests use a fake adapter and explicitly test failure. No push infrastructure is required for this prototype.

Use synthetic accounts, journeys and photos; no real Trenord data without permission. Verify current operational process, existing digitization and unmet needs with the project contact if access is available; record unanswered items as assumptions, not facts. Define role permissions as above and a prototype retention policy: closed case data/photos are eligible for deletion after 30 days, subject to project contact approval before using real data. Provide an operator/developer cleanup command or documented controlled deletion procedure, including photo deletion. No actual personal data in seed files or logs. Store passwords with a vetted salted password-hashing implementation; server issues expiring opaque session tokens, stored hashed on server; clear session on logout. Keep tokens in memory for the prototype (sign in again on restart); do not store them in plain JSON.

## 6. UI and devices

Use one app with role-specific destinations. Only implement these screens (reuse common list/detail/form widgets):

| Screen | Purpose |
| --- | --- |
| Sign in | Authenticate and load role |
| Report loss | Passenger input and submission |
| My cases / Case detail | Passenger status and collection instructions |
| Record found item | Staff form, camera/photo and storage location |
| Inventory / Item detail | Staff/operator search and authorized details |
| Cases / Match review | Operator review, contact, verify/reject, arrange return and close |

Follow Lab 4: narrow layouts use `NavigationBar`, wide layouts use `NavigationRail` and list/detail panes (start at 600 logical pixels, as in the lab). Test phone and tablet, portrait and landscape. Use Material 3 defaults, concise labels, visible progress/status, sensible validation and loading/error/retry states. Do not request camera permission at startup; request it when needed, handle denial and cancellation. Do not add a separate onboarding flow, visual design system or unnecessary settings screens.

Use `Isolate.run` (or `compute` on native Flutter) for CPU-bound photo resizing/compression with a pure Dart image-processing function; return processed bytes to the UI isolate before uploading. Keep camera/plugin calls on the main isolate. Demonstrate on a native device/emulator that the UI remains responsive and test the pure function. HTTP and disk I/O use `async/await`, which by itself does not demonstrate multiple threads. This isolate task is a proposed way to meet the course concurrency criterion; explain it in the design document.

## 7. Repository layout

Use the generated Flutter structure under `app/`; retain generated platform files needed for supported targets. Start with small modules and split files only when responsibility or size warrants it.

```text
README.md
AGENTS.md
.gitignore
.env.example
app/
  lib/
    main.dart
    models/
    screens/
    widgets/
    providers/
    repositories/
  test/
  integration_test/
  pubspec.yaml
  pubspec.lock
server/
  main.py
  db.py
  models.py
  auth.py
  matching.py
  notifications.py
  tests/
  requirements.txt
  seed.py
  schema.sql
docs/
  design.md
  testing.md
```

Keep API routes in `main.py` initially; split when necessary. Use the `repositories/` directory for HTTP, local preferences and device adapters. Keep local database files, uploaded images, keys, `.env`, build outputs and caches out of Git. `.env.example` contains placeholders only. README must give exact reproducible setup, seed, server start, Flutter run and test commands, including emulator networking (Android emulator host address; physical device LAN or HTTPS endpoint). No mandatory Docker or cloud deployment for local execution. Document real notification setup separately. Do not change repository visibility or GitHub settings without the owner asking.

### Minimal HTTP interface

| Method and path | Responsibility |
| --- | --- |
| POST /auth/login | Authenticate; issue session token |
| GET /auth/me | Current user and role |
| POST /auth/logout | Revoke session |
| GET /reports | Own reports for passenger; authorized list for operator |
| POST /reports | Passenger creates report |
| GET /reports/{id} | Role-filtered report details |
| GET /items | Staff/operator inventory search |
| POST /items | Staff registers item with multipart photo |
| GET /items/{id} | Authorized item detail |
| GET /items/{id}/photo | Authorized photo access |
| GET /reports/{id}/matches | Operator candidate list |
| POST /matches/{id}/actions | Operator selects, rejects, verifies, closes or retries notification; validate action and transition |

Use JSON responses, conventional status codes (400/422 validation, 401 authentication, 403/404 access, 409 invalid transition), and a consistent error format. Treat each request as untrusted. Do not return password hashes, internal paths or private data through broad model serialization. Adapt endpoint names if necessary; keep README/design documentation synchronized.

## 8. Implementation order and verification

Work incrementally from the empty repository. Each milestone must leave the project runnable. Implement actual code, not just scaffolding or TODOs. Use small logical commits where authorized; never push or make remote changes unless asked. Run relevant tests after changes; do not suppress failing tests.

1. Initialize Flutter and server, schema/seed, README, design document and a minimal app-to-server request. Verify clean startup.
2. Implement role authentication and report/item creation, authorized reads/search and private photo processing/upload. Verify role restrictions.
3. Implement deterministic matching and operator workflow, then passenger case status. Verify complete return flow, rejection and double-return prevention.
4. Add the real email adapter, failure/retry handling, local settings persistence and adaptive layouts; test phone/tablet and native isolate processing.
5. Complete tests, document actual results and known limitations, prepare the short presentation and live demonstration.

If a required SDK, emulator, external credential or network access is missing, continue with components that can be tested locally and report the blocker explicitly. Do not claim tests were run or live integrations worked without evidence. Do not add speculative features to compensate for a blocker.

## 9. Test campaign and final acceptance

| Test category | Minimum scenarios |
| --- | --- |
| Unit | Matching ranking/no match, time-window boundaries, invalid input, JSON round-trip, image resize, status transition rules |
| Backend integration | Login/roles, passenger cannot read another report or inventory, photo access, duplicate match/return prevention, rejection, notification failure/retry |
| Widget | Required fields, loading/error/retry, role navigation, photo permission/cancellation, narrow/wide layouts |
| End-to-end | Two separate sessions/devices: loss report → staff find → suggested match → operator contact/verification → return/closure → passenger sees final status |
| Manual device/external | Native phone and tablet/emulator; orientation; responsiveness during photo processing; real test email delivery |

Use provider overrides and fake repositories/adapters for repeatable UI tests, as in Lab 5. Collect actual test commands, results, coverage and known gaps in `docs/testing.md` (no invented numerical target). Run `flutter analyze`, `flutter test`, `flutter test --coverage`, backend `python -m pytest`, and integration tests on a configured device. A significant test campaign matters more than a superficial coverage percentage.

The final deliverables are the working app, `docs/design.md` (architecture, state/data models, permissions, matching, concurrency, external service and decisions), `docs/testing.md` (test campaign and measured results), a short presentation describing the project and design elements, and a live demo on a device or simulator. The demo must reproduce Trenord's complete case: **Loss → Item found → Suggested match → Verification → Closure**. Include negative cases and privacy boundaries in the evidence. No static-only demo.

Definition of done: all five Trenord functions work, the course criteria are traceable to real implementations/tests, setup is reproducible, and known gaps are explicitly reported. Stop at this scope; do not expand the project without a concrete need.
