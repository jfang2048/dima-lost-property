from fastapi import HTTPException

from .db import utc_text
from .models import item_view
from .notifications import enqueue

MATCH_FIELDS = (
    "id",
    "report_id",
    "found_item_id",
    "score",
    "status",
    "operator_id",
    "verification_note",
    "updated_at",
)


def match_view(db, match, item):
    result = {key: match[key] for key in MATCH_FIELDS}
    result["item"] = item_view(item)
    result["notifications"] = [
        dict(row)
        for row in db.execute(
            """SELECT id, kind, status, attempts FROM notifications
            WHERE match_id = ? ORDER BY kind DESC""",
            (match["id"],),
        )
    ]
    return result


def lookup_match(db, match_id):
    match = db.execute("SELECT * FROM matches WHERE id = ?", (match_id,)).fetchone()
    if not match:
        raise HTTPException(404, "Candidate not found.")
    return match


def invalid_transition():
    return HTTPException(
        409, "This action is unavailable in the current case or item state."
    )


def change_status(db, match, user, action):
    report = db.execute(
        "SELECT * FROM lost_reports WHERE id = ?", (match["report_id"],)
    ).fetchone()
    item = db.execute(
        "SELECT * FROM found_items WHERE id = ?", (match["found_item_id"],)
    ).fetchone()
    before = (match["status"], report["status"], item["status"])
    next_item = None
    email = None

    match action.action:
        case "select":
            if before != ("suggested", "open", "stored"):
                raise invalid_transition()
            next_match, next_report, email = "reviewing", "verifying", "contact"
        case "reject":
            if before[:2] != ("reviewing", "verifying"):
                raise invalid_transition()
            next_match, next_report = "rejected", "open"
        case "verify":
            if before != ("reviewing", "verifying", "stored"):
                raise invalid_transition()
            if not action.verification_note or not action.collection_instructions:
                raise HTTPException(
                    422, "Enter a verification note and collection instructions."
                )
            next_match, next_report, next_item, email = (
                "verified",
                "ready_for_return",
                "reserved",
                "collection",
            )
        case "close":
            if before != ("verified", "ready_for_return", "reserved"):
                raise invalid_transition()
            next_match, next_report, next_item = "returned", "closed", "returned"

    now = utc_text()
    note = (
        action.verification_note
        if action.action in {"reject", "verify"}
        else match["verification_note"]
    )
    instructions = (
        action.collection_instructions
        if action.action == "verify"
        else report["collection_instructions"]
    )
    db.execute(
        """UPDATE matches SET status = ?, verification_note = ?, operator_id = ?, updated_at = ?
        WHERE id = ?""",
        (next_match, note, user["id"], now, match["id"]),
    )
    db.execute(
        """UPDATE lost_reports SET status = ?, collection_instructions = ?, updated_at = ?
        WHERE id = ?""",
        (next_report, instructions, now, report["id"]),
    )
    if next_item:
        db.execute(
            "UPDATE found_items SET status = ? WHERE id = ?", (next_item, item["id"])
        )
    return enqueue(db, match["id"], email) if email else None
