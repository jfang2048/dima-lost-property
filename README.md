# DIMA Lost Property

A mobile prototype for Politecnico di Milano’s DIMA course and the Trenord Lost Property brief. Passengers report a loss and track their own cases. Staff register recovered items with photos. An operator reviews suggested matches, verifies ownership and records the physical return.

## Run locally

The prototype targets Android phones and tablets. Install Flutter and the Android SDK and create an Android Virtual Device or connect an Android phone. The reference environment is Flutter 3.47.6, Dart 3.13.5, Python 3.14 and Android API 36. Run the following from the repository root in one terminal.

```bash
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r server/requirements.txt
python -m server.seed
python -m uvicorn server.main:app --host 127.0.0.1 --port 8000
```

In another terminal, with an emulator running:

```bash
cd app
flutter pub get
flutter devices
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Replace `emulator-5554` with the device ID from `flutter devices`. Android Emulator routes `10.0.2.2` to the host. A physical phone on the same trusted LAN can use `http://HOST_LAN_IP:8000` in a debug run after binding Uvicorn to `0.0.0.0`. Alternatively, connect by USB, run `adb reverse tcp:8000 tcp:8000` and use `http://127.0.0.1:8000` on that phone. Deployments use an HTTPS base URL. API documentation is available at `http://127.0.0.1:8000/docs` during local development.

| Role | Synthetic sign-in |
| --- | --- |
| Passenger | `passenger@example.test` |
| Second passenger | `passenger2@example.test` |
| Staff | `staff@example.test` |
| Operator | `operator@example.test` |

All four local demo accounts use `DemoPass2026!`. Seed them only in a local synthetic environment. Default data live under `data/`, which Git ignores. The demo mode records simulated email outcomes locally. [Live demo script](docs/demo.md)

## Test

```bash
. .venv/bin/activate
python -m pytest --cov=server --cov-report= server/tests
python -m coverage report --omit='*/tests/*'
cd app
flutter analyze
flutter test
flutter test --coverage
```

See the [test campaign](docs/testing.md) for native integration commands, measured results and evidence gaps.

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
. .venv/bin/activate
set -a
. ./.env
set +a
python -m server.seed
python -m uvicorn server.main:app --host 127.0.0.1 --port 8000
```

Sign in as the configured passenger, create a report and run the [live demo](docs/demo.md) through contact and verification. Check the operator’s delivery status and receipt in the controlled inbox. `accepted` records the provider’s acceptance of the request. Inbox receipt is a separate observation. [Resend send-email API](https://resend.com/docs/api-reference/emails/send-email)

## Retention

`python -m server.cleanup` previews closed cases eligible for deletion after 30 days. With the API stopped and `DIMA_DATA_DIR` set to the intended dataset, `python -m server.cleanup --apply` deletes eligible records and associated photos. Apply this policy to real data only with project-contact approval.

## Files

```text
app/       Flutter app, Android runner, widget tests and native integration tests
server/    FastAPI routes, SQLite schema, authorisation, matching, email and tests
docs/      Design, results, demo script, synthetic photo and presentation
AGENTS.md  Project implementation brief
```

[Design and course traceability](docs/design.md) · [Test campaign](docs/testing.md) · [Demo script](docs/demo.md)
