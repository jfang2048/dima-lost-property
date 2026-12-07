# Test campaign

## Scope

| Requirement | Evidence to collect |
| --- | --- |
| FR1 · Loss report | Required fields, signed-in submission and owner-only read. |
| FR2 · Recovered item | Native photo selection and processing, multipart upload, authorised inventory search and photo access. |
| FR3 · Suggested matches | Ranking, boundary times, category and journey filtering, stable ordering and manual search. |
| FR4 · Verification and return | Contact, rejection, ownership verification, reservation, return confirmation and duplicate-return protection. |
| FR5 · Private tracking | Ready-for-return instructions and closure visible to the owner, private details omitted, notification outcomes recorded independently. |

## Reproduction

Run from the repository root. Start an Android emulator before the integration command.

```bash
./dima test
./dima integration
```

`./dima test backend` runs only the Python suite. `./dima test app` runs Flutter analysis and the host suite. The integration command starts an isolated local API with synthetic accounts and simulated email. Pass a device ID when several emulators are running. [Setup instructions](../README.md)

For the walkthrough on two Android devices, follow the [live demo script](demo.md). The reference emulator profiles are API 36 Pixel phone and Pixel Tablet. Landscape and portrait checks exercise the width-based switch between a navigation bar and a navigation rail.

## Backend results

On Python 3.14.4, all 18 tests passed. The recorded coverage run measured 92% line coverage for server code, with 494 of 537 statements exercised. The tests cover time boundaries and ranking, distinct sessions and report privacy, private photo access and metadata removal, rejection and manual pairing, competing reservations, closure, delivery failure and retry, and retention. Ruff, Python compilation and dependency checks passed. Pytest reported an upstream Starlette warning about its `httpx` test client.

A separate Uvicorn process started from a clean Python virtual environment with the pinned requirements. A real HTTP smoke test returned `200` from `/health`, signed a passenger in, loaded journey fixtures, rejected passenger inventory access with `403` and confirmed a revoked token returned `401`.

## Flutter results

On Flutter 3.47.6 and Dart 3.13.5, `flutter analyze` completed with no issues. Both `flutter test` and `flutter test --coverage` passed all seven tests. Flutter reported 49.5% line coverage (497 of 1,004 tracked lines). The tests exercise role navigation, wide list/detail behavior, required fields, loading and retry, photo picker cancellation and permission failure, time-zone serialization and image resizing and validation.

## Launcher and macOS checks

`./dima setup`, both test suites and `./dima integration` ran on Linux. The integration used a custom port and stopped its temporary API when it finished. `./dima demo` uploaded the sample photo and launched the Android app on the emulator. Quitting with `q` stopped the API and removed its temporary dataset. The Python 3.14 lockfile resolved as binary wheels on both Apple Silicon and Intel for macOS 14. Running the Flutter workflow on a Mac remains a separate check.

## Native integration result

The API 36 Pixel phone emulator passed the integration test over HTTP to a running FastAPI server. The flow signed in as passenger, submitted a loss report, signed in as staff, recorded a find and uploaded its processed image, then signed in as operator, reviewed the suggestion, contacted the passenger, verified ownership and closed the case. A new passenger session read the closed case and collection instructions and had no access to the private details, verification note or candidate view. The test substitutes a deterministic image picker input and exercises the production Dart isolate, HTTP upload and server path.

A separate walkthrough ran the app on the API 36 Pixel phone and Pixel Tablet emulator profiles, one at a time against the same API and data directory. The emulator sessions disconnected during concurrent operation, so the recorded walkthrough used sequential launches. The phone submitted the case and switched from bottom navigation in portrait to rail navigation in landscape. The tablet opened and cancelled the Android camera, then picked the synthetic JPEG in Android's system photo chooser. Staff uploaded it and retrieved it from inventory. The stored JPEG measured 800 × 1,200 pixels and contained zero EXIF fields. The tablet showed the rail and split case view in both orientations. The operator reviewed the 95/100 suggestion, recorded ownership verification and closed the case. During the ready-for-collection stage, the owner's HTTP session could read the instructions and a second passenger account got `404` for the case. After a fresh sign-in on the phone, the owner saw Closed and the collection instructions for that same case. The API independently returned the same passenger-visible fields. This walkthrough recorded simulated contact and collection outcomes.

## Product enhancement checks

The updated suites passed 24 Python tests, 8 Flutter tests and Flutter static analysis. New coverage checks case-event ordering, legacy history, passenger permissions, GTFS cache preservation and imported-route acceptance. The Android emulator integration completed the full return workflow and checked the closed event in the passenger view. A live refresh of the attributed public archive succeeded. [Data and attribution](data-sources.md)

## Milan-inspired visual refresh

Checked the sign-in, report form, list and case history in the browser preview at 1,280 × 900 and 390 × 844 CSS pixels. The wide view uses a rail and split detail. The phone view uses bottom navigation and a separate case screen. The red, charcoal and status text pairs measured between 6.46:1 and 13.85:1 against their specified backgrounds. This was a targeted contrast and layout check. Flutter analysis, eight Flutter tests, 24 backend tests and the Android return walkthrough passed.

## Remaining verification

The Resend adapter is implemented and its HTTP contract, timeout handling and retry logic were exercised with a mock transport. A verified sender, API key and controlled test inbox are needed to verify provider acceptance and inbox receipt. The native tests used Android emulators. Camera launch and cancellation, system photo selection and actual upload were exercised interactively. Quantitative photo-processing frame timing remains open.

The course team should confirm the proposal and exam arrangements with the course staff. Current Trenord processes and use of real data remain subject to project-contact confirmation.
