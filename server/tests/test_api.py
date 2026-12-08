from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from io import BytesIO

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from server.cleanup import cleanup
from server.db import Settings, connection, initialize, utc_text
from server.main import create_app
from server.notifications import deliver
from server.seed import DEMO_ACCOUNTS, DEMO_PASSWORD, seed
from server.timeline import case_timeline

REPORT = {
    "category": "bag",
    "description": "Blue canvas bag",
    "private_distinguishing_details": "Handwritten star inside the right pocket",
    "journey_id": "demo-01",
    "occurred_at": "2026-11-25T10:00:00+01:00",
}
ITEM = {
    "category": "bag",
    "description": "Blue canvas bag",
    "journey_id": "demo-01",
    "found_at": "2026-11-25T09:10:00Z",
    "on_board_location": "Second carriage",
    "storage_location": "Milano Centrale office",
}
VERIFY = {
    "verification_note": "Caller described private star",
    "collection_instructions": "Collect at the station office.",
}


class DemoSender:
    def __init__(self):
        self.calls = []
        self.failure = False

    def send(self, recipient, kind, notification_id):
        self.calls.append((recipient, kind, notification_id))
        if self.failure:
            return "failed", None
        return "accepted", "test-provider-id"


@pytest.fixture
def settings(tmp_path):
    result = Settings(tmp_path)
    seed(result)
    return result


@pytest.fixture
def sender():
    return DemoSender()


@pytest.fixture
def client(settings, sender):
    with TestClient(create_app(settings, sender)) as test_client:
        yield test_client


def login(client, email, password=DEMO_PASSWORD):
    return client.post("/auth/login", json={"email": email, "password": password})


@pytest.fixture
def actors(client):
    return {
        email.split("@")[0]: {
            "Authorization": f"Bearer {login(client, email).json()['token']}"
        }
        for email, _role in DEMO_ACCOUNTS
    }


def make_report(client, headers, **fields):
    response = client.post("/reports", headers=headers, json=REPORT | fields)
    assert response.status_code == 201, response.text
    return response.json()


def jpeg():
    metadata = Image.Exif()
    metadata[270] = "Private comment to remove"
    target = BytesIO()
    Image.new("RGB", (1920, 100), "navy").save(target, "JPEG", exif=metadata)
    return target.getvalue()


def upload(client, headers, *, raw=None, mime="image/jpeg", **fields):
    return client.post(
        "/items",
        headers=headers,
        data=ITEM | fields,
        files={"photo": ("untrusted.jpg", jpeg() if raw is None else raw, mime)},
    )


def item_and_candidate(client, actors, report, **fields):
    item_response = upload(client, actors["staff"], **fields)
    assert item_response.status_code == 201, item_response.text
    item = item_response.json()
    candidates = client.get(
        f"/reports/{report['id']}/matches", headers=actors["operator"]
    ).json()
    return item, next(
        candidate
        for candidate in candidates
        if candidate["found_item_id"] == item["id"]
    )


def action(client, actors, candidate, verb, **fields):
    return client.post(
        f"/matches/{candidate['id']}/actions",
        headers=actors["operator"],
        json={"action": verb, **fields},
    )


def test_authentication_roles_expiry_and_logout(client, actors, settings):
    assert client.get("/health").json() == {"status": "ok"}
    assert client.get("/reports").status_code == 401
    assert login(client, "passenger@example.test", "wrong").status_code == 401
    assert login(client, "unknown@example.test").status_code == 401
    signed_in = client.get("/auth/me", headers=actors["staff"])
    assert signed_in.json()["role"] == "staff"
    assert set(signed_in.json()) == {"id", "email", "role"}
    journeys = client.get("/journeys", headers=actors["passenger"]).json()
    assert {"demo-01", "trenord-s3"} <= {journey["id"] for journey in journeys}
    locations = client.get("/storage-locations", headers=actors["staff"]).json()
    assert "Milano Cadorna My Link Point" in locations
    assert "Milano Porta Garibaldi My Link Point" in locations
    assert "Milano Centrale office" in locations
    collision = client.post("/reports", headers=actors["staff"], json=REPORT)
    assert collision.status_code == 403
    assert upload(client, actors["operator"]).status_code == 403
    assert client.get("/items", headers=actors["passenger"]).status_code == 403
    assert client.get("/reports", headers=actors["staff"]).status_code == 403
    assert client.post("/auth/logout", headers=actors["staff"]).status_code == 204
    assert client.get("/auth/me", headers=actors["staff"]).status_code == 401
    with connection(settings, write=True) as db:
        db.execute(
            "UPDATE sessions SET expires_at = ?",
            (utc_text(datetime.now(UTC) - timedelta(days=1)),),
        )
        assert not db.execute(
            "SELECT token_hash FROM sessions WHERE token_hash = ?",
            (actors["passenger"]["Authorization"].split()[1],),
        ).fetchone()
    assert client.get("/auth/me", headers=actors["passenger"]).status_code == 401


