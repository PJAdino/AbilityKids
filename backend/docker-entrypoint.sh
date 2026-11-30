#!/bin/sh
# Apply migrations and refresh the activity catalogue, then start the API.
set -eu

alembic upgrade head
python -m app.modules.activities.seed

exec "$@"
