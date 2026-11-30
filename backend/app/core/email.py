import logging
import smtplib
from email.message import EmailMessage

from app.core.config import get_settings

log = logging.getLogger("abilitykids.email")

# Used by tests (EMAIL_BACKEND=memory) to read the codes that would have been emailed.
outbox: list[EmailMessage] = []


def send_email(to: str, subject: str, body: str) -> None:
    settings = get_settings()
    msg = EmailMessage()
    msg["From"] = settings.smtp_from
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(body)

    if settings.email_backend == "memory":
        outbox.append(msg)
    elif settings.email_backend == "console":
        if settings.is_prod:
            raise RuntimeError("console email backend is not allowed in prod")
        log.warning("DEV EMAIL to=%s subject=%s\n%s", to, subject, body)
    else:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as smtp:
            if settings.smtp_starttls:
                smtp.starttls()
            if settings.smtp_user:
                smtp.login(settings.smtp_user, settings.smtp_password or "")
            smtp.send_message(msg)


def send_verification_code(to: str, code: str) -> None:
    send_email(
        to,
        "Your AbilityKids verification code",
        f"Your AbilityKids verification code is {code}.\n\n"
        "It expires in 10 minutes. If you didn't create an AbilityKids account, "
        "you can ignore this email.",
    )