def test_complete_workflow_and_private_data(client, actors, sender):
    report = make_report(client, actors["passenger"])
    path = f"/reports/{report['id']}"
    assert report["status"] == "open"
    assert report["occurred_at"] == "2026-11-25T09:00:00.000000+00:00"
    assert "private_distinguishing_details" not in report
    assert client.get(path, headers=actors["passenger2"]).status_code == 404
    assert client.get("/reports", headers=actors["passenger2"]).json() == []
    operator_view = client.get(path, headers=actors["operator"]).json()
    assert (
        operator_view["private_distinguishing_details"]
        == REPORT["private_distinguishing_details"]
    )
    assert operator_view["passenger_email"] == "passenger@example.test"
    assert client.get(f"{path}/matches", headers=actors["passenger"]).status_code == 403
    assert (
        len(
            client.get(
                "/reports?q=canvas&status=open", headers=actors["operator"]
            ).json()
        )
        == 1
    )

    item, candidate = item_and_candidate(client, actors, report)
    assert candidate["status"] == "suggested"
    assert candidate["score"] == 100
    assert "photo_path" not in item
    assert client.get(item["photo_url"]).status_code == 401
    assert client.get(item["photo_url"], headers=actors["passenger"]).status_code == 403
    response = client.get(item["photo_url"], headers=actors["staff"])
    assert (
        response.status_code == 200 and response.headers["cache-control"] == "no-store"
    )
    with Image.open(BytesIO(response.content)) as photo:
        assert photo.format == "JPEG" and photo.width == 1600
        assert photo.getexif().get(270) is None
    assert client.get(f"/items/{item['id']}", headers=actors["operator"]).json() == item
    assert (
        len(client.get("/items?q=canvas&category=bag", headers=actors["staff"]).json())
        == 1
    )
    assert client.get("/items?q=nonexistent", headers=actors["operator"]).json() == []

    assert action(client, actors, candidate, "close").status_code == 409
    assert action(client, actors, candidate, "select").json()["status"] == "reviewing"
    assert client.get(path, headers=actors["passenger"]).json()["status"] == "verifying"
    assert action(client, actors, candidate, "select").status_code == 409
    assert action(client, actors, candidate, "verify").status_code == 422
    verified = action(client, actors, candidate, "verify", **VERIFY).json()
    assert verified["status"] == "verified"
    assert verified["item"]["status"] == "reserved"
    assert {row["kind"] for row in verified["notifications"]} == {
        "contact",
        "collection",
    }
    assert all(row["status"] == "accepted" for row in verified["notifications"])
    assert [kind for _, kind, _ in sender.calls] == ["contact", "collection"]

    ready = client.get(path, headers=actors["passenger"]).json()
    assert ready["status"] == "ready_for_return"
    assert ready["collection_instructions"] == VERIFY["collection_instructions"]
    assert "verification_note" not in ready
    assert (
        action(client, actors, candidate, "close").json()["item"]["status"]
        == "returned"
    )
    assert action(client, actors, candidate, "close").status_code == 409
    assert client.get(path, headers=actors["passenger"]).json()["status"] == "closed"


def test_rejection_retains_other_suggestions_and_rejected_pair(client, actors):
    report = make_report(client, actors["passenger"])
    item, leading = item_and_candidate(client, actors, report)
    _, backup = item_and_candidate(
        client, actors, report, description="Dark cloth sack"
    )
    path = f"/reports/{report['id']}/matches"
    assert [
        row["id"] for row in client.get(path, headers=actors["operator"]).json()
    ] == [
        leading["id"],
        backup["id"],
    ]
    assert action(client, actors, leading, "select").status_code == 200
    assert action(client, actors, backup, "select").status_code == 409
    assert action(client, actors, backup, "reject").status_code == 409
    assert (
        action(
            client, actors, leading, "reject", verification_note="Incorrect color"
        ).json()["status"]
        == "rejected"
    )
    assert (
        client.get(f"/reports/{report['id']}", headers=actors["passenger"]).json()[
            "status"
        ]
        == "open"
    )
    assert action(client, actors, leading, "select").status_code == 409
    for _ in range(2):
        restored = client.post(
            path, headers=actors["operator"], json={"found_item_id": item["id"]}
        ).json()
        assert restored["id"] == leading["id"] and restored["status"] == "rejected"
    assert action(client, actors, backup, "select").status_code == 200


