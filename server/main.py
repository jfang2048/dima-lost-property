import os
from contextlib import asynccontextmanager
from typing import Annotated, Literal

from fastapi import (
    Depends,
    FastAPI,
    File,
    Form,
    HTTPException,
    Query,
    UploadFile,
)
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import ValidationError

from .auth import Credentials, current_user, require_roles, sign_in, token_hash
from .db import (
    STORAGE_LOCATIONS,
    Settings,
    connection,
    initialize,
    new_id,
    utc_text,
)
from .matching import (
    insert_suggestion,
    match_score,
    rescore_suggestions,
    suggest_for_item,
    suggest_for_report,
)
from .models import (
    ActionInput,
    Category,
    FoundItemInput,
    Login,
    LostReportInput,
    MatchInput,
    ReportCorrection,
    item_view,
    report_view,
)
from .notifications import configured_email, deliver
from .photos import clean_photo
from .timeline import case_timeline
from .transit import catalog, router as transit_router
from .workflow import change_status, lookup_match, match_view, matches_for_report

Authenticated = Annotated[dict, Depends(current_user)]
Passenger = Annotated[dict, require_roles("passenger")]
Staff = Annotated[dict, require_roles("staff")]
InventoryReader = Annotated[dict, require_roles("staff", "operator")]
ReportReader = Annotated[dict, require_roles("passenger", "operator")]
Operator = Annotated[dict, require_roles("operator")]
Search = Annotated[str, Query(max_length=160)]
ReportStatus = Literal["open", "verifying", "ready_for_return", "closed"]
REPORT_COLUMNS = "lost_reports.*, users.email AS passenger_email"
REPORT_SOURCE = "FROM lost_reports JOIN users ON users.id = lost_reports.passenger_id"


def check_journey(settings, journey_id):
    if all(journey["id"] != journey_id for journey in catalog(settings)):
        raise HTTPException(422, "Choose one of the listed journeys.")


def lookup_item(db, item_id):
    row = db.execute("SELECT * FROM found_items WHERE id = ?", (item_id,)).fetchone()
    if not row:
        raise HTTPException(404, "Item not found.")
    return row


def readable_report(db, report_id, user):
    row = db.execute(
        f"SELECT {REPORT_COLUMNS} {REPORT_SOURCE} WHERE lost_reports.id = ?",
        (report_id,),
    ).fetchone()
    if not row or (user["role"] == "passenger" and row["passenger_id"] != user["id"]):
        raise HTTPException(404, "Case not found.")
    return row


def validation_message(exc):
    error = exc.errors()[0]
    field = str(error["loc"][-1])[:40] if error["loc"] else "request"
    return f"{field}: {error['msg']}"


