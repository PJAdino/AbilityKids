import uuid
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest

from app.core.config import get_settings
from app.modules.activities.seed import seed_activities
from tests.conftest import PASSWORD, auth_headers

DEVICE = "device-aaaa-1111"


@pytest.fixture(autouse=True)
def _catalogue(db):
    seed_activities(db, Path(get_settings().content_dir))


def iso(dt: datetime) -> str:
    return dt.astimezone(UTC).isoformat().replace("+00:00", "Z")


def child(cid: uuid.UUID, nickname="Ami", updated=None, deleted=None) -> dict:
    return {
        "id": str(cid),
        "nickname": nickname,
        "age_range": "3-4",
        "avatar_id": "lion",
        "updated_at": iso(updated or datetime.now(UTC)),
        "deleted_at": iso(deleted) if deleted else None,
    }


def prefs(cid: uuid.UUID, difficulty="standard", updated=None) -> dict:
    return {
        "child_id": str(cid),
        "instructions": "both",
        "sound_effects": "normal",
        "animations": "normal",
        "difficulty": difficulty,
        "choice_count": None,
        "feedback": "both",
        "interaction": "tap",
        "auto_adapt": True,
        "updated_at": iso(updated or datetime.now(UTC)),
    }


def attempt(cid: uuid.UUID, aid=None, session=None, **over) -> dict:
    start = datetime.now(UTC) - timedelta(minutes=5)
    body = {
        "id": str(aid or uuid.uuid4()),
        "child_id": str(cid),
        "session_id": str(session) if session else None,
        "activity_id": "animal_find_01",
        "activity_version": 1,
        "difficulty": "standard",
        "started_at": iso(start),
        "ended_at": iso(start + timedelta(minutes=2)),
        "outcome": "completed",
        "assistance": "hint",
        "items_total": 4,
        "items_independent": 3,
        "choices_reduced": False,
    }
    return body | over


def sync(client, headers, cursor=None, **push) -> dict:
    r = client.post(
        "/api/v1/sync", headers=headers, json={"device_id": DEVICE, "cursor": cursor, "push": push}
    )
    assert r.status_code == 200, r.text
    return r.json()


def test_push_then_pull_on_a_second_device(client):
    h = auth_headers(client)
    cid, sid = uuid.uuid4(), uuid.uuid4()
    now = datetime.now(UTC)
    out = sync(
        client,
        h,
        children=[child(cid)],
        preferences=[prefs(cid, "supported")],
        sessions=[{"id": str(sid), "child_id": str(cid), "started_at": iso(now), "ended_at": None}],
        attempts=[attempt(cid, session=sid)],
    )
    assert out["rejected"] == []
    assert out["accepted"]["children"] == [str(cid)]
    assert len(out["accepted"]["attempts"]) == 1
    # Echo suppression: the pushing device isn't sent its own rows back.
    assert out["pull"] == {"children": [], "preferences": [], "attempts": []}

    fresh = sync(client, h)  # a second phone, first sync
    assert [c["id"] for c in fresh["pull"]["children"]] == [str(cid)]
    assert fresh["pull"]["preferences"][0]["difficulty"] == "supported"
    assert fresh["pull"]["attempts"][0]["session_id"] == str(sid)
    assert fresh["cursor"] >= out["cursor"]

    # Nothing new since → empty pull, same cursor.
    again = sync(client, h, cursor=fresh["cursor"])
    assert again["pull"] == {"children": [], "preferences": [], "attempts": []}
    assert again["cursor"] == fresh["cursor"]


def test_resending_the_same_attempt_creates_no_duplicate(client, db):
    from app.models import Attempt

    h = auth_headers(client)
    cid, aid = uuid.uuid4(), uuid.uuid4()
    sync(client, h, children=[child(cid)])
    for _ in range(3):
        out = sync(client, h, attempts=[attempt(cid, aid)])
        assert out["accepted"]["attempts"] == [str(aid)]
    assert db.query(Attempt).count() == 1


def test_children_and_preferences_are_last_write_wins(client):
    h = auth_headers(client)
    cid = uuid.uuid4()
    t0 = datetime.now(UTC)
    sync(client, h, children=[child(cid, "Ami", t0)], preferences=[prefs(cid, "standard", t0)])
    # An older edit from another device loses.
    sync(
        client,
        h,
        children=[child(cid, "Old", t0 - timedelta(hours=1))],
        preferences=[prefs(cid, "advanced", t0 - timedelta(hours=1))],
    )
    state = sync(client, h)["pull"]
    assert state["children"][0]["nickname"] == "Ami"
    assert state["preferences"][0]["difficulty"] == "standard"
    # A newer one wins.
    sync(client, h, children=[child(cid, "Amira", t0 + timedelta(minutes=1))])
    assert sync(client, h)["pull"]["children"][0]["nickname"] == "Amira"


