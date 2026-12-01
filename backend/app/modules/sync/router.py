"""POST /sync: push local changes, pull server changes (docs/01 §8).

- Every record has a client-generated UUID, so pushes are idempotent.
- Sessions and attempts are append-only (insert-or-ignore; a session's end can move later).
- Children and preferences are last-write-wins on updated_at.
- Pull uses the global change sequence (server_seq), not timestamps.
"""

import uuid
from datetime import UTC, datetime, timedelta

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.db import get_db, next_seq
from app.core.deps import current_parent
from app.core.security import now
from app.models import Activity, Attempt, Child, ChildPreferences, Parent, PlaySession
from app.modules.children.schemas import default_preferences
from app.modules.sync.schemas import (
    Accepted,
    AttemptSync,
    ChildSync,
    PreferencesSync,
    Pull,
    Rejected,
    SyncIn,
    SyncOut,
)

router = APIRouter(prefix="/sync", tags=["sync"])

PULL_LIMIT = 500
MAX_FUTURE = timedelta(minutes=10)
MAX_AGE = timedelta(days=180)


def _utc(dt: datetime | None) -> datetime | None:
    """Treat timestamps without a zone as UTC (the app sends UTC)."""
    if dt is None:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=UTC)


def _newer(incoming: datetime, current: datetime) -> bool:
    # Ties go to the incoming write: devices store times to the second, so an
    # edit right after a sync can carry the same timestamp and must not be lost.
    return _utc(incoming) >= _utc(current)


