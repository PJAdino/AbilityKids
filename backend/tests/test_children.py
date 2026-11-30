import uuid

from tests.conftest import auth_headers

API = "/api/v1/children"


def _create(client, headers, **overrides):
    body = {"nickname": "Ami", "age_range": "3-4", "avatar_id": "lion"} | overrides
    return client.post(API, json=body, headers=headers)


def test_create_list_update_delete(client):
    h = auth_headers(client)
    child_id = str(uuid.uuid4())
    r = _create(client, h, id=child_id, nickname="  Ami  ")
    assert r.status_code == 201
    assert r.json()["id"] == child_id
    assert r.json()["nickname"] == "Ami"

    assert [c["id"] for c in client.get(API, headers=h).json()] == [child_id]

    r = client.patch(f"{API}/{child_id}", json={"avatar_id": "zebra"}, headers=h)
    assert r.json()["avatar_id"] == "zebra"

    assert client.delete(f"{API}/{child_id}", headers=h).status_code == 204
    assert client.get(API, headers=h).json() == []
    assert client.get(f"{API}/{child_id}", headers=h).status_code == 404


def test_rejects_unknown_avatar_and_long_nickname(client):
    h = auth_headers(client)
    assert _create(client, h, avatar_id="dragon").status_code == 422
    assert _create(client, h, nickname="x" * 31).status_code == 422
    assert _create(client, h, nickname="   ").status_code == 422


def test_duplicate_client_id_rejected(client):
    h = auth_headers(client)
    child_id = str(uuid.uuid4())
    assert _create(client, h, id=child_id).status_code == 201
    assert _create(client, h, id=child_id).status_code == 409


def test_parents_cannot_see_each_others_children(client):
    a = auth_headers(client, "a@example.com")
    b = auth_headers(client, "b@example.com")
    child_id = _create(client, a).json()["id"]

    assert client.get(API, headers=b).json() == []
    for method, url, body in [
        ("get", f"{API}/{child_id}", None),
        ("patch", f"{API}/{child_id}", {"nickname": "Hacked"}),
        ("delete", f"{API}/{child_id}", None),
        ("get", f"{API}/{child_id}/preferences", None),
        ("patch", f"{API}/{child_id}/preferences", {"animations": "off"}),
    ]:
        r = client.request(method, url, json=body, headers=b)
        assert r.status_code == 404, (method, url)
    # Still intact for the owner.
    assert client.get(f"{API}/{child_id}", headers=a).json()["nickname"] == "Ami"
    # Taking over someone else's id by creating with it is refused.
    assert _create(client, b, id=child_id).status_code == 409


def test_default_preferences_depend_on_age(client):
    h = auth_headers(client)
    young = _create(client, h, age_range="2-3").json()["id"]
    older = _create(client, h, age_range="4-5").json()["id"]
    p_young = client.get(f"{API}/{young}/preferences", headers=h).json()
    p_older = client.get(f"{API}/{older}/preferences", headers=h).json()
    assert p_young["difficulty"] == "supported"
    assert p_older["difficulty"] == "standard"
    assert p_young["interaction"] == "tap"
    assert p_young["auto_adapt"] is True
    assert p_young["choice_count"] is None


def test_update_preferences(client):
    h = auth_headers(client)
    cid = _create(client, h).json()["id"]
    r = client.patch(
        f"{API}/{cid}/preferences",
        json={"animations": "reduced", "sound_effects": "muted", "choice_count": 2},
        headers=h,
    )
    assert r.status_code == 200
    p = r.json()
    assert (p["animations"], p["sound_effects"], p["choice_count"]) == ("reduced", "muted", 2)

    # Explicit null resets choice_count to "use difficulty default".
    r = client.patch(f"{API}/{cid}/preferences", json={"choice_count": None}, headers=h)
    assert r.json()["choice_count"] is None
    assert r.json()["animations"] == "reduced"

    assert (
        client.patch(f"{API}/{cid}/preferences", json={"choice_count": 7}, headers=h).status_code
        == 422
    )
    assert (
        client.patch(f"{API}/{cid}/preferences", json={"animations": None}, headers=h).status_code
        == 422
    )
