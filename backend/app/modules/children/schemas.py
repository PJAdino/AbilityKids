import uuid
from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

AVATARS = ("lion", "elephant", "giraffe", "zebra", "monkey", "hippo", "turtle", "parrot")

AgeRange = Literal["2-3", "3-4", "4-5"]
Avatar = Literal["lion", "elephant", "giraffe", "zebra", "monkey", "hippo", "turtle", "parrot"]
Nickname = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=30)]

Instructions = Literal["audio", "visual", "both"]
SoundEffects = Literal["normal", "reduced", "muted"]
Animations = Literal["normal", "reduced", "off"]
Difficulty = Literal["supported", "standard", "advanced"]
Feedback = Literal["audio", "visual", "both"]
Interaction = Literal["tap", "drag"]
ChoiceCount = Literal[2, 3, 4]


class ChildCreate(BaseModel):
    id: uuid.UUID | None = None  # the app generates IDs so records can be made offline
    nickname: Nickname
    age_range: AgeRange
    avatar_id: Avatar


class ChildUpdate(BaseModel):
    nickname: Nickname | None = None
    age_range: AgeRange | None = None
    avatar_id: Avatar | None = None


class ChildOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    nickname: str
    age_range: str
    avatar_id: str
    language: str
    created_at: datetime
    updated_at: datetime


class PreferencesOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    instructions: Instructions
    sound_effects: SoundEffects
    animations: Animations
    difficulty: Difficulty
    choice_count: ChoiceCount | None = Field(
        description="null = use the difficulty's default number of choices"
    )
    feedback: Feedback
    interaction: Interaction
    auto_adapt: bool
    updated_at: datetime


class PreferencesPatch(BaseModel):
    instructions: Instructions | None = None
    sound_effects: SoundEffects | None = None
    animations: Animations | None = None
    difficulty: Difficulty | None = None
    choice_count: ChoiceCount | None = None
    feedback: Feedback | None = None
    interaction: Interaction | None = None
    auto_adapt: bool | None = None


def default_preferences(age_range: str) -> dict:
    """Defaults from docs/01-technical-design.md §6.1."""
    return {
        "instructions": "both",
        "sound_effects": "normal",
        "animations": "normal",
        "difficulty": "supported" if age_range == "2-3" else "standard",
        "choice_count": None,
        "feedback": "both",
        "interaction": "tap",
        "auto_adapt": True,
    }