def test_an_edit_in_the_same_second_as_the_last_sync_is_kept(client):
    h = auth_headers(client)
    cid = uuid.uuid4()
    t0 = datetime.now(UTC).replace(microsecond=0)
    sync(client, h, children=[child(cid, "Ami", t0)])
    sync(client, h, children=[child(cid, "Amira", t0)])
    assert sync(client, h)["pull"]["children"][0]["nickname"] == "Amira"


def test_deletion_propagates_and_cannot_be_undone_by_an_old_device(client):
    h = auth_headers(client)
    cid = uuid.uuid4()
    t0 = datetime.now(UTC)
    sync(client, h, children=[child(cid, updated=t0)])
    sync(client, h, children=[child(cid, updated=t0 + timedelta(minutes=1), deleted=t0)])
    sync(client, h, children=[child(cid, "Back", updated=t0 + timedelta(minutes=2))])
    pulled = sync(client, h)["pull"]["children"][0]
    assert pulled["deleted_at"] is not None
    # Also gone from the normal children list.
    assert client.get("/api/v1/children", headers=h).json() == []


@pytest.mark.parametrize(
    ("override", "reason"),
    [
        ({"activity_id": "nope"}, "unknown_activity"),
        ({"activity_version": 99}, "unknown_version"),
        ({"items_total": 6, "items_independent": 2}, "bad_counts"),  # match has 5 items
        ({"items_total": 2, "items_independent": 3}, "bad_counts"),
        ({"started_at": iso(datetime.now(UTC) + timedelta(hours=1))}, "bad_times"),
        ({"started_at": iso(datetime.now(UTC) - timedelta(days=200))}, "bad_times"),
    ],
)
def test_invalid_attempts_are_rejected_with_a_reason(client, override, reason):
    h = auth_headers(client)
    cid = uuid.uuid4()
    sync(client, h, children=[child(cid)])
    a = attempt(cid, **override)
    if "started_at" in override:
        a["ended_at"] = override["started_at"]
    out = sync(client, h, attempts=[a])
    assert out["rejected"] == [{"entity": "attempt", "id": a["id"], "reason": reason}]
    assert out["accepted"]["attempts"] == []


def test_sequence_attempts_count_steps(client):
    """A routine run records one round per step (up to 4 for washing hands)."""
    h = auth_headers(client)
    cid = uuid.uuid4()
    sync(client, h, children=[child(cid)])
    a = attempt(cid, activity_id="routine_wash_hands", items_total=4, items_independent=4)
    assert sync(client, h, attempts=[a])["rejected"] == []


def test_one_parent_cannot_touch_another_parents_children(client):
    alice = auth_headers(client, "alice@example.com")
    bob = auth_headers(client, "bob@example.com")
    cid = uuid.uuid4()
    sync(client, alice, children=[child(cid)])

    out = sync(client, bob, children=[child(cid, "Mine")], attempts=[attempt(cid)])
    assert {(r["entity"], r["reason"]) for r in out["rejected"]} == {
        ("child", "not_yours"),
        ("attempt", "unknown_child"),
    }
    assert sync(client, bob)["pull"]["children"] == []
    assert sync(client, alice)["pull"]["children"][0]["nickname"] == "Ami"


def test_sync_needs_login(client):
    r = client.post("/api/v1/sync", json={"device_id": DEVICE, "push": {}})
    assert r.status_code == 401


def test_export_and_delete_account(client, db):
    from app.models import Attempt, AuditEvent, Child, Parent

    h = auth_headers(client)
    cid = uuid.uuid4()
    sync(client, h, children=[child(cid)], attempts=[attempt(cid)])

    data = client.get("/api/v1/account/export", headers=h).json()
    assert data["account"]["email"] == "parent@example.com"
    assert "password_hash" not in data["account"]
    assert len(data["children"]) == 1
    assert len(data["attempts"]) == 1
    assert len(data["consents"]) == 1

    wrong = client.request("DELETE", "/api/v1/account", headers=h, json={"password": "nope"})
    assert wrong.status_code == 403

    r = client.request("DELETE", "/api/v1/account", headers=h, json={"password": PASSWORD})
    assert r.status_code == 204
    db.expire_all()
    assert db.query(Parent).count() == 0
    assert db.query(Child).count() == 0
    assert db.query(Attempt).count() == 0
    assert db.query(AuditEvent).filter_by(action="account_deleted").count() == 1
    # The old token no longer works, and the email can register again.
    assert client.get("/api/v1/children", headers=h).status_code == 401