def test_operator_can_reject_a_suggestion_without_contact(client, actors, sender):
    report = make_report(client, actors["passenger"])
    item, leading = item_and_candidate(client, actors, report)
    _, backup = item_and_candidate(
        client, actors, report, description="Dark cloth sack"
    )
    path = f"/reports/{report['id']}"
    before = client.get(path, headers=actors["passenger"]).json()
    response = action(
        client, actors, leading, "reject", verification_note="Incorrect color"
    )
    assert response.status_code == 200
    dismissed = response.json()
    assert dismissed["status"] == "rejected"
    assert dismissed["verification_note"] == "Incorrect color"
    assert dismissed["item"]["status"] == "stored"
    assert dismissed["notifications"] == []
    assert sender.calls == []
    assert client.get(path, headers=actors["passenger"]).json() == before

    candidates = client.get(f"{path}/matches", headers=actors["operator"]).json()
    assert {row["id"]: row["status"] for row in candidates} == {
        leading["id"]: "rejected",
        backup["id"]: "suggested",
    }
    restored = client.post(
        f"{path}/matches",
        headers=actors["operator"],
        json={"found_item_id": item["id"]},
    ).json()
    assert restored["id"] == leading["id"] and restored["status"] == "rejected"
    assert action(client, actors, leading, "select").status_code == 409
    assert action(client, actors, backup, "select").status_code == 200


def test_operator_case_list_counts_actionable_candidates_and_accepts_references(
    client, actors
):
    first = make_report(client, actors["passenger"])
    second = make_report(client, actors["passenger2"])
    _, first_candidate = item_and_candidate(client, actors, first)
    _, backup = item_and_candidate(client, actors, second, description="Spare bag")

    def search(reference):
        response = client.get(
            "/reports", params={"q": reference}, headers=actors["operator"]
        )
        assert response.status_code == 200
        rows = response.json()
        assert len(rows) == 1
        return rows[0]

    assert search(first["id"].upper())["id"] == first["id"]
    assert search(first["id"])["actionable_candidate_count"] == 2
    assert search(second["id"])["actionable_candidate_count"] == 2
    assert action(client, actors, first_candidate, "select").status_code == 200
    assert search(first["id"])["actionable_candidate_count"] == 0
    assert action(client, actors, first_candidate, "verify", **VERIFY).status_code == 200
    assert search(second["id"])["actionable_candidate_count"] == 1
    assert action(client, actors, backup, "reject").status_code == 200
    assert search(second["id"])["actionable_candidate_count"] == 0

    passenger_rows = client.get("/reports", headers=actors["passenger"]).json()
    assert [row["id"] for row in passenger_rows] == [first["id"]]
    assert "actionable_candidate_count" not in passenger_rows[0]
    assert not client.get(
        "/reports", params={"q": second["id"]}, headers=actors["passenger"]
    ).json()


def test_case_timeline_is_a_private_passenger_status_history(client, actors):
    report = make_report(client, actors["passenger"])
    path = f"/reports/{report['id']}"
    initial = client.get(path, headers=actors["passenger"]).json()
    assert initial["timeline"] == [
        {"event": "reported", "occurred_at": report["created_at"]}
    ]
    _, first = item_and_candidate(client, actors, report)
    _, second = item_and_candidate(client, actors, report, description="Blue sack")
    assert action(client, actors, first, "select").is_success
    assert action(
        client, actors, first, "reject", verification_note="Wrong item"
    ).is_success
    assert action(client, actors, first, "select").status_code == 409
    assert action(client, actors, second, "select").is_success
    assert action(client, actors, second, "verify", **VERIFY).is_success
    assert action(client, actors, second, "close").is_success
    assert action(client, actors, second, "close").status_code == 409

    owner = client.get(path, headers=actors["passenger"]).json()
    history = owner["timeline"]
    assert [entry["event"] for entry in history] == [
        "reported",
        "reviewing",
        "reopened",
        "reviewing",
        "ready",
        "closed",
    ]
    assert all(set(entry) == {"event", "occurred_at"} for entry in history)
    assert all(
        datetime.fromisoformat(entry["occurred_at"]).utcoffset() == timedelta(0)
        for entry in history
    )
    assert history[-1]["occurred_at"] == owner["updated_at"]
    assert client.get(path, headers=actors["operator"]).json()["timeline"] == history
    assert client.get(path, headers=actors["passenger2"]).status_code == 404
    assert client.get(path, headers=actors["staff"]).status_code == 403


