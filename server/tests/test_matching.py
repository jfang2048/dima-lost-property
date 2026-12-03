import pytest

from server.matching import match_score


@pytest.fixture
def report():
    return {
        "category": "bag",
        "journey_id": "demo-01",
        "description": "Blue café bag",
        "occurred_at": "2026-11-25T10:00:00+01:00",
    }


def item(*, description="", found_at="2026-11-25T09:00:00Z", **fields):
    return {
        "category": "bag",
        "journey_id": "demo-01",
        "found_at": found_at,
        "description": description,
    } | fields


def test_text_and_time_ranking(report):
    assert match_score(report, item(description="BLUE CAFE\u0301 BAG"), 72) == 100
    assert match_score(report, item(description="blue bag"), 72) == 92
    assert match_score(report, item(description="unrelated"), 72) == 75
    assert match_score(report, item(), 72) == 75
    assert match_score(report, item(found_at="2026-11-26T09:00:00Z"), 72) == 63


def test_window_and_filters(report):
    assert match_score(report, item(found_at="2026-11-28T09:00:00Z"), 72) == 40
    assert match_score(report, item(found_at="2026-11-28T09:00:01Z"), 72) is None
    assert match_score(report, item(found_at="2026-11-22T09:00:00Z"), 72) == 40
    assert match_score(report, item(journey_id="demo-02"), 72) is None
    assert match_score(report, item(category="keys"), 72) is None
