import uuid

from sqlalchemy.orm import Session

from app.models import AuditEvent


def audit(
    db: Session, parent_id: uuid.UUID | None, action: str, subject_id: object | None = None
) -> None:
    db.add(
        AuditEvent(
            parent_id=parent_id,
            action=action,
            subject_id=str(subject_id) if subject_id is not None else None,
        )
    )