def create_app(settings=None, email=None):
    @asynccontextmanager
    async def lifespan(app):
        app.state.settings = settings if settings is not None else Settings.from_env()
        app.state.email = email if email is not None else configured_email()
        initialize(app.state.settings)
        yield

    app = FastAPI(title="DIMA Lost Property", lifespan=lifespan)
    app.include_router(transit_router)

    @app.middleware("http")
    async def api_headers(request, next_handler):
        response = await next_handler(request)
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    @app.exception_handler(RequestValidationError)
    async def field_error(_request, exc):
        return JSONResponse(
            status_code=422, content={"detail": validation_message(exc)}
        )

    @app.get("/health")
    def health():
        return {"status": "ok"}

    @app.post("/auth/login")
    def login(payload: Login):
        return sign_in(app.state.settings, payload.email, payload.password)

    @app.get("/auth/me")
    def me(user: Authenticated):
        return user

    @app.post("/auth/logout", status_code=204)
    def logout(_user: Authenticated, credentials: Credentials):
        with connection(app.state.settings, write=True) as db:
            db.execute(
                "DELETE FROM sessions WHERE token_hash = ?",
                (token_hash(credentials.credentials),),
            )

    @app.get("/journeys")
    def journeys(_user: Authenticated):
        return catalog(app.state.settings)

    @app.get("/storage-locations")
    def storage_locations(_user: InventoryReader):
        return STORAGE_LOCATIONS

    @app.get("/reports")
    def reports(user: ReportReader, q: Search = "", status: ReportStatus | None = None):
        operator = user["role"] == "operator"
        columns = REPORT_COLUMNS
        if operator:
            columns += """, CASE WHEN lost_reports.status = 'open' THEN (
                SELECT count(*) FROM matches
                JOIN found_items ON found_items.id = matches.found_item_id
                WHERE matches.report_id = lost_reports.id
                    AND matches.status = 'suggested' AND found_items.status = 'stored'
            ) ELSE 0 END AS actionable_candidate_count"""
        with connection(app.state.settings) as db:
            rows = db.execute(
                f"""SELECT {columns} {REPORT_SOURCE}
                WHERE (? OR passenger_id = ?)
                    AND (? IS NULL OR lost_reports.status = ?)
                    AND ((? AND lost_reports.id = lower(trim(?)))
                        OR instr(lower(description), lower(?)) > 0
                        OR instr(lower(journey_id), lower(?)) > 0
                        OR instr(lower(category), lower(?)) > 0)
                ORDER BY updated_at DESC, lost_reports.id""",
                (operator, user["id"], status, status, operator, q, q, q, q),
            )
            result = []
            for row in rows:
                report = report_view(row, internal=operator)
                if operator:
                    report["actionable_candidate_count"] = row["actionable_candidate_count"]
                result.append(report)
            return result

    @app.post("/reports", status_code=201)
    def create_report(payload: LostReportInput, user: Passenger):
        check_journey(app.state.settings, payload.journey_id)
        now = utc_text()
        report_id = new_id()
        with connection(app.state.settings, write=True) as db:
            db.execute(
                """INSERT INTO lost_reports (id, passenger_id, category, description,
                private_distinguishing_details, journey_id, occurred_at, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    report_id,
                    user["id"],
                    payload.category,
                    payload.description,
                    payload.private_distinguishing_details,
                    payload.journey_id,
                    utc_text(payload.occurred_at),
                    now,
                    now,
                ),
            )
            row = readable_report(db, report_id, user)
            suggest_for_report(db, row, app.state.settings.match_window_hours)
            return report_view(row)

    @app.get("/reports/{report_id}")
    def report_detail(report_id: str, user: ReportReader):
        with connection(app.state.settings) as db:
            db.execute("BEGIN")
            result = report_view(
                readable_report(db, report_id, user),
                internal=user["role"] == "operator",
            )
            result["timeline"] = case_timeline(db, report_id)
            return result

    @app.patch("/reports/{report_id}")
    def correct_report(report_id: str, payload: ReportCorrection, user: Passenger):
        with connection(app.state.settings, write=True) as db:
            current = readable_report(db, report_id, user)
            if current["status"] != "open":
                raise HTTPException(409, "Only open cases can be edited.")
            db.execute(
                """UPDATE lost_reports SET description = ?, updated_at = ?,
                    private_distinguishing_details = COALESCE(?, private_distinguishing_details)
                WHERE id = ?""",
                (
                    payload.description,
                    utc_text(),
                    payload.private_distinguishing_details,
                    report_id,
                ),
            )
            updated = readable_report(db, report_id, user)
            if current["description"] != updated["description"]:
                rescore_suggestions(db, updated, app.state.settings.match_window_hours)
            return report_view(updated)

    @app.get("/items")
    def inventory(
        _user: InventoryReader, q: Search = "", category: Category | None = None
    ):
        with connection(app.state.settings) as db:
            rows = db.execute(
                """SELECT * FROM found_items WHERE (? IS NULL OR category = ?)
                AND (instr(lower(description), lower(?)) > 0
                    OR instr(lower(storage_location), lower(?)) > 0
                    OR instr(lower(category), lower(?)) > 0
                    OR instr(lower(journey_id), lower(?)) > 0)
                ORDER BY found_at DESC, id""",
                (category, category, q, q, q, q),
            )
            return [item_view(row) for row in rows]

    @app.post("/items", status_code=201)
    def create_item(
        _user: Staff,
        photo: Annotated[UploadFile, File()],
        category: Annotated[str, Form()],
        journey_id: Annotated[str, Form()],
        found_at: Annotated[str, Form()],
        storage_location: Annotated[str, Form()],
        description: Annotated[str, Form()] = "",
        on_board_location: Annotated[str | None, Form()] = None,
    ):
        try:
            payload = FoundItemInput(
                category=category,
                journey_id=journey_id,
                found_at=found_at,
                storage_location=storage_location,
                description=description,
                on_board_location=(on_board_location or "").strip() or None,
            )
        except ValidationError as exc:
            raise HTTPException(422, validation_message(exc)) from None
        check_journey(app.state.settings, payload.journey_id)
        if payload.storage_location not in STORAGE_LOCATIONS:
            raise HTTPException(422, "Choose one of the demo storage locations.")
        data = clean_photo(photo)
        item_id = new_id()
        filename = f"{item_id}.jpg"
        path = app.state.settings.photos / filename
        created = False
        try:
            with connection(app.state.settings, write=True) as db:
                db.execute(
                    """INSERT INTO found_items (id, staff_id, category, description, journey_id,
                    found_at, on_board_location, storage_location, photo_path)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    (
                        item_id,
                        _user["id"],
                        payload.category,
                        payload.description,
                        payload.journey_id,
                        utc_text(payload.found_at),
                        payload.on_board_location,
                        payload.storage_location,
                        filename,
                    ),
                )
                item = lookup_item(db, item_id)
                with path.open("xb") as file:
                    created = True
                    file.write(data)
                suggest_for_item(db, item, app.state.settings.match_window_hours)
        except Exception:
            if created:
                path.unlink(missing_ok=True)
            raise
        return item_view(item)

    @app.get("/items/{item_id}")
    def item_detail(item_id: str, _user: InventoryReader):
        with connection(app.state.settings) as db:
            return item_view(lookup_item(db, item_id))

    @app.get("/items/{item_id}/photo")
    def photo_detail(item_id: str, _user: InventoryReader):
        with connection(app.state.settings) as db:
            path = app.state.settings.photos / lookup_item(db, item_id)["photo_path"]
        if not path.is_file():
            raise HTTPException(404, "Photo not found.")
        return FileResponse(path, media_type="image/jpeg")

    @app.get("/reports/{report_id}/matches")
    def matches(report_id: str, user: Operator):
        with connection(app.state.settings) as db:
            db.execute("BEGIN")
            readable_report(db, report_id, user)
            return matches_for_report(db, report_id)

    @app.post("/reports/{report_id}/matches")
    def add_candidate(report_id: str, payload: MatchInput, user: Operator):
        with connection(app.state.settings, write=True) as db:
            report = readable_report(db, report_id, user)
            item = lookup_item(db, payload.found_item_id)
            if report["status"] != "open" or item["status"] != "stored":
                raise HTTPException(
                    409, "Only open cases and stored items can be paired."
                )
            score = (
                match_score(report, item, app.state.settings.match_window_hours) or 0
            )
            insert_suggestion(db, report_id, item["id"], score)
            row = db.execute(
                "SELECT * FROM matches WHERE report_id = ? AND found_item_id = ?",
                (report_id, item["id"]),
            ).fetchone()
            return match_view(db, row, item)

    @app.post("/matches/{match_id}/actions")
    def act_on_match(match_id: str, payload: ActionInput, user: Operator):
        with connection(app.state.settings, write=True) as db:
            match = lookup_match(db, match_id)
            if payload.action == "retry_notification":
                if not payload.notification_id:
                    raise HTTPException(422, "Choose a notification to retry.")
                notification = payload.notification_id
            else:
                notification = change_status(db, match, user, payload)
        if notification:
            deliver(
                app.state.settings,
                app.state.email,
                match_id,
                notification,
                retry=payload.action == "retry_notification",
            )
        with connection(app.state.settings) as db:
            match = lookup_match(db, match_id)
            return match_view(db, match, lookup_item(db, match["found_item_id"]))

    if preview_dir := os.environ.get("DIMA_PREVIEW_DIR"):
        app.mount("/preview", StaticFiles(directory=preview_dir, html=True))

    return app


app = create_app()
