import re
import unicodedata
from datetime import datetime

from .db import new_id, utc_text

STOP_WORDS = frozenset(
    {"a", "an", "and", "in", "of", "on", "the", "with", "con", "di", "il", "la"}
)


def keywords(description):
    text = unicodedata.normalize("NFKC", description).casefold()
    return {word for word in re.findall(r"[^\W_]+", text) if word not in STOP_WORDS}


def match_score(report, item, window_hours):
    """Return an integer out of 100 or None when the pair is ineligible."""
    if (
        report["category"] != item["category"]
        or report["journey_id"] != item["journey_id"]
    ):
        return None
    loss = datetime.fromisoformat(report["occurred_at"])
    found = datetime.fromisoformat(item["found_at"])
    hours = abs((loss - found).total_seconds()) / 3600
    if hours > window_hours:
        return None
    lost_terms = keywords(report["description"])
    found_terms = keywords(item["description"])
    union = lost_terms | found_terms
    overlap = len(lost_terms & found_terms) / len(union) if union else 0
    return round(40 + 35 * (1 - hours / window_hours) + 25 * overlap)


def insert_suggestion(db, report_id, item_id, score):
    db.execute(
        """INSERT INTO matches (id, report_id, found_item_id, score, updated_at)
        VALUES (?, ?, ?, ?, ?) ON CONFLICT(report_id, found_item_id) DO NOTHING""",
        (new_id(), report_id, item_id, score, utc_text()),
    )


def suggest_for_report(db, report, window_hours):
    items = db.execute(
        """SELECT * FROM found_items
        WHERE category = ? AND journey_id = ? AND status = 'stored'""",
        (report["category"], report["journey_id"]),
    )
    for item in items:
        score = match_score(report, item, window_hours)
        if score is not None:
            insert_suggestion(db, report["id"], item["id"], score)


def rescore_suggestions(db, report, window_hours):
    suggestions = db.execute(
        """SELECT found_items.*, matches.id AS match_id, matches.score
        FROM matches JOIN found_items ON found_items.id = matches.found_item_id
        WHERE matches.report_id = ? AND matches.status = 'suggested'""",
        (report["id"],),
    ).fetchall()
    for item in suggestions:
        score = match_score(report, item, window_hours) or 0
        if score != item["score"]:
            db.execute(
                "UPDATE matches SET score = ?, updated_at = ? WHERE id = ?",
                (score, report["updated_at"], item["match_id"]),
            )


def suggest_for_item(db, item, window_hours):
    reports = db.execute(
        """SELECT * FROM lost_reports
        WHERE category = ? AND journey_id = ? AND status IN ('open', 'verifying')""",
        (item["category"], item["journey_id"]),
    )
    for report in reports:
        score = match_score(report, item, window_hours)
        if score is not None:
            insert_suggestion(db, report["id"], item["id"], score)
