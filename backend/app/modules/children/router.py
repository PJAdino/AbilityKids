import uuid

from fastapi import APIRouter, Depends, Response
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.audit import audit
from app.core.config import Settings, get_settings
from app.core.db import get_db, next_seq
from app.core.deps import current_parent
from app.core.errors import AppError
from app.core.security import now
from app.models import Child, ChildPreferences, Parent
from app.modules.children.schemas import (
    ChildCreate,
    ChildOut,
    ChildUpdate,
    PreferencesOut,
    PreferencesPatch,
    default_preferences,
)

router = APIRouter(prefix="/children", tags=["children"])


def owned_child(db: Session, parent: Parent, child_id: uuid.UUID) -> Child:
    child = db.get(Child, child_id)
    # Same error for "doesn't exist" and "belongs to someone else".
    if child is None or child.parent_id != parent.id or child.deleted_at is not None:
        raise AppError(404, "child_not_found", "Child profile not found.")
    return child


@router.get("", response_model=list[ChildOut])
def list_children(parent: Parent = Depends(current_parent), db: Session = Depends(get_db)):
    return db.scalars(
        select(Child)
        .where(Child.parent_id == parent.id, Child.deleted_at.is_(None))
        .order_by(Child.created_at)
    ).all()


@router.post("", status_code=201, response_model=ChildOut)
def create_child(
    body: ChildCreate,
    parent: Parent = Depends(current_parent),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    count = db.scalar(
        select(func.count())
        .select_from(Child)
        .where(Child.parent_id == parent.id, Child.deleted_at.is_(None))
    )
    if count >= settings.max_children_per_parent:
        raise AppError(400, "too_many_children", "This account has the maximum number of profiles.")
    child_id = body.id or uuid.uuid4()
    if db.get(Child, child_id) is not None:
        raise AppError(409, "child_exists", "A profile with this id already exists.")

    ts = now()
    child = Child(
        id=child_id,
        parent_id=parent.id,
        nickname=body.nickname,
        age_range=body.age_range,
        avatar_id=body.avatar_id,
        updated_at=ts,
    )
    db.add(child)
    db.flush()
    db.add(
        ChildPreferences(child_id=child.id, updated_at=ts, **default_preferences(body.age_range))
    )
    db.commit()
    return child


@router.get("/{child_id}", response_model=ChildOut)
def get_child(
    child_id: uuid.UUID, parent: Parent = Depends(current_parent), db: Session = Depends(get_db)
):
    return owned_child(db, parent, child_id)


@router.patch("/{child_id}", response_model=ChildOut)
def update_child(
    child_id: uuid.UUID,
    body: ChildUpdate,
    parent: Parent = Depends(current_parent),
    db: Session = Depends(get_db),
):
    child = owned_child(db, parent, child_id)
    changes = body.model_dump(exclude_unset=True, exclude_none=True)
    for key, value in changes.items():
        setattr(child, key, value)
    if changes:
        child.updated_at = now()
        child.server_seq = next_seq(db)
    db.commit()
    return child


@router.delete("/{child_id}", status_code=204)
def delete_child(
    child_id: uuid.UUID, parent: Parent = Depends(current_parent), db: Session = Depends(get_db)
):
    child = owned_child(db, parent, child_id)
    # Soft delete now (so other devices learn about it via sync); purged within 30 days.
    child.deleted_at = now()
    child.updated_at = child.deleted_at
    child.server_seq = next_seq(db)
    audit(db, parent.id, "child_deleted", child.id)
    db.commit()
    return Response(status_code=204)


@router.get("/{child_id}/preferences", response_model=PreferencesOut)
def get_preferences(
    child_id: uuid.UUID, parent: Parent = Depends(current_parent), db: Session = Depends(get_db)
):
    owned_child(db, parent, child_id)
    return db.get(ChildPreferences, child_id)


@router.patch("/{child_id}/preferences", response_model=PreferencesOut)
def update_preferences(
    child_id: uuid.UUID,
    body: PreferencesPatch,
    parent: Parent = Depends(current_parent),
    db: Session = Depends(get_db),
):
    owned_child(db, parent, child_id)
    prefs = db.get(ChildPreferences, child_id)
    # exclude_unset (not exclude_none): an explicit null choice_count means "use the default".
    changes = body.model_dump(exclude_unset=True)
    for key, value in changes.items():
        if value is None and key != "choice_count":
            raise AppError(422, "validation_error", f"{key} cannot be null.")
        setattr(prefs, key, value)
    if changes:
        prefs.updated_at = now()
        prefs.server_seq = next_seq(db)
    db.commit()
    return prefs
