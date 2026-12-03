import os
import re

from .auth import PASSWORDS
from .db import Settings, connection, initialize, new_id

DEMO_PASSWORD = "DemoPass2026!"
DEMO_PASSENGER = "passenger@example.test"
DEMO_ACCOUNTS = (
    (DEMO_PASSENGER, "passenger"),
    ("passenger2@example.test", "passenger"),
    ("staff@example.test", "staff"),
    ("operator@example.test", "operator"),
)


def seed(settings, passenger_email=DEMO_PASSENGER):
    passenger_email = passenger_email.strip().casefold()
    accounts = ((passenger_email, "passenger"), *DEMO_ACCOUNTS[1:])
    if len({email for email, _ in accounts}) != len(accounts):
        raise ValueError("Choose a mailbox distinct from the other demo users")
    if len(passenger_email) > 254 or not re.fullmatch(
        r"[^\s@]+@[^\s@]+\.[^\s@]+", passenger_email
    ):
        raise ValueError("Enter a valid demo passenger email address")
    initialize(settings)

    with connection(settings, write=True) as db:
        if (
            passenger_email != DEMO_PASSENGER
            and db.execute(
                "SELECT 1 FROM users WHERE email = ?", (DEMO_PASSENGER,)
            ).fetchone()
        ):
            raise ValueError("Use a new DIMA_DATA_DIR for a custom demo mailbox")
        for email, role in accounts:
            existing = db.execute(
                "SELECT role FROM users WHERE email = ?", (email,)
            ).fetchone()
            if existing:
                if existing["role"] != role:
                    raise ValueError("An existing account has a different role")
                continue
            db.execute(
                "INSERT INTO users VALUES (?, ?, ?, ?)",
                (new_id(), email, PASSWORDS.hash(DEMO_PASSWORD), role),
            )


if __name__ == "__main__":
    seed(
        Settings.from_env(), os.environ.get("DIMA_DEMO_PASSENGER_EMAIL", DEMO_PASSENGER)
    )
    print("Demo accounts ready.")
