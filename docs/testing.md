# Test campaign

## Scope

| Requirement | Evidence to collect |
| --- | --- |
| FR1 · Loss report | Required fields, station and line search, signed-in submission and corrections by the owner while a case is open. |
| FR2 · Recovered item | Native photo selection and processing, multipart upload, authorised inventory search and photo access. |
| FR3 · Suggested matches | Ranking, re-scoring after corrections, boundary times, category and journey filtering, stable ordering and manual search. |
| FR4 · Verification and return | Rejection before contact, contact, rejection during verification, ownership verification, reservation, return confirmation and duplicate-return protection. |
| FR5 · Private tracking | Copyable reference and pickup instructions, owner-only case access, hidden ownership clues and operator-only candidate counts. |

## Reproduction

Run from the repository root. Start an Android emulator before the integration command.

```bash
./dima test
./dima integration
```

`./dima test backend` runs only the Python suite. `./dima test app` runs Flutter analysis and the host suite. The integration command starts an isolated local API with synthetic accounts and simulated email. Pass a device ID when several emulators are running. [Setup instructions](../README.md)

For the walkthrough on two Android devices, follow the [live demo script](demo.md). The reference emulator profiles are API 36 Pixel phone and Pixel Tablet. Landscape and portrait checks exercise the width-based switch between a navigation bar and a navigation rail.

## Verified revision

The 8 December 2026 verification ran both suites and the native integration test on Linux at code revision `5ac007a`. The [course presentation](presentation.pptx) uses the same test counts.

| Check | Result | Coverage |
| --- | --- | --- |
| Python 3.14.4 backend | 28 passed | 657 of 718 statements (92%) |
| Flutter 3.47.6 and Dart 3.13.5 | 30 passed, static analysis clean | 1,265 of 1,473 tracked lines (85.9%) |
| Android API 36 Pixel emulator | Full return integration passed | Separate native run |
| Flutter web preview | Debug build for `/preview/` completed | Build check |

Backend tests cover matching, role isolation, private photos, rejected candidates, concurrent reservations, closure, delivery failures, retention, history and open-data refresh. Pytest reports an upstream warning about Starlette's `httpx` test client. Flutter tests also cover logout while offline, current and stale 401 responses, protected dialog removal, draft and photo retention, per-tab selection across the 600 px breakpoint, narrow search preservation and one-tap clear, operator status filtering, case-scoped action errors, photo zoom, candidate photo preview and confirmation, and operator history. Regression tests verify that collections retain rows after a temporary refresh error, that returning to a tab reloads its list and selected case, and that rejecting a suggestion before contact leaves the passenger's case and notifications untouched. [Review decisions](improvement-review.md)

A separate Uvicorn smoke test signed a passenger in, listed journeys and verified both inventory denial and token revocation.

## Launcher and macOS checks

`./dima setup`, both test suites and `./dima integration` ran on Linux. The integration used a custom port and stopped its temporary API when it finished. `./dima demo` uploaded the sample photo and launched the Android app on the emulator. Quitting with `q` stopped the API and removed its temporary dataset. The Python 3.14 lockfile resolved as binary wheels on both Apple Silicon and Intel for macOS 14. Running the Flutter workflow on a Mac remains a separate check.

## Native integration result

The API 36 Pixel phone emulator passed the integration test over HTTP to a running FastAPI server. The passenger submitted a report, corrected its description and read the case reference. Staff registered a find and uploaded its processed image. The operator searched by reference, saw one actionable candidate, contacted the passenger, verified ownership and closed the case. The returning passenger saw the closed case and collection instructions. The UI kept ownership clues, the operator’s verification note and the candidate view private. The test substitutes a deterministic image picker input and exercises the native Dart isolate, HTTP upload and server path.

A separate walkthrough ran the app on the API 36 Pixel phone and Pixel Tablet emulator profiles, one at a time against the same API and data directory. The emulator sessions disconnected during concurrent operation, so the recorded walkthrough used sequential launches. The phone submitted the case and switched from bottom navigation in portrait to rail navigation in landscape. The tablet opened and cancelled the Android camera, then picked the synthetic JPEG in Android's system photo chooser. Staff uploaded it and retrieved it from inventory. The stored JPEG measured 800 × 1,200 pixels and contained zero EXIF fields. The tablet showed the rail and split case view in both orientations. The operator reviewed the 95/100 suggestion, recorded ownership verification and closed the case. During the ready-for-collection stage, the owner's HTTP session could read the instructions and a second passenger account got `404` for the case. After a fresh sign-in on the phone, the owner saw Closed and the collection instructions for that same case. The API independently returned the same passenger-visible fields. This walkthrough recorded simulated contact and collection outcomes.

## Public GTFS verification

An official Trenord archive was downloaded and parsed successfully. Tests also cover retention of the last successful snapshot on refresh failure and report creation against a journey imported from GTFS. [Data and attribution](data-sources.md)

## Milan-inspired visual refresh

Checked the sign-in, report form, list and case history in the browser preview at 1,280 × 900 and 390 × 844 CSS pixels. The wide view uses a rail and split detail. The phone view uses bottom navigation and a separate case screen. The red, charcoal and status text pairs measured between 6.46:1 and 13.85:1 against their specified backgrounds. This was a targeted contrast and layout check. [Visual design](../DESIGN.md)

## Remaining verification

The Resend adapter is implemented and its HTTP contract, timeout handling and retry logic were exercised with a mock transport. A verified sender, API key and controlled test inbox are needed to verify provider acceptance and inbox receipt. The native tests used Android emulators. Camera launch and cancellation, system photo selection and actual upload were exercised interactively. Quantitative photo-processing frame timing remains open.

The course team should confirm the proposal and exam arrangements with the course staff. Current Trenord processes and use of real data remain subject to project-contact confirmation.
