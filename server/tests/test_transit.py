from io import BytesIO
from zipfile import BadZipFile, ZipFile

import pytest
from fastapi.testclient import TestClient

from server import transit
from server.db import JOURNEYS, Settings
from server.main import create_app
from server.notifications import SimulatedEmail
from server.seed import DEMO_PASSENGER, DEMO_PASSWORD, seed


def sample_feed():
    files = {
        "routes.txt": (
            "route_id,route_short_name,route_long_name,route_type\n"
            "r3,S3,Cadorna-Saronno,2\nr17,R17,Cadorna-Como,2\n"
            "re99,RE99,Test rail route,2\nbus,S3,Replacement bus,3\n"
        ),
        "trips.txt": (
            "trip_id,route_id,service_id\nt3,r3,weekday\nt17,r17,sunday\n"
            "t99,re99,weekday\ntbus,bus,bus\n"
        ),
        "stops.txt": "stop_id,stop_name\na,Milano Cadorna\nb,Saronno\nc,Como Lago\n",
        "stop_times.txt": (
            "trip_id,stop_id,stop_sequence\n"
            "t3,b,20\nt3,a,10\nt17,a,10\nt17,c,20\n"
            "t99,a,10\nt99,c,20\ntbus,c,10\ntbus,b,20\n"
        ),
        "calendar.txt": "service_id,start_date,end_date\nweekday,20990102,20990129\n",
        "calendar_dates.txt": (
            "service_id,date,exception_type\nsunday,20990101,1\n"
            "weekday,20990201,2\nbus,20991231,1\n"
        ),
    }
    contents = BytesIO()
    with ZipFile(contents, "w") as archive:
        for name, text in files.items():
            archive.writestr(name, text)
    return contents.getvalue()


def test_offline_keeps_existing_journeys(tmp_path):
    settings = Settings(tmp_path)
    catalog = transit.catalog(settings)
    assert catalog[: len(JOURNEYS)] == list(JOURNEYS)
    real_routes = {journey["id"]: journey for journey in catalog[len(JOURNEYS) :]}
    assert len(real_routes) >= 50
    assert "Milano Centrale" in real_routes["trenord-re6"]["stations"]
    assert transit.source_status(settings)["sha256"]


def test_refresh_imports_lines_and_published_dates(tmp_path, monkeypatch):
    settings = Settings(tmp_path)
    monkeypatch.setattr(
        transit, "urlopen", lambda *args, **kwargs: BytesIO(sample_feed())
    )

    transit.refresh(settings)

    catalog = transit.catalog(settings)
    assert catalog[: len(JOURNEYS)] == list(JOURNEYS)
    by_id = {journey["id"]: journey for journey in catalog}
    assert [by_id[key] for key in ("trenord-s3", "trenord-r17", "trenord-re99")] == [
        {
            "id": "trenord-s3",
            "name": "S3 · Cadorna-Saronno",
            "stations": ["Milano Cadorna", "Saronno"],
        },
        {
            "id": "trenord-r17",
            "name": "R17 · Cadorna-Como",
            "stations": ["Como Lago", "Milano Cadorna"],
        },
        {
            "id": "trenord-re99",
            "name": "RE99 · Test rail route",
            "stations": ["Como Lago", "Milano Cadorna"],
        },
    ]
    metadata = transit.source_status(settings)
    assert metadata["service_start"] == "2099-01-01"
    assert metadata["service_end"] == "2099-01-29"
    assert metadata["status"] == "upcoming"
    assert {"trenord-s3", "trenord-r17"} <= set(metadata["journey_ids"])


def test_bad_refresh_keeps_last_snapshot(tmp_path, monkeypatch):
    settings = Settings(tmp_path)
    monkeypatch.setattr(
        transit, "urlopen", lambda *args, **kwargs: BytesIO(sample_feed())
    )
    transit.refresh(settings)
    snapshot = (tmp_path / transit.CACHE_FILE).read_bytes()

    monkeypatch.setattr(
        transit, "urlopen", lambda *args, **kwargs: BytesIO(b"not a zip")
    )
    with pytest.raises(BadZipFile):
        transit.refresh(settings)

    assert (tmp_path / transit.CACHE_FILE).read_bytes() == snapshot


def test_imported_journey_can_be_used_in_report(tmp_path, monkeypatch):
    settings = Settings(tmp_path)
    seed(settings)
    monkeypatch.setattr(
        transit, "urlopen", lambda *args, **kwargs: BytesIO(sample_feed())
    )
    transit.refresh(settings)

    with TestClient(create_app(settings, SimulatedEmail())) as client:
        assert client.get("/transit/source").json()["status"] == "upcoming"
        login = client.post(
            "/auth/login", json={"email": DEMO_PASSENGER, "password": DEMO_PASSWORD}
        )
        headers = {"Authorization": f"Bearer {login.json()['token']}"}
        response = client.get("/journeys", headers=headers)
        assert "trenord-r17" in {journey["id"] for journey in response.json()}

        report = client.post(
            "/reports",
            headers=headers,
            json={
                "category": "bag",
                "description": "Blue canvas bag",
                "private_distinguishing_details": "Blue star stitched inside",
                "journey_id": "trenord-r17",
                "occurred_at": "2026-11-25T10:00:00+01:00",
            },
        )
        assert report.status_code == 201, report.text
        assert report.json()["journey_id"] == "trenord-r17"
