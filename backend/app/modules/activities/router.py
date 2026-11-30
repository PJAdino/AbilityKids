from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.core.deps import current_parent
from app.models import Activity, Parent

router = APIRouter(prefix="/activities", tags=["activities"])


class ActivityOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    version: int
    type: str
    environment: str
    skill_area: str
    title: str
    sticker_id: str | None
    suggestion_id: str | None
    item_count: int


@router.get("", response_model=list[ActivityOut])
def list_activities(_: Parent = Depends(current_parent), db: Session = Depends(get_db)):
    return db.scalars(select(Activity).where(Activity.active).order_by(Activity.id)).all()
