from sqlalchemy import select

from app.models import AuditEvent, Consent, Parent
from tests.conftest import NOTICE, PASSWORD, last_code, login_tokens, register

API = "/api/v1/auth"


def test_health(client):
    r = client.get("/api/v1/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_register_requires_consent(client):
    body = {
        "email": "p@example.com",
        "password": PASSWORD,
        "confirms_adult_and_guardian": False,
        "consent_notice_version": NOTICE,
    }
    r = client.post(f"{API}/register", json=body)
    assert r.status_code == 400
    assert r.json()["error"]["code"] == "consent_required"

    body |= {"confirms_adult_and_guardian": True, "consent_notice_version": "1999-01-01"}
    r = client.post(f"{API}/register", json=body)
    assert r.json()["error"]["code"] == "consent_required"


def test_register_records_consent_and_hashes_password(client, db):
    register(client, "P@Example.com")
    parent = db.scalar(select(Parent).where(Parent.email == "p@example.com"))
    assert parent is not None
    assert PASSWORD not in parent.password_hash
    consent = db.scalar(select(Consent).where(Consent.parent_id == parent.id))
    assert consent.notice_version == NOTICE
    actions = db.scalars(select(AuditEvent.action).where(AuditEvent.parent_id == parent.id)).all()
    assert "consent_given" in actions


def test_duplicate_email(client):
    register(client, "p@example.com")
    r = client.post(
        f"{API}/register",
        json={
            "email": "p@example.com",
            "password": PASSWORD,
            "confirms_adult_and_guardian": True,
            "consent_notice_version": NOTICE,
        },
    )
    assert r.status_code == 409


def test_validation_errors_do_not_echo_input(client):
    r = client.post(
        f"{API}/register",
        json={
            "email": "p@example.com",
            "password": "short-pw",
            "confirms_adult_and_guardian": True,
            "consent_notice_version": NOTICE,
        },
    )
    assert r.status_code == 422
    assert "short-pw" not in r.text


def test_login_requires_verified_email(client):
    register(client, "p@example.com")
    r = client.post(
        f"{API}/login",
        json={"email": "p@example.com", "password": PASSWORD, "device_id": "device-123"},
    )
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "email_not_verified"


def test_wrong_code_then_lockout(client):
    register(client, "p@example.com")
    good = last_code("p@example.com")
    bad = "000000" if good != "000000" else "111111"
    for _ in range(5):
        r = client.post(f"{API}/verify-email", json={"email": "p@example.com", "code": bad})
        assert r.status_code == 400
    # Even the right code is refused after too many wrong tries; a new code is needed.
    r = client.post(f"{API}/verify-email", json={"email": "p@example.com", "code": good})
    assert r.status_code == 400
    client.post(f"{API}/resend-verification", json={"email": "p@example.com"})
    r = client.post(
        f"{API}/verify-email",
        json={"email": "p@example.com", "code": last_code("p@example.com")},
    )
    assert r.status_code == 200


def test_login_wrong_password(client):
    login_tokens(client, "p@example.com")
    r = client.post(
        f"{API}/login",
        json={"email": "p@example.com", "password": "wrong-password-x", "device_id": "device-123"},
    )
    assert r.status_code == 401
    r2 = client.post(
        f"{API}/login",
        json={"email": "nobody@example.com", "password": PASSWORD, "device_id": "device-123"},
    )
    # Unknown email and wrong password look identical.
    assert r2.status_code == 401
    assert r.json() == r2.json()


def test_refresh_rotates_and_detects_reuse(client):
    tokens = login_tokens(client)
    r = client.post(f"{API}/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert r.status_code == 200
    new = r.json()
    assert new["refresh_token"] != tokens["refresh_token"]

    # Re-using the old token revokes the whole family, including the new one.
    r = client.post(f"{API}/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert r.status_code == 401
    r = client.post(f"{API}/refresh", json={"refresh_token": new["refresh_token"]})
    assert r.status_code == 401


def test_logout_revokes_refresh(client):
    tokens = login_tokens(client)
    assert (
        client.post(f"{API}/logout", json={"refresh_token": tokens["refresh_token"]}).status_code
        == 204
    )
    r = client.post(f"{API}/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert r.status_code == 401


def test_protected_route_needs_token(client):
    assert client.get("/api/v1/children").status_code == 401
    r = client.get("/api/v1/children", headers={"Authorization": "Bearer nonsense"})
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "unauthorized"
