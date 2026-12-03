import hashlib
import secrets
from datetime import UTC, datetime, timedelta
from typing import Annotated

from argon2 import PasswordHasher
from argon2.exceptions import VerificationError
from fastapi import Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .db import connection, utc_text

PASSWORDS = PasswordHasher()
DUMMY_HASH = PASSWORDS.hash(secrets.token_urlsafe(32))
BEARER = HTTPBearer(auto_error=False)
Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(BEARER)]


def token_hash(token):
    return hashlib.sha256(token.encode()).hexdigest()


def invalid_credentials(detail):
    return HTTPException(401, detail, headers={"WWW-Authenticate": "Bearer"})


def sign_in(settings, email, password):
    with connection(settings) as db:
        user = db.execute(
            "SELECT id, email, role, password_hash FROM users WHERE email = ?",
            (email.casefold(),),
        ).fetchone()
    try:
        PASSWORDS.verify(user["password_hash"] if user else DUMMY_HASH, password)
    except VerificationError:
        raise invalid_credentials("Invalid email or password.") from None
    if not user:
        raise invalid_credentials("Invalid email or password.")

    token = secrets.token_urlsafe(32)
    expires_at = utc_text(datetime.now(UTC) + timedelta(hours=12))
    with connection(settings, write=True) as db:
        db.execute("DELETE FROM sessions WHERE expires_at <= ?", (utc_text(),))
        db.execute(
            "INSERT INTO sessions VALUES (?, ?, ?)",
            (token_hash(token), user["id"], expires_at),
        )
    return {"token": token, "user": {key: user[key] for key in ("id", "email", "role")}}


def current_user(request: Request, credentials: Credentials):
    if not credentials:
        raise invalid_credentials("Sign in to continue.")
    with connection(request.app.state.settings) as db:
        user = db.execute(
            """SELECT users.id, users.email, users.role
            FROM sessions JOIN users ON sessions.user_id = users.id
            WHERE token_hash = ? AND expires_at > ?""",
            (token_hash(credentials.credentials), utc_text()),
        ).fetchone()
    if not user:
        raise invalid_credentials("This session has expired. Sign in again.")
    return dict(user)


def require_roles(*roles):
    def authorized(user: Annotated[dict, Depends(current_user)]):
        if user["role"] not in roles:
            raise HTTPException(403, "Your role cannot perform this action.")
        return user

    return Depends(authorized)
