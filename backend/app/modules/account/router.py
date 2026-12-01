"""Account rights (docs/03-data-protection.md): export everything, or delete everything."""

from fastapi import APIRouter, Depends, Response
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.audit import audit
from app.core.db import get_db
from app.core.deps import current_parent
from app.core.errors import AppError
from app.core.security import verify_password
from app.models import Attempt, Child, ChildPreferences, Consent, Parent, PlaySession

router = APIRouter(prefix="/account", tags=["account"])


class DeleteIn(BaseModel):
    # Re-entering the password guards against a phone left unlocked.
    password: str = Field(max_length=128)


def _row(obj, *exclude: str) -> dict:
    return {
        c.key: getattr(obj, c.key)
        for c in obj.__table__.columns
        if c.key not in {"server_seq", "parent_id", "password_hash", *exclude}
    }


@router.get("/export")
def export(parent: Parent = Depends(current_parent), db: Session = Depends(get_db)):
    """Everything held about this account and its children, as JSON."""
    children = db.scalars(select(Child).where(Child.parent_id == parent.id)).all()
    ids = [c.id for c in children]
    audit(db, parent.id, "account_exported")
    db.commit()
    return {
        "account": _row(parent),
        "consents": [
            _row(c) for c in db.scalars(select(Consent).where(Consent.parent_id == parent.id))
        ],
        "children": [_row(c) for c in children],
        "preferences": [
            _row(p)
            for p in db.scalars(select(ChildPreferences).where(ChildPreferences.child_id.in_(ids)))
        ],
        "sessions": [
            _row(s) for s in db.scalars(select(PlaySession).where(PlaySession.child_id.in_(ids)))
        ],
        "attempts": [
            _row(a, "received_at")
            for a in db.scalars(
                select(Attempt).where(Attempt.child_id.in_(ids)).order_by(Attempt.started_at)
            )
        ],
    }


@router.delete("", status_code=204)
def delete_account(
    body: DeleteIn, parent: Parent = Depends(current_parent), db: Session = Depends(get_db)
):
    """Withdraws consent and deletes the parent, children and all play records.

    The database cascades from the parent row; only an audit entry (ids and the
    action name, no child content) remains.
    """
    if not verify_password(parent.password_hash, body.password):
        raise AppError(403, "invalid_credentials", "Password is incorrect.")
    parent_id = parent.id
    db.delete(parent)
    audit(db, parent_id, "account_deleted")
    db.commit()
    return Response(status_code=204)