@router.post("", response_model=SyncOut)
def sync(
    body: SyncIn,
    parent: Parent = Depends(current_parent),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    accepted = Accepted()
    rejected: list[Rejected] = []
    push = body.push

    # Children this parent owns, including ones created by this push.
    owned: dict[uuid.UUID, Child] = {
        c.id: c for c in db.scalars(select(Child).where(Child.parent_id == parent.id))
    }

    # 1. Children: last write wins.
    active = sum(1 for c in owned.values() if c.deleted_at is None)
    for c in push.children:
        existing = db.get(Child, c.id)
        if existing is not None and existing.parent_id != parent.id:
            rejected.append(Rejected(entity="child", id=c.id, reason="not_yours"))
            continue
        if existing is None:
            if c.deleted_at is None and active >= settings.max_children_per_parent:
                rejected.append(Rejected(entity="child", id=c.id, reason="too_many_children"))
                continue
            child = Child(
                id=c.id,
                parent_id=parent.id,
                nickname=c.nickname,
                age_range=c.age_range,
                avatar_id=c.avatar_id,
                updated_at=_utc(c.updated_at),
                deleted_at=_utc(c.deleted_at),
                server_seq=next_seq(db),
            )
            db.add(child)
            # Preferences normally arrive in the same push; defaults until they do.
            db.add(
                ChildPreferences(
                    child_id=c.id,
                    updated_at=datetime(2000, 1, 1, tzinfo=UTC),
                    server_seq=next_seq(db),
                    **default_preferences(c.age_range),
                )
            )
            db.flush()
            owned[c.id] = child
            active += c.deleted_at is None
        elif _newer(c.updated_at, existing.updated_at) or (
            c.deleted_at is not None and existing.deleted_at is None
        ):
            # A deletion always applies, whatever the clocks say.
            if existing.deleted_at is None and c.deleted_at is not None:
                active -= 1
            existing.nickname = c.nickname
            existing.age_range = c.age_range
            existing.avatar_id = c.avatar_id
            existing.updated_at = _utc(c.updated_at)
            # A deletion is final: an older device can't bring a profile back.
            existing.deleted_at = existing.deleted_at or _utc(c.deleted_at)
            existing.server_seq = next_seq(db)
        accepted.children.append(c.id)

    # 2. Preferences: last write wins, only for this parent's children.
    for p in push.preferences:
        if p.child_id not in owned:
            rejected.append(Rejected(entity="preferences", id=p.child_id, reason="unknown_child"))
            continue
        row = db.get(ChildPreferences, p.child_id)
        values = p.model_dump(exclude={"child_id", "updated_at"})
        if row is None:
            db.add(
                ChildPreferences(
                    child_id=p.child_id,
                    updated_at=_utc(p.updated_at),
                    server_seq=next_seq(db),
                    **values,
                )
            )
        elif _newer(p.updated_at, row.updated_at):
            for k, v in values.items():
                setattr(row, k, v)
            row.updated_at = _utc(p.updated_at)
            row.server_seq = next_seq(db)
        accepted.preferences.append(p.child_id)
    db.flush()

    # 3. Sessions: insert-or-ignore; the end time may only move later.
    for s in push.sessions:
        if s.child_id not in owned:
            rejected.append(Rejected(entity="session", id=s.id, reason="unknown_child"))
            continue
        row = db.get(PlaySession, s.id)
        if row is None:
            db.add(
                PlaySession(
                    id=s.id,
                    child_id=s.child_id,
                    started_at=_utc(s.started_at),
                    ended_at=_utc(s.ended_at),
                    server_seq=next_seq(db),
                )
            )
        elif row.child_id != s.child_id:
            rejected.append(Rejected(entity="session", id=s.id, reason="conflict"))
            continue
        elif s.ended_at and (row.ended_at is None or _newer(s.ended_at, row.ended_at)):
            row.ended_at = _utc(s.ended_at)
            row.server_seq = next_seq(db)
        accepted.sessions.append(s.id)
    db.flush()

    # 4. Attempts: validated, then insert-or-ignore.
    activities = {a.id: a for a in db.scalars(select(Activity))}
    for a in push.attempts:
        reason = _attempt_problem(a, owned, activities)
        if reason:
            rejected.append(Rejected(entity="attempt", id=a.id, reason=reason))
            continue
        existing = db.get(Attempt, a.id)
        if existing is not None:
            if existing.child_id != a.child_id:
                rejected.append(Rejected(entity="attempt", id=a.id, reason="conflict"))
                continue
        else:
            session_ok = a.session_id is not None and (
                (sess := db.get(PlaySession, a.session_id)) is not None
                and sess.child_id == a.child_id
            )
            db.add(
                Attempt(
                    **a.model_dump(exclude={"session_id", "started_at", "ended_at"}),
                    session_id=a.session_id if session_ok else None,
                    started_at=_utc(a.started_at),
                    ended_at=_utc(a.ended_at),
                    server_seq=next_seq(db),
                )
            )
        accepted.attempts.append(a.id)
    db.commit()

    pull, cursor, has_more = _pull(db, parent, body.cursor or 0, accepted)
    return SyncOut(
        cursor=cursor, accepted=accepted, rejected=rejected, pull=pull, has_more=has_more
    )


def _attempt_problem(
    a: AttemptSync, owned: dict[uuid.UUID, Child], activities: dict[str, Activity]
) -> str | None:
    """Server-side validation (design §8.2). Returns a reason, or None if fine."""
    if a.child_id not in owned:
        return "unknown_child"
    activity = activities.get(a.activity_id)
    if activity is None:
        return "unknown_activity"
    if a.activity_version > activity.version:
        return "unknown_version"
    started, ended = _utc(a.started_at), _utc(a.ended_at)
    if ended < started:
        return "bad_times"
    t = now()
    if started > t + MAX_FUTURE or started < t - MAX_AGE:
        return "bad_times"
    if not (a.items_independent <= a.items_total <= activity.item_count):
        return "bad_counts"
    return None


def _pull(db: Session, parent: Parent, cursor: int, accepted: Accepted) -> tuple[Pull, int, bool]:
    """Changes after `cursor` for this parent's children, oldest first.

    Rows this push just wrote are skipped (the device already has them), but the
    cursor still moves past them.
    """
    child_ids = select(Child.id).where(Child.parent_id == parent.id)
    attempts = db.scalars(
        select(Attempt)
        .where(Attempt.child_id.in_(child_ids), Attempt.server_seq > cursor)
        .order_by(Attempt.server_seq)
        .limit(PULL_LIMIT)
    ).all()
    has_more = len(attempts) == PULL_LIMIT
    # When attempts fill a page, the page ends at the last attempt's sequence;
    # the rest comes on the next call.
    bound = attempts[-1].server_seq if has_more else None

    # Children are few (max 10 per parent) and attempts need their child to
    # exist on the device, so every changed child is always included.
    children = db.scalars(
        select(Child)
        .where(Child.parent_id == parent.id, Child.server_seq > cursor)
        .order_by(Child.server_seq)
    ).all()
    prefs_q = select(ChildPreferences).where(
        ChildPreferences.child_id.in_(child_ids), ChildPreferences.server_seq > cursor
    )
    if bound is not None:
        prefs_q = prefs_q.where(ChildPreferences.server_seq <= bound)
    prefs = db.scalars(prefs_q.order_by(ChildPreferences.server_seq)).all()

    # A child re-sent on a later page is harmless (last write wins).
    new_cursor = (
        bound
        if bound is not None
        else max([cursor, *(r.server_seq for r in (*attempts, *children, *prefs))])
    )
    pushed_children = set(accepted.children)
    pushed_prefs = set(accepted.preferences)
    pushed_attempts = set(accepted.attempts)
    pull = Pull(
        children=[
            ChildSync.model_validate(c, from_attributes=True)
            for c in children
            if c.id not in pushed_children
        ],
        preferences=[
            PreferencesSync.model_validate(p, from_attributes=True)
            for p in prefs
            if p.child_id not in pushed_prefs
        ],
        attempts=[
            AttemptSync.model_validate(a, from_attributes=True)
            for a in attempts
            if a.id not in pushed_attempts
        ],
    )
    return pull, new_cursor, has_more
