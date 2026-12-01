# AbilityKids

An offline-first, gamified learning app for young children (ages 2–5). Its activities adapt to different learning, communication and sensory needs.

| Part | Tech | Folder |
|------|------|--------|
| App | Flutter (Android first) | `app/` |
| API | FastAPI + PostgreSQL, Docker | `backend/` |
| Content | JSON + media, validated | `content/`, `tools/` |
| CI/CD | GitHub Actions | `.github/workflows/` |

> **Test data only.** Real children's data must not be collected until the pre-pilot steps in [docs/03-data-protection.md](docs/03-data-protection.md) §3 are complete.

## Docs

- [Technical design](docs/01-technical-design.md)
- [5-day build plan, milestones, Docker & CI/CD](docs/02-build-plan.md)
- [Kenya data protection findings](docs/03-data-protection.md)

## Run the backend (Docker)

```powershell
docker compose up --build
```

| URL | What |
|-----|------|
| http://localhost:8080/api/docs | Interactive API docs (dev only) |
| http://localhost:8025 | Mailpit: catches the verification emails |

The API host port defaults to 8080. Set `API_PORT` to change it. Migrations and the activity catalogue are applied automatically on start.

## Backend tests

```powershell
docker compose up -d db
cd backend
python -m venv .venv
.venv\Scripts\pip install -r requirements-dev.txt
.venv\Scripts\pytest -q
.venv\Scripts\ruff check . ; .venv\Scripts\ruff format --check .
```

Tests use the `abilitykids_test` database created by `backend/docker/initdb/`. If your Postgres volume existed before that script was added, run `docker compose down -v` once.

## Content

```powershell
python tools/validate_content.py content          # schema + references + media check
python tools/audio_script.py content              # list of voice clips to record
python tools/sync_content.py                      # copy content into the app (run before flutter run/build)
python tools/generate_sfx.py                      # rebuild the app's sound effects (pure Python)
```

Voice clips are generated placeholders until real recordings exist (see [content/media/CREDITS.md](content/media/CREDITS.md)). To generate missing clips, download [Piper](https://github.com/rhasspy/piper/releases) and the `en_GB-cori-high` voice, then:

```powershell
python tools/generate_voice.py content --piper path\to\piper.exe --model path\to\en_GB-cori-high.onnx
```

A real recording saved at the same path replaces a generated clip.

## Run the app

```powershell
python tools/sync_content.py
cd app
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # only after changing database tables
flutter run
```

Screen renders without a phone: `$env:SCREENSHOTS=1; flutter test test/screenshots_test.dart --update-goldens` writes PNGs to `app/test/screenshots/`.

**OneDrive:** if the repo lives in a OneDrive folder, OneDrive locks Android build files and builds fail with "Unable to delete directory". Keep `app/build` outside OneDrive with a junction (once):

```powershell
cmd /c "rmdir /s /q app\build & mklink /J app\build %LOCALAPPDATA%\AbilityKids\app-build"
```

## Milestones

Work happens on a milestone branch (`m1-foundations`, …), CI must be green, then it's merged to `main` and tagged `v0.N.0`. See the build plan.
