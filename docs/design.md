# Design

This Politecnico di Milano DIMA prototype connects passenger loss reports to staff records of recovered items. An operator checks ownership and records the physical return. The default demo uses synthetic people, cases and photos. Official rail line and collection point names provide reference information. The prototype assumes staff can identify an applicable journey and record where they stored the item. Trenord’s current process, digitisation, remaining needs and approval for real data remain to be confirmed with the project contact.

## Architecture

```mermaid
flowchart LR
    W[Flutter widgets] --> P[Riverpod notifiers]
    P --> R[Repositories]
    R --> J[Native preference JSON]
    R --> C[Camera and gallery]
    R --> I[Dart photo isolate]
    R --> H[FastAPI HTTP API]
    H --> S[(SQLite)]
    H --> T[Local GTFS-derived catalog]
    G[Trenord static GTFS] --> U[Refresh command]
    U --> T
    H --> F[Private photo directory]
    H --> E[Resend email API]
```

Widgets handle form input and navigation. Riverpod holds shared session and remote state with explicit loading, success and error states. The repositories perform HTTP, device access and settings persistence. Immutable client models encode requests and parse response data. The server validates every action and remains the source of truth for cases, candidate matches, authorisation and notifications. It uses parameterised SQLite queries and a separate private filesystem directory for photos.

Below 600 logical pixels, the user navigates with a bottom bar and opens details as a separate page. Wider screens use a rail and support simultaneous list and detail panes. Per-tab selection keeps each tab's open case or inventory item across tab switches and layout resizing. The narrow detail returns to its list with Back while preserving any active search filter. Unsubmitted form values and selected photos survive tab changes in the active session. The header displays the active role alongside a consistent red band, and list rows pair status badges with text. [Visual design and references](../DESIGN.md)

Collections load when their tab is first opened. Returning to a collection refreshes its list and any selected detail, so changes from another device become visible. After a temporary connection or server failure, the list keeps its previous rows and displays a retry action.

Both intake forms offer line and station search over the current journey catalog. The selected ID is submitted through the existing form. The station search uses names observed across the published service patterns of each line.

Camera and gallery access start with a staff action. The native worker isolate applies orientation, fits the image within 1,200 pixels on the longest side and encodes a fresh JPEG while the main isolate can render progress. The browser preview uses its file picker and runs photo processing on the browser's main thread. FastAPI serves the preview build at `/preview/` alongside its API when launched with `./dima web`.

## Access and data

| Role | Server access |
| --- | --- |
| Passenger | Submit reports and read own case status and collection instructions. |
| Staff | Register recovered items and search and view inventory and private photos. |
| Operator | Search cases and inventory, view private case details and photos, review matches, manage returns and retry notifications. |

A user record carries the role and salted password hash. The server issues opaque, expiring bearer tokens and stores their hashes. The client keeps its token in memory and signs in again after restart. Logout clears local access immediately and requests server-side revocation. An authenticated 401 clears the session that sent it and closes protected screens and dialogs. A response for an older session cannot clear a newer one. Android stores the inventory category preference in local `preferences.json`. The browser retains the selection in app state for the current session. Drafts and sign-in state live in memory for the active process. Report responses for passengers omit private distinguishing details, inventory and verification notes. Item photo routes check the same server-side roles as inventory. The authorised fullscreen viewer reuses the loaded bytes and supports zoom and pan. Uploads are bounded and decoded, re-encoded to remove metadata, and saved under server-generated paths. All timestamps include a timezone and are normalised before comparison.

`LostReport` binds a passenger to the reported item, a catalog journey, time and private information. `FoundItem` binds a registration to staff, a journey, time, storage and photo. `Match` relates one report and one item, with a unique pair constraint. SQLite foreign keys preserve those relations. A separate notification record keeps delivery state and attempt counts out of the case lifecycle.

## HTTP interface

| Routes | Use |
| --- | --- |
| `POST /auth/login`, `GET /auth/me`, `POST /auth/logout` | Start, inspect and revoke a session. |
| `GET /journeys`, `GET /storage-locations` | Read authorised journey and collection point choices. |
| `GET /transit/source` | Read the open transit source attribution, snapshot dates and freshness. |
| `GET /reports`, `POST /reports`, `GET /reports/{id}`, `PATCH /reports/{id}` | List and read cases, submit a loss, or correct the description and optionally replace the clue as the owner of an open case. |
| `GET /items`, `POST /items`, `GET /items/{id}`, `GET /items/{id}/photo` | Search inventory, submit a photo and item as multipart form data, and access private details. |
| `GET /reports/{id}/matches`, `POST /reports/{id}/matches`, `POST /matches/{id}/actions` | List or add candidates and advance the return workflow. |

