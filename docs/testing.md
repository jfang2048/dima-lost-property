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

Use the [local setup](../README.md) to start the API and seed synthetic users. Run the server suite from the repository root and Flutter checks from `app/`.

```bash
python -m pytest --cov=server --cov-report= server/tests
python -m coverage report --omit='*/tests/*'
cd app
flutter analyze
flutter test
flutter test --coverage
```

For the Android integration test, start the API with a fresh seed and simulated email so existing local records stay out of the run. In a server terminal at the repository root, activate the virtual environment and run:

```bash
export DIMA_DATA_DIR="$(mktemp -d)"
export DIMA_EMAIL_MODE=simulated
python -m server.seed
python -m uvicorn server.main:app --host 127.0.0.1 --port 8000
```

In another terminal, with an Android emulator running:

```bash
cd app
flutter test integration_test/return_journey_test.dart -d emulator-5554 \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

For the walkthrough on two Android devices, follow the [live demo script](demo.md). The reference emulator profiles are API 36 Pixel phone and Pixel Tablet. Landscape and portrait checks exercise the width-based switch between a navigation bar and a navigation rail.

## Backend results

On Python 3.14.4, all 18 tests passed. The recorded coverage run measured 92% line coverage for server code, with 502 of 544 statements exercised. The tests cover time boundaries and ranking, distinct sessions and report privacy, private photo access and metadata removal, rejection and manual pairing, competing reservations, closure, delivery failure and retry, and retention. Ruff, Python compilation and dependency checks passed. Pytest reported an upstream Starlette warning about its `httpx` test client.

A separate Uvicorn process started from a clean Python virtual environment with the pinned requirements. A real HTTP smoke test returned `200` from `/health`, signed a passenger in, loaded journey fixtures, rejected passenger inventory access with `403` and confirmed a revoked token returned `401`.

## Flutter results

On Flutter 3.47.6 and Dart 3.13.5, `flutter analyze` completed with no issues. Both `flutter test` and `flutter test --coverage` passed all seven tests. Flutter reported 49.5% line coverage (499 of 1,009 tracked lines). The tests exercise role navigation, wide list/detail behavior, required fields, loading and retry, photo picker cancellation and permission failure, time-zone serialization and image resizing and validation.

## Native integration result

The API 36 Pixel phone emulator passed the integration test over HTTP to a running FastAPI server. The flow signed in as passenger, submitted a loss report, signed in as staff, recorded a find and uploaded its processed image, then signed in as operator, reviewed the suggestion, contacted the passenger, verified ownership and closed the case. A new passenger session read the closed case and collection instructions and had no access to the private details, verification note or candidate view. The test substitutes a deterministic image picker input and exercises the production Dart isolate, HTTP upload and server path.

A separate walkthrough ran the app on the API 36 Pixel phone and Pixel Tablet emulator profiles, one at a time against the same API and data directory. The emulator sessions disconnected during concurrent operation, so the recorded walkthrough used sequential launches. The phone submitted the case and switched from bottom navigation in portrait to rail navigation in landscape. The tablet opened and cancelled the Android camera, then picked the synthetic JPEG in Android's system photo chooser. Staff uploaded it and retrieved it from inventory. The stored JPEG measured 800 × 1,200 pixels and contained zero EXIF fields. The tablet showed the rail and split case view in both orientations. The operator reviewed the 95/100 suggestion, recorded ownership verification and closed the case. During the ready-for-collection stage, the owner's HTTP session could read the instructions and a second passenger account got `404` for the case. After a fresh sign-in on the phone, the owner saw Closed and the collection instructions for that same case. The API independently returned the same passenger-visible fields. This walkthrough recorded simulated contact and collection outcomes.

## Remaining verification

The Resend adapter is implemented and its HTTP contract, timeout handling and retry logic were exercised with a mock transport. A verified sender, API key and controlled test inbox are needed to verify provider acceptance and inbox receipt. The native tests used Android emulators. Camera launch and cancellation, system photo selection and actual upload were exercised interactively. Quantitative photo-processing frame timing remains open.

The course team should confirm the proposal and exam arrangements with the course staff. Current Trenord processes and use of real data remain subject to project-contact confirmation.
