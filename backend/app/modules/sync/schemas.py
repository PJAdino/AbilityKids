"""Sync protocol (docs/01-technical-design.md §8.2)."""

import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.modules.children.schemas import (
    AgeRange,
    Animations,
    Avatar,
    ChoiceCount,
    Difficulty,
    Feedback,
    Instructions,
    Interaction,
    Nickname,
    SoundEffects,
)

MAX_BATCH = 200


class ChildSync(BaseModel):
    id: uuid.UUID
    nickname: Nickname
    age_range: AgeRange
    avatar_id: Avatar
    updated_at: datetime
    deleted_at: datetime | None = None


class PreferencesSync(BaseModel):
    child_id: uuid.UUID
    instructions: Instructions
    sound_effects: SoundEffects
    animations: Animations
    difficulty: Difficulty
    choice_count: ChoiceCount | None = None
    feedback: Feedback
    interaction: Interaction
    auto_adapt: bool
    updated_at: datetime


class SessionSync(BaseModel):
    id: uuid.UUID
    child_id: uuid.UUID
    started_at: datetime
    ended_at: datetime | None = None


class AttemptSync(BaseModel):
    id: uuid.UUID
    child_id: uuid.UUID
    session_id: uuid.UUID | None = None
    activity_id: str = Field(max_length=64)
    activity_version: int = Field(ge=1)
    difficulty: Difficulty
    started_at: datetime
    ended_at: datetime
    outcome: Literal["completed", "not_completed"]
    assistance: Literal["independent", "retry", "hint", "demonstration", "none"]
    items_total: int = Field(ge=0, le=100)
    items_independent: int = Field(ge=0, le=100)
    choices_reduced: bool = False


class Push(BaseModel):
    children: list[ChildSync] = Field(default_factory=list, max_length=MAX_BATCH)
    preferences: list[PreferencesSync] = Field(default_factory=list, max_length=MAX_BATCH)
    sessions: list[SessionSync] = Field(default_factory=list, max_length=MAX_BATCH)
    attempts: list[AttemptSync] = Field(default_factory=list, max_length=MAX_BATCH)


class SyncIn(BaseModel):
    device_id: str = Field(min_length=8, max_length=64)
    cursor: int | None = Field(default=None, ge=0)
    push: Push = Field(default_factory=Push)


class Accepted(BaseModel):
    children: list[uuid.UUID] = []
    preferences: list[uuid.UUID] = []  # child ids
    sessions: list[uuid.UUID] = []
    attempts: list[uuid.UUID] = []


class Rejected(BaseModel):
    entity: Literal["child", "preferences", "session", "attempt"]
    id: uuid.UUID
    reason: str


class Pull(BaseModel):
    children: list[ChildSync] = []
    preferences: list[PreferencesSync] = []
    attempts: list[AttemptSync] = []


class SyncOut(BaseModel):
    cursor: int
    accepted: Accepted
    rejected: list[Rejected]
    pull: Pull
    has_more: bool