Authenticated requests carry a bearer token. Responses include role-filtered JSON or an authorised JPEG. Errors use a JSON `detail` field. Authentication failures return `401`, inaccessible resources return `403` or `404`, invalid input returns `422` and invalid state transitions return `409`. A public `/health` endpoint supports local startup checks. FastAPI exposes the generated contract at `/docs`.

## Case and match lifecycle

```mermaid
stateDiagram-v2
    [*] --> Open: Passenger reports loss
    Open --> Verifying: Operator selects candidate
    Verifying --> Open: Operator rejects candidate
    Verifying --> ReadyForReturn: Operator verifies ownership
    ReadyForReturn --> Closed: Operator confirms handover
    Closed --> [*]
```

A ranked suggestion leaves the report open. The operator can reject an incorrect suggestion before contacting the passenger. The case stays open, other candidates remain available, and the passenger receives no email or case-history entry for that action. The operator contacts the passenger, compares distinguishing details and checks the physical item before verification. A rejected pair stays rejected. Verifying a match reserves the item in the same transaction, records collection instructions and exposes them to the passenger. The close action confirms the physical handover and moves both case and item to a final state. The server rejects invalid transitions and guards against two active returns for the same item or report.

The passenger can correct their own open report before review starts or after it reopens. The edit form starts with the visible description. The passenger can supply a replacement private clue or keep the existing one by leaving that input blank. The server checks ownership and status inside the write transaction, then recalculates existing suggested scores when the description changes. Previously rejected pairs and associated items are retained. The change produces no notification or status event.

## Suggestion ranking

A report and a recovered item are eligible when they share the category and journey ID and their timestamps differ by at most the configured window. The default window is 72 hours, with the boundary included. Eligible stored items are ranked using a score out of 100.

```text
round(40 + 35 × (1 − elapsedHours / windowHours) + 25 × keywordJaccard)
```

Keyword Jaccard uses the public descriptions. It is the number of shared normalised keywords divided by the number of distinct keywords across the two descriptions. Empty descriptions supply no text similarity. Ties use the item ID in ascending order. Operators can filter cases by status, search inventory and manually add a plausible candidate when the automatic filter yields none. Manual results show the category, journey, time and storage location, and allow previewing the item photo before the explicit Add candidate action.

The operator case list shows the number of suggested matches whose items are still stored while a case is open. The operator can search by description or exact case reference. Case owners can copy their reference and, when ready, their pickup instructions. Case references use existing opaque IDs and the API applies the same authentication and ownership rules to every request.

## Private case history

Case creation and status changes append timestamped events in the same SQLite transaction. The details endpoint returns the event type and time to the case owner and operators. The passenger's history follows submission, review, reopening, readiness and closure. Operators can expand the same milestones after the match actions. An older database supplies its recorded submission and latest non-open state without filling in intermediate events.

## Public rail reference

`./dima transit refresh` converts the official static GTFS archive into a small local JSON catalog outside request handling. The existing journey selector can use that snapshot offline. Labels remain at line level. Dates describe the feed's published schedule range. [Data and attribution](data-sources.md)

## Notifications and retention

A contact notification and a collection notification expose the minimum passenger-facing information. Resend is the external delivery adapter. Notification outcomes are visible to the operator and failed sends can be retried. One record per match and event supplies a stable Resend idempotency key. A timeout can leave the outcome uncertain. Retries use the same key during Resend’s 24-hour deduplication window. The API stops retries from 23 hours and 59 minutes after the first attempt. Reconcile any uncertain outcome with the provider before contacting the passenger again. Case state is committed independently of delivery. Use the local demo mode for synthetic accounts and a controlled inbox for live delivery. Real processing requires an approved sender, destination and retention arrangement. Closed case data and associated photos become eligible for controlled deletion after 30 days under the prototype policy.

## Course traceability

| Source | Implementation evidence |
| --- | --- |
| Introduction, pp. 6–9, 20, 34–35 | A client-server app, role-based screens, native photo worker, adaptive navigation, external email adapter and documented test campaign. |
| TreNord, pp. 11–14 | Loss reporting, staff find with photo, suggested matches, operator verification and return, private passenger case tracking. The live script covers the complete sequence. |
| Flutter, architecture and Riverpod sections | Immutable models and the separation between widgets, shared state and repositories. |
| Labs 1–3 | Material widgets, local form state, navigation and asynchronous HTTP feedback. |
| Lab 4 | Narrow and wide layouts at the 600-logical-pixel threshold. |
| Lab 5 | Four layers, persistent preferences, action-triggered photo access and overrideable repositories. |

[Testing evidence](testing.md) · [Live demonstration](demo.md) · [Course presentation](presentation.pptx)
