"""Refresh the railway route catalog from the public Trenord GTFS archive."""

import argparse
import csv
import hashlib
import json
from collections import defaultdict
from datetime import datetime
from io import BytesIO, TextIOWrapper
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import URLError
from urllib.request import urlopen
from zipfile import BadZipFile, ZipFile
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Request

from .db import JOURNEYS, Settings, utc_text

SOURCE = "https://www.dati.lombardia.it/Mobilit-e-trasporti/Orario-Ferroviario-Regionale-Gtfs/3z4k-mxz9"
DOWNLOAD = "https://www.dati.lombardia.it/download/3z4k-mxz9/application/zip"
LICENSE = "https://creativecommons.org/licenses/by/4.0/"
ATTRIBUTION = "Trenord, via Regione Lombardia Open Data (CC BY 4.0)"
CACHE_FILE = "transit.json"
BUNDLED_CATALOG = Path(__file__).with_name("trenord-catalog.json")
ROME = ZoneInfo("Europe/Rome")

router = APIRouter()


def csv_rows(archive, name):
    with archive.open(name) as stream:
        yield from csv.DictReader(
            TextIOWrapper(stream, encoding="utf-8-sig", newline="")
        )


def service_dates(archive, service_ids):
    names = archive.namelist()
    if "calendar.txt" in names:
        for row in csv_rows(archive, "calendar.txt"):
            if row["service_id"] in service_ids:
                yield row["start_date"]
                yield row["end_date"]
    if "calendar_dates.txt" in names:
        for row in csv_rows(archive, "calendar_dates.txt"):
            if row["service_id"] in service_ids and row["exception_type"] == "1":
                yield row["date"]


def parse_catalog(contents):
    with ZipFile(BytesIO(contents)) as archive:
        routes = {
            route["route_id"]: route
            for route in csv_rows(archive, "routes.txt")
            if route["route_type"] == "2"
            and route["route_short_name"]
            and route["route_id"] != "TN_Unspecified_Line"
        }
        trips = {
            row["trip_id"]: (row["route_id"], row["service_id"])
            for row in csv_rows(archive, "trips.txt")
            if row["route_id"] in routes
        }
        stops = {
            row["stop_id"]: row["stop_name"] for row in csv_rows(archive, "stops.txt")
        }
        stations = defaultdict(set)
        services = set()
        for row in csv_rows(archive, "stop_times.txt"):
            if trip := trips.get(row["trip_id"]):
                route_id, service_id = trip
                stations[route_id].add(stops[row["stop_id"]])
                services.add(service_id)

        journeys = []
        for route_id, route in routes.items():
            names = stations[route_id]
            if len(names) < 2:
                continue
            code = route["route_short_name"]
            journeys.append(
                {
                    "id": f"trenord-{code.lower()}",
                    "name": f"{code} · {route['route_long_name']}",
                    "stations": sorted(names, key=str.casefold),
                }
            )
        if not journeys:
            raise ValueError("the feed lacks named railway routes with usable stops")
        start, end = None, None
        for date in service_dates(archive, services):
            start = date if start is None else min(start, date)
            end = date if end is None else max(end, date)
        if start is None:
            raise ValueError("the feed lacks service dates for railway routes")

    return {
        "journeys": journeys,
        "fetched_at": utc_text(),
        "service_start": datetime.strptime(start, "%Y%m%d").date().isoformat(),
        "service_end": datetime.strptime(end, "%Y%m%d").date().isoformat(),
        "sha256": hashlib.sha256(contents).hexdigest(),
    }


def refresh(settings):
    limit = 16 * 1024 * 1024
    with urlopen(DOWNLOAD, timeout=30) as response:
        contents = response.read(limit + 1)
    if len(contents) > limit:
        raise ValueError("the compressed feed exceeds the 16 MiB limit")
    snapshot = parse_catalog(contents)
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    path = settings.data_dir / CACHE_FILE
    with NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=path.parent, delete_on_close=False
    ) as stream:
        json.dump(snapshot, stream, ensure_ascii=False, indent=2)
        stream.write("\n")
        stream.close()
        Path(stream.name).replace(path)
    return snapshot


def read_catalog(settings):
    bundled = json.loads(BUNDLED_CATALOG.read_text(encoding="utf-8"))
    path = settings.data_dir / CACHE_FILE
    try:
        cached = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return bundled
    if cached["fetched_at"] < bundled["fetched_at"]:
        return bundled
    journeys = {journey["id"]: journey for journey in bundled["journeys"]}
    journeys.update({journey["id"]: journey for journey in cached["journeys"]})
    return {**cached, "journeys": list(journeys.values())}


def catalog(settings):
    return [*JOURNEYS, *read_catalog(settings)["journeys"]]


def source_status(settings):
    snapshot = read_catalog(settings)
    service_start = snapshot.get("service_start")
    service_end = snapshot.get("service_end")
    today = datetime.now(ROME).date().isoformat()
    status = "not_loaded"
    if service_end:
        if today < service_start:
            status = "upcoming"
        elif service_end < today:
            status = "expired"
        else:
            status = "ready"
    return {
        "status": status,
        "source": SOURCE,
        "attribution": ATTRIBUTION,
        "license": LICENSE,
        "fetched_at": snapshot.get("fetched_at"),
        "service_start": service_start,
        "service_end": service_end,
        "sha256": snapshot.get("sha256"),
        "journey_ids": [journey["id"] for journey in snapshot.get("journeys", ())],
    }


@router.get("/transit/source")
def transit_source(request: Request):
    return source_status(request.app.state.settings)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["refresh", "status"])
    args = parser.parse_args()
    settings = Settings.from_env()
    if args.command == "refresh":
        try:
            refresh(settings)
        except (
            URLError,
            OSError,
            BadZipFile,
            KeyError,
            ValueError,
            csv.Error,
        ) as error:
            parser.exit(1, f"Transit refresh failed: {error}\n")
    print(json.dumps(source_status(settings), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
