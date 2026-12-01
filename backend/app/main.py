from fastapi import APIRouter, Depends, FastAPI
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.db import get_db
from app.core.errors import install_error_handlers
from app.modules.account.router import router as account_router
from app.modules.activities.router import router as activities_router
from app.modules.auth.router import router as auth_router
from app.modules.children.router import router as children_router
from app.modules.sync.router import router as sync_router

API_PREFIX = "/api/v1"


def create_app() -> FastAPI:
    settings = get_settings()
    # Interactive API docs only outside production.
    app = FastAPI(
        title="AbilityKids API",
        version="0.1.0",
        docs_url=None if settings.is_prod else "/api/docs",
        redoc_url=None,
        openapi_url=None if settings.is_prod else "/api/openapi.json",
    )
    install_error_handlers(app)

    api = APIRouter(prefix=API_PREFIX)

    @api.get("/health", tags=["health"])
    def health(db: Session = Depends(get_db)):
        db.execute(text("SELECT 1"))
        return {"status": "ok"}

    api.include_router(auth_router)
    api.include_router(children_router)
    api.include_router(activities_router)
    api.include_router(sync_router)
    api.include_router(account_router)
    app.include_router(api)
    return app


app = create_app()