def test_initialize_backfills_only_known_legacy_timestamps(client, actors, settings):
    open_report = make_report(client, actors["passenger"])
    ready_report = make_report(client, actors["passenger"])
    latest = utc_text(datetime.now(UTC) + timedelta(hours=1))
    with connection(settings, write=True) as db:
        db.execute("DROP TRIGGER case_event_on_report")
        db.execute("DROP TRIGGER case_event_on_status_change")
        db.execute("DROP TABLE case_events")
        db.execute("UPDATE lost_reports SET updated_at = ?", (latest,))
        db.execute(
            "UPDATE lost_reports SET status = 'ready_for_return' WHERE id = ?",
            (ready_report["id"],),
        )

    initialize(settings)
    initialize(settings)
    with connection(settings, write=True) as db:
        assert case_timeline(db, open_report["id"]) == [
            {"event": "reported", "occurred_at": open_report["created_at"]}
        ]
        db.execute(
            "UPDATE lost_reports SET status = 'closed', updated_at = ? WHERE id = ?",
            (latest, ready_report["id"]),
        )
        assert case_timeline(db, ready_report["id"]) == [
            {"event": "reported", "occurred_at": ready_report["created_at"]},
            {"event": "ready", "occurred_at": latest},
            {"event": "closed", "occurred_at": latest},
        ]


def test_staff_item_first_and_manual_candidate(client, actors):
    eligible = upload(client, actors["staff"]).json()
    other = upload(
        client, actors["staff"], journey_id="demo-03", category="keys"
    ).json()
    report = make_report(client, actors["passenger"])
    path = f"/reports/{report['id']}/matches"
    assert [
        row["found_item_id"]
        for row in client.get(path, headers=actors["operator"]).json()
    ] == [eligible["id"]]
    response = client.post(
        path, headers=actors["operator"], json={"found_item_id": other["id"]}
    )
    assert response.status_code == 200 and response.json()["score"] == 0


def test_competing_verifications_reserve_item_only_once(client, actors):
    first = make_report(client, actors["passenger"])
    second = make_report(client, actors["passenger2"])
    item, one = item_and_candidate(client, actors, first)
    two = client.get(
        f"/reports/{second['id']}/matches", headers=actors["operator"]
    ).json()[0]
    assert action(client, actors, one, "select").status_code == 200
    assert action(client, actors, two, "select").status_code == 200
    with ThreadPoolExecutor(max_workers=2) as pool:
        outcomes = list(
            pool.map(
                lambda row: action(client, actors, row, "verify", **VERIFY), (one, two)
            )
        )
    assert sorted(result.status_code for result in outcomes) == [200, 409]
    winner, loser = (one, two) if outcomes[0].is_success else (two, one)
    assert action(client, actors, loser, "reject").status_code == 200
    assert action(client, actors, winner, "close").json()["item"]["id"] == item["id"]
    third = make_report(client, actors["passenger"])
    assert (
        client.get(f"/reports/{third['id']}/matches", headers=actors["operator"]).json()
        == []
    )


