import argparse
import re
from datetime import UTC, datetime, timedelta

from .db import Settings, connection, utc_text

MIN_CLOSED_AGE = timedelta(days=30)
PHOTO_FILENAME = re.compile(r"[0-9a-f-]{36}\.jpg")


def cleanup(settings, *, apply=False, now=None):
    if not settings.database.exists():
        return 0, 0
    cutoff = utc_text((now or datetime.now(UTC)) - MIN_CLOSED_AGE)
    with connection(settings, write=apply) as db:
        closed = db.execute(
            """SELECT lost_reports.id AS report_id, found_items.id AS item_id, found_items.photo_path
            FROM lost_reports LEFT JOIN matches
                ON matches.report_id = lost_reports.id AND matches.status = 'returned'
            LEFT JOIN found_items
                ON found_items.id = matches.found_item_id AND found_items.status = 'returned'
            WHERE lost_reports.status = 'closed' AND lost_reports.updated_at <= ?""",
            (cutoff,),
        ).fetchall()
        expired_names = {row["photo_path"] for row in closed}
        kept_names = {
            row["photo_path"]
            for row in db.execute("SELECT photo_path FROM found_items")
        }
        photos = [
            photo
            for photo in settings.photos.glob("*.jpg")
            if PHOTO_FILENAME.fullmatch(photo.name)
            and (photo.name in expired_names or photo.name not in kept_names)
        ]
        if apply:
            db.executemany(
                "DELETE FROM lost_reports WHERE id = ?",
                ((row["report_id"],) for row in closed),
            )
            db.executemany(
                "DELETE FROM found_items WHERE id = ?",
                ((row["item_id"],) for row in closed),
            )
    if apply:
        for photo in photos:
            photo.unlink(missing_ok=True)
    return len(closed), len(photos)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Review prototype retention with the API stopped."
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Delete eligible cases, returned items and photos.",
    )
    args = parser.parse_args()
    reports, photos = cleanup(Settings.from_env(), apply=args.apply)
    print(
        f"{'Deleted' if args.apply else 'Eligible'}: {reports} closed cases, {photos} photos."
    )
