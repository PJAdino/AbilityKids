import uuid

from pydantic import BaseModel, EmailStr, Field


class RegisterIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=10, max_length=128)
    confirms_adult_and_guardian: bool
    consent_notice_version: str = Field(max_length=32)


class RegisterOut(BaseModel):
    parent_id: uuid.UUID
    email_verification: str = "sent"


class VerifyEmailIn(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^\d{6}$")


class ResendIn(BaseModel):
    email: EmailStr


class LoginIn(BaseModel):
    email: EmailStr
    password: str = Field(max_length=128)
    device_id: str = Field(min_length=8, max_length=64)


class RefreshIn(BaseModel):
    refresh_token: str = Field(max_length=128)


class ParentOut(BaseModel):
    id: uuid.UUID
    email: str
    email_verified: bool


class TokensOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"  # noqa: S105 - OAuth token type label, not a secret
    expires_in: int
    parent: ParentOut
