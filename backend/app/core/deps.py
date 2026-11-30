from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.core.errors import AppError
from app.core.security import decode_access_token
from app.models import Parent

_bearer = HTTPBearer(auto_error=False)


def current_parent(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> Parent:
    parent_id = decode_access_token(creds.credentials) if creds else None
    parent = db.get(Parent, parent_id) if parent_id else None
    if parent is None or parent.deleted_at is not None or parent.email_verified_at is None:
        raise AppError(401, "unauthorized", "Please log in again.")
    return parent
