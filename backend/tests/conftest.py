"""Tests run against a real PostgreSQL database (docker compose `db`, or the CI service).

The schema is built by running the Alembic migrations, so migrations are tested too.
"""

import os
import re
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1]
REPO = BACKEND.parent

os.environ.setdefault(
    "DATABASE_URL", "postgresql+psycopg://abilitykids:abilitykids@localhost:5432/abilitykids_test"
)
os.environ.setdefault("JWT_SECRET", "test-secret-test-secret-test-secret-123")
os.environ["ENVIRONMENT"] = "test"
os.environ["EMAIL_BACKEND"] = "memory"
os.environ["CONTENT_DIR"] = str(REPO / "content")

import pytest  # noqa: E402
from alembic import command  # noqa: E402
from alembic.config import Config  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import text  # noqa: E402

from app.core import email as email_module  # noqa: E402
from app.core.db import SessionLocal, engine  # noqa: E402
from app.core.ratelimit import limiter  # noqa: E402
from app.main import app  # noqa: E402
from app.models import Base  # noqa: E402

PASSWORD = "correct-horse-battery"
NOTICE = "2026-12-01"


@pytest.fixture(scope="session", autouse=True)
def _schema():
    with engine.begin() as conn:
        conn.execute(text("DROP SCHEMA public CASCADE; CREATE SCHEMA public;"))
    cfg = Config(str(BACKEND / "alembic.ini"))
    with engine.begin() as conn:
        cfg.attributes["connection"] = conn
        command.upgrade(cfg, "head")
    yield


@pytest.fixture(autouse=True)
def _clean():
    tables = ", ".join(t.name for t in Base.metadata.sorted_tables)
    with engine.begin() as conn:
        conn.execute(text(f"TRUNCATE {tables} CASCADE"))
    email_module.outbox.clear()
    limiter.reset()
    yield


@pytest.fixture
def client() -> TestClient:
    return TestClient(app)


@pytest.fixture
def db():
    with SessionLocal() as session:
        yield session


def last_code(to: str) -> str:
    for msg in reversed(email_module.outbox):
        if msg["To"] == to:
            return re.search(r"\b(\d{6})\b", msg.get_content()).group(1)
    raise AssertionError(f"no email sent to {to}")


def register(client: TestClient, email: str) -> None:
    r = client.post(
        "/api/v1/auth/register",
        json={
            "email": email,
            "password": PASSWORD,
            "confirms_adult_and_guardian": True,
            "consent_notice_version": NOTICE,
        },
    )
    assert r.status_code == 201, r.text


def login_tokens(client: TestClient, email: str = "parent@example.com") -> dict:
    """Register, verify and log in; returns the token response."""
    register(client, email)
    r = client.post("/api/v1/auth/verify-email", json={"email": email, "code": last_code(email)})
    assert r.status_code == 200, r.text
    r = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": PASSWORD, "device_id": "test-device-1"},
    )
    assert r.status_code == 200, r.text
    return r.json()


def auth_headers(client: TestClient, email: str = "parent@example.com") -> dict:
    return {"Authorization": f"Bearer {login_tokens(client, email)['access_token']}"}
