from server.tests.test_api import (
    action,
    actors,
    client,
    item_and_candidate,
    make_report,
    sender,
    settings,
    upload,
)


def test_owner_correction_rescores_suggestions_and_keeps_private_clue(
    client, actors, sender
):
    owner = actors["passenger"]
    operator = actors["operator"]
    report = make_report(client, owner)
    url = f"/reports/{report['id']}"
    timeline = client.get(url, headers=owner).json()["timeline"]
    item, exact = item_and_candidate(client, actors, report)
    _, rejected = item_and_candidate(client, actors, report, description="Other bag")
    assert action(client, actors, rejected, "reject").status_code == 200
    cross_category = upload(client, actors["staff"], category="other").json()
    manual = client.post(
        f"{url}/matches", headers=operator, json={"found_item_id": cross_category["id"]}
    ).json()
    assert manual["score"] == 0

    updated = client.patch(url, headers=owner, json={"description": "Red rucksack"})
    assert updated.status_code == 200, updated.text
    assert updated.json()["description"] == "Red rucksack"
    assert updated.json()["status"] == "open"
    assert "private_distinguishing_details" not in updated.json()
    assert (
        client.get(url, headers=operator).json()["private_distinguishing_details"]
        == "Handwritten star inside the right pocket"
    )
    suggestions = {
        row["id"]: row for row in client.get(f"{url}/matches", headers=operator).json()
    }
    assert suggestions[exact["id"]]["score"] < exact["score"]
    assert suggestions[exact["id"]]["found_item_id"] == item["id"]
    assert suggestions[rejected["id"]]["status"] == "rejected"
    assert suggestions[rejected["id"]]["score"] == rejected["score"]
    assert suggestions[manual["id"]]["score"] == 0
    assert suggestions[manual["id"]]["status"] == "suggested"

    updated = client.patch(
        url,
        headers=owner,
        json={
            "description": "Red rucksack",
            "private_distinguishing_details": "Purple patch inside the left pocket",
        },
    )
    assert updated.status_code == 200
    assert (
        client.get(url, headers=operator).json()["private_distinguishing_details"]
        == "Purple patch inside the left pocket"
    )
    assert client.get(url, headers=owner).json()["timeline"] == timeline
    assert sender.calls == []


def test_correction_is_owner_only_and_requires_open_status(client, actors):
    owner = actors["passenger"]
    report = make_report(client, owner)
    url = f"/reports/{report['id']}"
    payload = {"description": "Corrected bag description"}
    assert client.patch(url, json=payload).status_code == 401
    assert client.patch(url, headers=actors["passenger2"], json=payload).status_code == 404
    for role in ("staff", "operator"):
        assert client.patch(url, headers=actors[role], json=payload).status_code == 403
    invalid = client.patch(
        url, headers=owner, json={**payload, "journey_id": "demo-02"}
    )
    assert invalid.status_code == 422
    _, candidate = item_and_candidate(client, actors, report)
    assert action(client, actors, candidate, "select").status_code == 200
    assert client.patch(url, headers=owner, json=payload).status_code == 409
    assert client.get(url, headers=owner).json()["description"] == report["description"]
