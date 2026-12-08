from datetime import UTC, datetime
from typing import Annotated, Literal

from pydantic import BaseModel, BeforeValidator, ConfigDict, StringConstraints

Category = Literal["bag", "electronics", "clothing", "documents", "keys", "other"]
ShortText = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=160)
]
Description = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1200)
]
OptionalDescription = Annotated[
    str, StringConstraints(strip_whitespace=True, max_length=1200)
]


def parse_timestamp(value):
    if not isinstance(value, str) or "T" not in value:
        raise ValueError("use an ISO 8601 timestamp with timezone")
    try:
        timestamp = datetime.fromisoformat(value)
        if timestamp.utcoffset() is not None:
            return timestamp.astimezone(UTC)
    except (ValueError, OverflowError):
        pass
    raise ValueError("use an ISO 8601 timestamp with timezone")


Timestamp = Annotated[datetime, BeforeValidator(parse_timestamp)]


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Login(Input):
    email: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=3, max_length=254)
    ]
    password: Annotated[str, StringConstraints(min_length=1, max_length=1024)]


class LostReportInput(Input):
    category: Category
    description: Description
    private_distinguishing_details: Description
    journey_id: ShortText
    occurred_at: Timestamp


class ReportCorrection(Input):
    description: Description
    private_distinguishing_details: Description | None = None


class FoundItemInput(Input):
    category: Category
    description: OptionalDescription = ""
    journey_id: ShortText
    found_at: Timestamp
    on_board_location: ShortText | None = None
    storage_location: ShortText


class MatchInput(Input):
    found_item_id: ShortText


class ActionInput(Input):
    action: Literal["select", "reject", "verify", "close", "retry_notification"]
    verification_note: Description | None = None
    collection_instructions: Description | None = None
    notification_id: ShortText | None = None


def report_view(row, *, internal=False):
    result = {
        key: row[key]
        for key in (
            "id",
            "category",
            "description",
            "journey_id",
            "occurred_at",
            "status",
            "collection_instructions",
            "created_at",
            "updated_at",
        )
    }
    if internal:
        for key in (
            "passenger_id",
            "passenger_email",
            "private_distinguishing_details",
        ):
            result[key] = row[key]
    return result


def item_view(row):
    result = {
        key: row[key]
        for key in (
            "id",
            "staff_id",
            "category",
            "description",
            "journey_id",
            "found_at",
            "on_board_location",
            "storage_location",
            "status",
        )
    }
    result["photo_url"] = f"/items/{row['id']}/photo"
    return result
