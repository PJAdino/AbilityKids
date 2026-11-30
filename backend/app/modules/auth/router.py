import uuid
from datetime import timedelta

from fastapi import APIRouter, Depends, Request, Response
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.core.audit import audit
from app.core.config import Settings, get_settings
from app.core.db import get_db
from app.core.email import send_verification_code
from app.core.errors import AppError
from app.core.ratelimit import limiter
from app.core.security import (
    create_access_token,
    hash_password,
    hash_token,
    new_email_code,
    new_refresh_token,
    now,
    tokens_equal,
    verify_password,
)
from app.models import Consent, EmailCode, Parent, RefreshToken
from app.modules.auth.schemas import (
    LoginIn,
    ParentOut,
    RefreshIn,
    RegisterIn,
    RegisterOut,
    ResendIn,
    TokensOut,
    VerifyEmailIn,
)

router = APIRouter(prefix="/auth", tags=["auth"])


def _client_ip(request: Request) -> str:
    return request.client.host if request.client else "unknown"


def _issue_email_code(db: Session, parent: Parent, settings: Settings) -> str:
    # Invalidate any earlier unused codes so only the newest one works.
    db.execute(
        update(EmailCode)
        .where(EmailCode.parent_id == parent.id, EmailCode.used_at.is_(None))
        .values(used_at=now())
    )
    code = new_email_code()
    db.add(
        EmailCode(
            parent_id=parent.id,
            purpose="verify",
            code_hash=hash_token(code),
            expires_at=now() + timedelta(minutes=settings.email_code_minutes),
        )
    )
    return code


def _issue_tokens(
    db: Session, parent: Parent, device_id: str, family_id: uuid.UUID, settings: Settings
) -> TokensOut:
    refresh = new_refresh_token()
    db.add(
        RefreshToken(
            parent_id=parent.id,
            family_id=family_id,
            token_hash=hash_token(refresh),
            device_id=device_id,
            expires_at=now() + timedelta(days=settings.refresh_token_days),
        )
    )
    access, ttl = create_access_token(parent.id)
    return TokensOut(
        access_token=access,
        refresh_token=refresh,
        expires_in=ttl,
        parent=ParentOut(id=parent.id, email=parent.email, email_verified=True),
    )


@router.post("/register", status_code=201, response_model=RegisterOut)
def register(
    body: RegisterIn,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    limiter.hit(f"register:{_client_ip(request)}", limit=10, window_seconds=3600)
    if (
        not body.confirms_adult_and_guardian
        or body.consent_notice_version != settings.consent_notice_version
    ):
        raise AppError(
            400,
            "consent_required",
            "Please read the privacy notice and confirm you are the child's parent or guardian.",
        )
    email = body.email.lower()
    if db.scalar(select(Parent.id).where(Parent.email == email)):
        raise AppError(409, "email_taken", "An account with this email already exists.")

    parent = Parent(email=email, password_hash=hash_password(body.password))
    db.add(parent)
    db.flush()
    db.add(Consent(parent_id=parent.id, notice_version=body.consent_notice_version))
    audit(db, parent.id, "consent_given", body.consent_notice_version)
    code = _issue_email_code(db, parent, settings)
    db.commit()
    send_verification_code(email, code)
    return RegisterOut(parent_id=parent.id)


@router.post("/verify-email")
def verify_email(
    body: VerifyEmailIn,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    email = body.email.lower()
    limiter.hit(f"verify:{email}", limit=10, window_seconds=600)
    invalid = AppError(400, "invalid_code", "That code didn't work. Check it or ask for a new one.")

    parent = db.scalar(select(Parent).where(Parent.email == email, Parent.deleted_at.is_(None)))
    if parent is None:
        raise invalid
    if parent.email_verified_at is not None:
        return {"email_verified": True}
    ec = db.scalar(
        select(EmailCode)
        .where(EmailCode.parent_id == parent.id, EmailCode.used_at.is_(None))
        .order_by(EmailCode.created_at.desc())
        .limit(1)
    )
    if ec is None or ec.expires_at < now() or ec.attempts >= settings.email_code_max_attempts:
        raise invalid
    if not tokens_equal(ec.code_hash, hash_token(body.code)):
        ec.attempts += 1
        db.commit()
        raise invalid

    ec.used_at = now()
    parent.email_verified_at = now()
    audit(db, parent.id, "email_verified")
    db.commit()
    return {"email_verified": True}


@router.post("/resend-verification", status_code=202)
def resend_verification(
    body: ResendIn,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    email = body.email.lower()
    limiter.hit(f"resend:{email}", limit=3, window_seconds=600)
    parent = db.scalar(select(Parent).where(Parent.email == email, Parent.deleted_at.is_(None)))
    # Same response whether or not the account exists, so emails can't be probed.
    if parent is not None and parent.email_verified_at is None:
        code = _issue_email_code(db, parent, settings)
        db.commit()
        send_verification_code(email, code)
    return {"email_verification": "sent_if_account_exists"}


@router.post("/login", response_model=TokensOut)
def login(
    body: LoginIn,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    email = body.email.lower()
    limiter.hit(f"login:{email}", limit=10, window_seconds=600)
    limiter.hit(f"login-ip:{_client_ip(request)}", limit=50, window_seconds=600)

    parent = db.scalar(select(Parent).where(Parent.email == email, Parent.deleted_at.is_(None)))
    if not verify_password(parent.password_hash if parent else None, body.password):
        raise AppError(401, "invalid_credentials", "Email or password is incorrect.")
    assert parent is not None  # noqa: S101 - narrowed by verify_password
    if parent.email_verified_at is None:
        raise AppError(403, "email_not_verified", "Please verify your email first.")

    tokens = _issue_tokens(db, parent, body.device_id, uuid.uuid4(), settings)
    audit(db, parent.id, "login")
    db.commit()
    return tokens


@router.post("/refresh", response_model=TokensOut)
def refresh(
    body: RefreshIn,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    rt = db.scalar(
        select(RefreshToken).where(RefreshToken.token_hash == hash_token(body.refresh_token))
    )
    if rt is None:
        raise AppError(401, "invalid_token", "Please log in again.")
    if rt.revoked_at is not None:
        # A used token came back: assume theft and end every session in this family.
        db.execute(
            update(RefreshToken)
            .where(RefreshToken.family_id == rt.family_id, RefreshToken.revoked_at.is_(None))
            .values(revoked_at=now())
        )
        audit(db, rt.parent_id, "refresh_token_reuse")
        db.commit()
        raise AppError(401, "invalid_token", "Please log in again.")
    parent = db.get(Parent, rt.parent_id)
    if rt.expires_at < now() or parent is None or parent.deleted_at is not None:
        raise AppError(401, "invalid_token", "Please log in again.")

    rt.revoked_at = now()
    tokens = _issue_tokens(db, parent, rt.device_id, rt.family_id, settings)
    db.commit()
    return tokens


@router.post("/logout", status_code=204)
def logout(body: RefreshIn, db: Session = Depends(get_db)):
    rt = db.scalar(
        select(RefreshToken).where(RefreshToken.token_hash == hash_token(body.refresh_token))
    )
    if rt is not None:
        db.execute(
            update(RefreshToken)
            .where(RefreshToken.family_id == rt.family_id, RefreshToken.revoked_at.is_(None))
            .values(revoked_at=now())
        )
        db.commit()
    return Response(status_code=204)
