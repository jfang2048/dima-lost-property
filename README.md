# DIMA Lost Property

A mobile prototype for Politecnico di Milano’s DIMA course and the Trenord Lost Property brief. Passengers report a loss and track their own cases. Staff register recovered items with photos. An operator reviews suggested matches, verifies ownership and records the physical return. Passengers see a dated case history and collection instructions for their own reports.

## Browser preview

The browser preview uses the same Flutter interface, including the Milan-inspired rail colors, Titillium Web and responsive navigation. With Python and Flutter installed, run `./dima web` and open [the local preview](http://127.0.0.1:8000/preview/). For a port conflict, run `DIMA_PORT=8012 ./dima web` and open the URL printed by the command.

Each preview has a temporary API, synthetic accounts and simulated email. Resize the browser to see the phone and tablet layouts. Sign in as staff and choose `app/assets/demo-backpack.jpg` to try the photo upload. Stop with Ctrl+C. [Visual design and font sources](DESIGN.md)

## Android quick start on macOS and Linux

Install Python 3.14, Flutter 3.47.6 or a compatible later release, and Android Studio with the Android SDK. Add `flutter` and the SDK's `platform-tools` directory to your PATH so `adb` is available. Android Studio normally puts the SDK at `~/Library/Android/sdk` on macOS. Run `flutter doctor` and create an Android emulator in Device Manager. Use an ARM64 Android image on Apple Silicon. [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup)

### Start an emulator before running the demo

Open Android Studio's **Device Manager** and press **Start** next to an Android Virtual Device. If the list is empty, create a device first. Wait until Android finishes booting. Then check the device and run the demo from the repository root:

```bash
adb devices -l
./dima demo
```

Look for a row such as `emulator-5554 device`. An empty list produces `error: no emulators found` because `./dima demo` expects a running emulator. If the row says `offline`, wait for it to change to `device`. With multiple running emulators, use the actual ID from the first column, for example `./dima demo emulator-5554`.

To start an installed device from another terminal, run `emulator -list-avds`, then `emulator -avd YOUR_AVD_NAME` with a name from that list. These commands use the `emulator` program in the Android SDK's `emulator` directory. For a browser-only rehearsal, use `./dima web`, which works without an Android emulator. If the browser preview is already using port 8000, run the Android demo with `DIMA_PORT=8012 ./dima demo`.

The demo creates a fresh synthetic dataset, starts the API, copies the sample photo to the emulator and launches the app. Quit Flutter with `q` or Ctrl+C to stop the API and discard the rehearsal dataset. The first run downloads pinned dependencies and builds the app. Run it once before the presentation. [Live demo walkthrough](docs/demo.md)

| Command | What it runs |
| --- | --- |
| `./dima setup` | Install the pinned Python dependencies and fetch Flutter packages. Use `PYTHON=python3.14 ./dima setup` to select the interpreter explicitly. |
| `./dima test` | Backend tests and coverage, Flutter analysis, widget and unit tests and coverage. |
| `./dima test backend` or `./dima test app` | Run just one test suite. |
| `./dima integration [device-id]` | Run the native return workflow on a running emulator with a fresh API and test data. |
| `./dima server` and `./dima app [device-id]` | Run the API and app in separate terminals. This keeps local data across sessions and supports a second emulator. |

The Android emulator reaches the local API at `http://10.0.2.2:8000`. Set `DIMA_PORT` when you need a different port, using the same value in every terminal for a shared server. API documentation is available at `http://127.0.0.1:8000/docs`. [Android emulator networking](https://developer.android.com/studio/run/emulator-networking-address)

For a USB Android phone, run `adb reverse tcp:8000 tcp:8000` and use `API_BASE_URL=http://127.0.0.1:8000 ./dima app PHONE_ID` with `./dima server` in another terminal. Use an HTTPS base URL for deployments.

| Role | Synthetic sign-in |
| --- | --- |
| Passenger | `passenger@example.test` |
| Second passenger | `passenger2@example.test` |
| Staff | `staff@example.test` |
| Operator | `operator@example.test` |

All four local demo accounts use `DemoPass2026!`. Seed them only in a local synthetic environment. Default data live under `data/`, which Git ignores. The demo mode records simulated email outcomes locally. [Live demo script](docs/demo.md)

## Public rail data

The app ships with 59 official Trenord rail routes. Search by line or station in either intake form. Use `./dima transit refresh` to download a newer local schedule snapshot and `./dima transit status` to check its dates. The timetable is a scheduled reference with a service end date. [Data and attribution](docs/data-sources.md)

See the [test campaign](docs/testing.md) for measured results and evidence gaps.

## Actual losses on Trenord

The passenger form has a **Help with a real lost item** dialog with the official Trenord address. The prototype includes Milano Cadorna and Milano Porta Garibaldi My Link Points as selectable reference locations. [Trenord lost property](https://www.trenord.it/en/assistance/services/lost-property/)

## Live email

Resend delivery requires an API key, an approved sender address on a verified domain and a test inbox that you control. Create a local `.env` from `.env.example` and fill in the values below. Use a fresh data directory for the live delivery check so the seeded passenger email points at the controlled inbox.

| Variable | Value |
| --- | --- |
| `DIMA_DATA_DIR` | Fresh absolute directory for the live test |
| `DIMA_EMAIL_MODE` | `resend` |
| `RESEND_API_KEY` | Private Resend API key |
| `RESEND_FROM` | Approved sender address |
| `DIMA_DEMO_PASSENGER_EMAIL` | Controlled recipient inbox for the seeded passenger |

Load that file into the shell before seeding and starting the API.

```bash
set -a
. ./.env
set +a
./dima server
```

Sign in as the configured passenger, create a report and run the [live demo](docs/demo.md) through contact and verification. Check the operator’s delivery status and receipt in the controlled inbox. `accepted` records the provider’s acceptance of the request. Inbox receipt is a separate observation. [Resend send-email API](https://resend.com/docs/api-reference/emails/send-email)

## Retention

`.venv/bin/python -m server.cleanup` previews closed cases eligible for deletion after 30 days. With the API stopped and `DIMA_DATA_DIR` set to the intended dataset, `.venv/bin/python -m server.cleanup --apply` deletes eligible records and associated photos. Apply this policy to real data only with project-contact approval.

## Course materials

- [Editable presentation](docs/presentation.pptx) and [live demo script](docs/demo.md)
- [Design and course traceability](docs/design.md) and [test evidence](docs/testing.md)
- [Product research](docs/product-research.md), [rail data attribution](docs/data-sources.md) and [review decisions](docs/improvement-review.md)

## Files

```text
dima       Setup, test, browser preview and Android demo command
app/       Flutter app, Android runner, local fonts, demo photo and tests
server/    FastAPI routes, SQLite schema, authorisation, matching, email and tests
docs/      Design, research, data sources, test evidence, demo and presentation
DESIGN.md  Visual design decisions and references
AGENTS.md  Project implementation brief
```
