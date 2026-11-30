import hashlib
import hmac
import secrets
import uuid
from datetime import UTC, datetime, timedelta

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

from app.core.config import get_settings

_hasher = PasswordHasher()
# Used to spend the same time on unknown emails as on wrong passwords.
_DUMMY_HASH = _hasher.hash("not-a-real-password-just-timing")


def now() -> datetime:
    return datetime.now(UTC)


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password_hash: str | None, password: str) -> bool:
    try:
        return _hasher.verify(password_hash or _DUMMY_HASH, password) and password_hash is not None
    except (VerificationError, InvalidHashError):
        return False


def hash_token(token: str) -> str:
    """Keyed hash for refresh tokens and email codes stored at rest."""
    key = get_settings().jwt_secret.encode()
    return hmac.new(key, token.encode(), hashlib.sha256).hexdigest()


def tokens_equal(a: str, b: str) -> bool:
    return hmac.compare_digest(a, b)


def new_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def new_email_code() -> str:
    return f"{secrets.randbelow(10**6):06d}"


def create_access_token(parent_id: uuid.UUID) -> tuple[str, int]:
    settings = get_settings()
    issued = now()
    ttl = settings.access_token_minutes * 60
    payload = {
        "sub": str(parent_id),
        "type": "access",
        "iat": issued,
        "exp": issued + timedelta(seconds=ttl),
    }
    return jwt.encode(payload, settings.jwt_secret, algorithm="HS256"), ttl


def decode_access_token(token: str) -> uuid.UUID | None:
    try:
        payload = jwt.decode(token, get_settings().jwt_secret, algorithms=["HS256"])
        if payload.get("type") != "access":
            return None
        return uuid.UUID(payload["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        return None
