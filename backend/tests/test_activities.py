from pathlib import Path

from app.core.config import get_settings
from app.modules.activities.seed import seed_activities
from tests.conftest import auth_headers


def test_seed_and_list_activities(client, db):
    n = seed_activities(db, Path(get_settings().content_dir))
    assert n >= 3
    r = client.get("/api/v1/activities", headers=auth_headers(client))
    assert r.status_code == 200
    by_id = {a["id"]: a for a in r.json()}
    assert by_id["animal_find_01"]["type"] == "match"
    assert by_id["routine_wash_hands"]["type"] == "sequence"
    assert by_id["talk_board_basic"]["item_count"] == 5


def test_seed_is_idempotent(db):
    content = Path(get_settings().content_dir)
    first = seed_activities(db, content)
    assert seed_activities(db, content) == first
