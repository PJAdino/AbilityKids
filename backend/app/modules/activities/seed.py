"""Load content/activities/*.json into the activities catalogue.

Run on every API start (docker-entrypoint.sh). Content is validated separately by
tools/validate_content.py; this only reads the fields the server needs to validate attempts.
"""

import json
import logging
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Activity

log = logging.getLogger("abilitykids.seed")


def _item_count(doc: dict) -> int:
    """Most rounds one run can have (the upper bound for an attempt's items_total)."""
    if doc["type"] == "choice_board":
        return len(doc.get("tiles", []))
    if doc["type"] == "sequence":
        # Each step placed is a round; the app plays one routine per run.
        return max((len(item.get("steps", [])) for item in doc.get("items", [])), default=0)
    return len(doc.get("items", []))


def seed_activities(db: Session, content_dir: Path) -> int:
    files = sorted((content_dir / "activities").glob("*.json"))
    seen: set[str] = set()
    for path in files:
        doc = json.loads(path.read_text(encoding="utf-8"))
        seen.add(doc["id"])
        db.merge(
            Activity(
                id=doc["id"],
                version=doc["version"],
                type=doc["type"],
                environment=doc["environment"],
                skill_area=doc["skill_area"],
                title=doc["title"],
                sticker_id=doc.get("sticker_id"),
                suggestion_id=doc.get("suggestion_id"),
                item_count=_item_count(doc),
                active=True,
            )
        )
    # Removed content stays in the table (old attempts reference it) but is hidden.
    for activity in db.scalars(select(Activity).where(Activity.id.not_in(seen))):
        activity.active = False
    db.commit()
    return len(files)


if __name__ == "__main__":
    from app.core.config import get_settings
    from app.core.db import SessionLocal

    logging.basicConfig(level=logging.INFO)
    content = Path(get_settings().content_dir)
    with SessionLocal() as session:
        n = seed_activities(session, content)
    log.info("Seeded %d activities from %s", n, content)
