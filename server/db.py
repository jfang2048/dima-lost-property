import os
import sqlite3
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

DEFAULT_DATA = Path(__file__).resolve().parents[1] / "data"

JOURNEYS = (
    {
        "id": "demo-01",
        "name": "Milano Centrale → Como S. Giovanni",
        "stations": ["Milano Centrale", "Como S. Giovanni"],
    },
    {
        "id": "demo-02",
        "name": "Milano Porta Garibaldi → Monza",
        "stations": ["Milano Porta Garibaldi", "Monza"],
    },
    {
        "id": "demo-03",
        "name": "Milano Cadorna → Saronno",
        "stations": ["Milano Cadorna", "Saronno"],
    },
)

STORAGE_LOCATIONS = (
    "Milano Centrale office",
    "Como S. Giovanni office",
    "Saronno depot",
)


@dataclass(frozen=True)
class Settings:
    data_dir: Path = DEFAULT_DATA
    match_window_hours: int = 72

    @classmethod
    def from_env(cls):
        window = int(os.environ.get("DIMA_MATCH_WINDOW_HOURS", "72"))
        if window <= 0:
            raise ValueError("DIMA_MATCH_WINDOW_HOURS must be positive")
        return cls(
            Path(os.environ.get("DIMA_DATA_DIR", DEFAULT_DATA)).expanduser().resolve(),
            window,
        )

    @property
    def database(self):
        return self.data_dir / "lost_property.sqlite3"

    @property
    def photos(self):
        return self.data_dir / "photos"


def new_id():
    return str(uuid4())


def utc_text(value=None):
    if value is None:
        value = datetime.now(UTC)
    return value.astimezone(UTC).isoformat(timespec="microseconds")


@contextmanager
def connection(settings, *, write=False):
    db = sqlite3.connect(settings.database, timeout=5.0, isolation_level=None)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys = ON")
    try:
        if write:
            db.execute("BEGIN IMMEDIATE")
        yield db
        if write:
            db.commit()
    except Exception:
        if write:
            db.rollback()
        raise
    finally:
        db.close()


def initialize(settings):
    settings.photos.mkdir(parents=True, mode=0o700, exist_ok=True)
    with connection(settings) as db:
        db.executescript(Path(__file__).with_name("schema.sql").read_text())