def test_validation_and_upload_errors(client, actors):
    report = client.post(
        "/reports",
        headers=actors["passenger"],
        json=REPORT | {"occurred_at": "2026-11-25T10:00"},
    )
    assert report.status_code == 422 and isinstance(report.json()["detail"], str)
    for timestamp in (1, "0001-01-01T00:00:00+01:00"):
        invalid = client.post(
            "/reports",
            headers=actors["passenger"],
            json=REPORT | {"occurred_at": timestamp},
        )
        assert invalid.status_code == 422
    for fields in (
        {"category": "unknown"},
        {"journey_id": "invalid"},
        {"description": "   "},
    ):
        assert (
            client.post(
                "/reports", headers=actors["passenger"], json=REPORT | fields
            ).status_code
            == 422
        )
    assert (
        client.post(
            "/reports", headers=actors["passenger"], json=REPORT | {"status": "closed"}
        ).status_code
        == 422
    )
    assert upload(client, actors["staff"], raw=b"not an image").status_code == 422
    assert upload(client, actors["staff"], mime="image/png").status_code == 422
    assert upload(client, actors["staff"], mime="text/plain").status_code == 422
    assert (
        upload(client, actors["staff"], raw=b"0" * (5 * 1024 * 1024 + 1)).status_code
        == 413
    )
    assert (
        upload(client, actors["staff"], storage_location="unknown").status_code == 422
    )
    assert upload(client, actors["staff"], found_at="yesterday").status_code == 422
    assert client.get("/items", headers=actors["staff"]).json() == []


def test_notification_failure_retry_and_safe_replay(client, actors, sender, settings):
    report = make_report(client, actors["passenger"])
    _, candidate = item_and_candidate(client, actors, report)
    sender.failure = True
    reviewing = action(client, actors, candidate, "select").json()
    assert reviewing["status"] == "reviewing"
    notice = reviewing["notifications"][0]
    assert notice["status"] == "failed" and notice["attempts"] == 1
    assert action(client, actors, candidate, "retry_notification").status_code == 422
    assert (
        action(
            client, actors, candidate, "retry_notification", notification_id="missing"
        ).status_code
        == 404
    )
    sender.failure = False
    for _ in range(2):
        updated = action(
            client,
            actors,
            candidate,
            "retry_notification",
            notification_id=notice["id"],
        ).json()
        assert updated["notifications"][0]["status"] == "accepted"
        assert updated["notifications"][0]["attempts"] == 2
    assert sender.calls == [("passenger@example.test", "contact", notice["id"])] * 2

    sender.failure = True
    verified = action(client, actors, candidate, "verify", **VERIFY).json()
    collection = next(
        row for row in verified["notifications"] if row["kind"] == "collection"
    )
    with connection(settings, write=True) as db:
        db.execute(
            "UPDATE notifications SET first_attempt_at = ?, status = 'uncertain' WHERE id = ?",
            (utc_text(datetime.now(UTC) - timedelta(days=1)), collection["id"]),
        )
    assert (
        action(
            client,
            actors,
            candidate,
            "retry_notification",
            notification_id=collection["id"],
        ).status_code
        == 409
    )


def test_stale_notification_skips_automatic_delivery(client, actors, sender, settings):
    report = make_report(client, actors["passenger"])
    _, candidate = item_and_candidate(client, actors, report)
    selected = action(client, actors, candidate, "select").json()
    notice = selected["notifications"][0]
    with connection(settings, write=True) as db:
        db.execute(
            "UPDATE notifications SET status = 'pending', attempts = 0 WHERE id = ?",
            (notice["id"],),
        )
    assert action(client, actors, candidate, "reject").is_success
    deliver(settings, sender, candidate["id"], notice["id"])
    assert len(sender.calls) == 1
    assert (
        action(
            client,
            actors,
            candidate,
            "retry_notification",
            notification_id=notice["id"],
        ).status_code
        == 409
    )


def test_retention_dry_run_and_complete_deletion(client, actors, settings):
    report = make_report(client, actors["passenger"])
    another = make_report(client, actors["passenger2"])
    item, candidate = item_and_candidate(client, actors, report)
    assert action(client, actors, candidate, "select").is_success
    assert action(client, actors, candidate, "verify", **VERIFY).is_success
    assert action(client, actors, candidate, "close").is_success
    now = datetime.now(UTC)
    with connection(settings, write=True) as db:
        db.execute(
            "UPDATE lost_reports SET updated_at = ? WHERE id = ?",
            (utc_text(now - timedelta(days=30)), report["id"]),
        )
    photo = settings.photos / (item["id"] + ".jpg")
    assert cleanup(settings, now=now) == (1, 1)
    assert photo.is_file()
    assert cleanup(settings, now=now, apply=True) == (1, 1)
    assert cleanup(settings, now=now, apply=True) == (0, 0)
    assert not photo.exists()
    assert (
        client.get(f"/reports/{report['id']}", headers=actors["passenger"]).status_code
        == 404
    )
    assert (
        client.get(
            f"/reports/{another['id']}", headers=actors["passenger2"]
        ).status_code
        == 200
    )
