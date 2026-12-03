import json

import httpx
import pytest

from server.notifications import ResendEmail, SimulatedEmail


def test_resend_contract():
    def provider(request):
        assert request.method == "POST"
        assert str(request.url) == "https://api.resend.com/emails"
        assert request.headers["Authorization"] == "Bearer mock-key"
        assert request.headers["Idempotency-Key"] == "dima/test-notice"
        payload = json.loads(request.content)
        assert payload["from"] == "prototype@example.test"
        assert payload["to"] == ["passenger@example.test"]
        assert payload["subject"] and "sign in" in payload["text"]
        return httpx.Response(200, json={"id": "test-provider-id"})

    sender = ResendEmail(
        "mock-key", "prototype@example.test", transport=httpx.MockTransport(provider)
    )
    assert sender.send("passenger@example.test", "contact", "test-notice") == (
        "accepted",
        "test-provider-id",
    )


@pytest.mark.parametrize(
    ("http_status", "payload", "expected"),
    [
        (400, {}, "failed"),
        (409, {}, "uncertain"),
        (500, {}, "uncertain"),
        (200, {"unexpected": "value"}, "uncertain"),
    ],
)
def test_resend_ambiguous_and_rejected_responses(http_status, payload, expected):
    def provider(_request):
        return httpx.Response(http_status, json=payload)

    sender = ResendEmail(
        "mock-key", "prototype@example.test", transport=httpx.MockTransport(provider)
    )
    assert sender.send("passenger@example.test", "collection", "test-notice") == (
        expected,
        None,
    )


def test_resend_timeout_is_uncertain():
    def provider(request):
        raise httpx.ReadTimeout("Lost response", request=request)

    sender = ResendEmail(
        "mock-key", "prototype@example.test", transport=httpx.MockTransport(provider)
    )
    assert sender.send("passenger@example.test", "collection", "test-notice") == (
        "uncertain",
        None,
    )


def test_simulated_status_is_distinct():
    assert SimulatedEmail().send(
        "passenger@example.test", "contact", "test-notice"
    ) == ("simulated", None)
