import os
from datetime import UTC, datetime, timedelta

import httpx
from fastapi import HTTPException

from .db import connection, new_id, utc_text

MESSAGES = {
    "contact": "An operator is reviewing your lost-property case. Please sign in to check its status.",
    "collection": "Your lost-property case is ready for collection. Please sign in for instructions.",
}


class SimulatedEmail:
    def send(self, recipient, kind, notification_id):
        return "simulated", None


class ResendEmail:
    def __init__(self, api_key, sender_email, *, transport=None):
        self.api_key = api_key
        self.sender_email = sender_email
        self.transport = transport

    def send(self, recipient, kind, notification_id):
        try:
            with httpx.Client(timeout=5.0, transport=self.transport) as client:
                response = client.post(
                    "https://api.resend.com/emails",
                    headers={
                        "Authorization": f"Bearer {self.api_key}",
                        "Idempotency-Key": f"dima/{notification_id}",
                    },
                    json={
                        "from": self.sender_email,
                        "to": [recipient],
                        "subject": "DIMA Lost Property case update",
                        "text": MESSAGES[kind],
                    },
                )
            if response.is_success:
                provider_id = response.json().get("id")
                if isinstance(provider_id, str) and provider_id:
                    return "accepted", provider_id
                return "uncertain", None
            if response.status_code in {408, 409} or response.status_code >= 500:
                return "uncertain", None
            return "failed", None
        except (httpx.RequestError, ValueError, AttributeError):
            return "uncertain", None


def configured_email():
    mode = os.environ.get("DIMA_EMAIL_MODE", "simulated")
    if mode == "simulated":
        return SimulatedEmail()
    if mode != "resend":
        raise ValueError("DIMA_EMAIL_MODE must be simulated or resend")
    key = os.environ.get("RESEND_API_KEY")
    sender = os.environ.get("RESEND_FROM")
    if not key or not sender:
        raise ValueError("Set RESEND_API_KEY and RESEND_FROM for Resend mode")
    return ResendEmail(key, sender)


def enqueue(db, match_id, kind):
    notification_id = new_id()
    db.execute(
        """INSERT INTO notifications (id, match_id, kind, updated_at)
        VALUES (?, ?, ?, ?)""",
        (notification_id, match_id, kind, utc_text()),
    )
    return notification_id


def deliver(settings, sender, match_id, notification_id, *, retry=False):
    """Claim the attempt in SQLite before calling the provider outside the write transaction."""
    now = datetime.now(UTC)
    with connection(settings, write=True) as db:
        row = db.execute(
            """SELECT notifications.*, users.email, matches.status AS match_status
            FROM notifications JOIN matches ON matches.id = notifications.match_id
            JOIN lost_reports ON lost_reports.id = matches.report_id
            JOIN users ON users.id = lost_reports.passenger_id
            WHERE notifications.id = ? AND notifications.match_id = ?""",
            (notification_id, match_id),
        ).fetchone()
        if not row:
            raise HTTPException(404, "Notification not found.")
        if row["status"] in {"accepted", "simulated"}:
            return
        if row["match_status"] in {"rejected", "returned"}:
            if retry:
                raise HTTPException(
                    409, "This notification no longer applies to the case."
                )
            return
        if row["first_attempt_at"]:
            first_attempt = datetime.fromisoformat(row["first_attempt_at"])
            if now - first_attempt >= timedelta(hours=23, minutes=59):
                raise HTTPException(
                    409,
                    "The safe retry window has expired. Check delivery before contacting the passenger.",
                )
        if row["status"] == "sending":
            last_attempt = datetime.fromisoformat(row["updated_at"])
            if now - last_attempt < timedelta(minutes=1):
                return

        attempt = row["attempts"] + 1
        db.execute(
            """UPDATE notifications SET status = 'sending', attempts = ?,
            first_attempt_at = COALESCE(first_attempt_at, ?), updated_at = ? WHERE id = ?""",
            (attempt, utc_text(now), utc_text(now), notification_id),
        )

    status, provider_id = sender.send(row["email"], row["kind"], notification_id)
    with connection(settings, write=True) as db:
        db.execute(
            """UPDATE notifications SET status = ?, provider_id = ?, updated_at = ?
            WHERE id = ? AND attempts = ?""",
            (status, provider_id, utc_text(), notification_id, attempt),
        )
