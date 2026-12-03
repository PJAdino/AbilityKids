<div align="center">

<img src="content/media/images/animals/elephant.png" width="110" alt="Tembo the elephant">

# AbilityKids

**Playful learning for young children (2–5) who learn differently. Works without internet.**

An offline Android app of short, picture-based games — matching, daily routines and a talk board — that adapt to each child's needs, with a simple progress view for parents.

**[⬇ Download for Android](https://github.com/PJAdino/AbilityKids/releases/latest/download/AbilityKids.apk)** · **[Website](https://abilitykids.github.io/)** · No account needed: tap *Try without an account*

![Flutter](https://img.shields.io/badge/app-Flutter-02569B) ![FastAPI](https://img.shields.io/badge/API-FastAPI-009688) ![PostgreSQL](https://img.shields.io/badge/db-PostgreSQL-336791) ![Offline-first](https://img.shields.io/badge/offline-first-2E9E6A) ![Status](https://img.shields.io/badge/status-test%20build-FFC94D)

<img src="docs/images/welcome.png" width="200" alt="Welcome screen">&nbsp;
<img src="docs/images/world.png" width="200" alt="The world map">&nbsp;
<img src="docs/images/feelings.png" width="200" alt="How do they feel? matching game">&nbsp;
<img src="docs/images/talk-board.png" width="200" alt="Talk board">

</div>

> **Test data only.** This is a test build. Real children's data must not be collected until the pre-pilot steps in [docs/03-data-protection.md](docs/03-data-protection.md) §3 are complete.

---

## Contents

- [Why AbilityKids](#why-abilitykids)
- [What's in the game](#whats-in-the-game)
- [How it works](#how-it-works)
- [Try it on a phone](#try-it-on-a-phone)
- [Run the server](#run-the-server)
- [Run and build the app](#run-and-build-the-app)
- [Add or change activities](#add-or-change-activities)
- [Tests](#tests)
- [Project layout](#project-layout)
- [Status and roadmap](#status-and-roadmap)
- [Privacy](#privacy)
- [Docs](#docs)
- [Credits](#credits)

---

## Why AbilityKids

Many young children who are autistic, speech-delayed or developmentally delayed get little or no therapy in their early years, especially outside big cities, where specialists are few and sessions are expensive. Most learning and communication apps assume an iPad, a steady internet connection and a subscription.

AbilityKids is built for the phone families already have:

- **Works offline.** Everything a child does runs on the phone. The internet is only needed to create an account and back up progress.
- **Built on established practices** for young children who learn differently: picture-based activities, visual routines, step-by-step help that fades, and a picture talk board.
- **Adapts to each child:** how instructions are given, how much sound and movement there is, how many choices are shown, and how much help is offered.
- **Tells parents what happened** in plain words, and suggests things to try at home. It is not an assessment and doesn't label children.

It's a practice and communication tool, not therapy and not a diagnosis.

---

## What's in the game

<table>
<tr>
<td width="25%"><img src="docs/images/counting.png" alt="Count the mangoes"></td>
<td width="25%"><img src="docs/images/daily-life-town.png" alt="Daily Life Town routines"></td>
<td width="25%"><img src="docs/images/new-sticker.png" alt="A new sticker earned"></td>
<td width="25%"><img src="docs/images/parent-progress.png" alt="Parent progress view"></td>
</tr>
<tr>
<td align="center">Count the mangoes</td>
<td align="center">Daily routines</td>
<td align="center">Stars and stickers</td>
<td align="center">Progress for parents</td>
</tr>
</table>

The child taps their animal, picks a place on the map, and plays short activities of 3–5 rounds.

| Place | Activities |
|---|---|
| 🦁 **Animal Village** | Find the animal, Farm animals (goat, cow, donkey, camel…), More wild animals |
| 🛖 **Daily Life Town** | Six routines (washing hands, brushing teeth, getting dressed, mealtime, bedtime, using the toilet), How do they feel?, Things at home |
| 🌱 **Number Garden** | Count the mangoes (1–5), Colours, Shapes |
| 💬 **Talk board** | 11 picture tiles (water, food, help, toilet, tired, hurt, hug, more, all done…). Tap one and it speaks. Never scored, never recorded |

**Three kinds of activity:**

- **Match:** find the right picture. Rounds move from picture → word → voice only.
- **Sequence:** put a routine in order. The app shows the routine first ("watch me first"), then the child rebuilds it.
- **Talk board:** picture communication, always one tap away.

**Help that fades.** A wrong tap never shows a red cross or plays a buzzer. Each question has a help ladder: *try again → hint (the answer glows and is spoken) → fewer choices → a hand shows the answer.* The next question starts with no help again.

**For each child, a grown-up can set:** instructions (audio, pictures or both), sound effects (normal, quiet, off), animation (normal, calm, off), number of choices (2–4), tap or drag, difficulty, and automatic help on/off. The app also follows the phone's "reduce motion" setting.

**Rewards and breaks.** A star for every finished activity and a sticker the first time. After 5 activities or 15 minutes, Tembo the elephant suggests a break; carrying on needs a grown-up.

**Grown-ups area**, behind a parental gate (hold for 2 seconds, then answer a sum): children's profiles, settings with a live preview, progress (activities in plain words, skills practised, help used, ideas for home), backup status, and deleting the account and all data.

**Test mode.** "Try without an account" on the welcome screen lets anyone play straight away. Progress stays on the phone; signing up later backs it all up.

---

## How it works

```mermaid
flowchart LR
    subgraph Phone["Phone: Flutter app (works offline)"]
        UI[Child and parent screens] --> ENG[Activity engine]
        ENG --> DB[(SQLite: all play saved here)]
        CONTENT[Bundled activities + pictures + voice] --> ENG
    end
    DB <-->|backup and restore when online| API[FastAPI]
    UI -->|sign up / log in| API
    API --> PG[(PostgreSQL)]
    SRC[content/ JSON files] -->|bundled into the app| CONTENT
    SRC -->|loaded by the server| API
```

| Part | Tech | Folder |
|---|---|---|
| App | Flutter (Android first), Riverpod, go_router, drift (SQLite), dio, just_audio | `app/` |
| API | FastAPI, SQLAlchemy 2, Alembic, PostgreSQL 16, argon2, JWT | `backend/` |
| Content | JSON activities + pictures + voice clips, with a validator | `content/`, `tools/` |
| Dev stack | Docker Compose: Postgres, API, Mailpit (catches emails) | `docker-compose.yml` |
| CI | GitHub Actions: content validation, backend tests, app analyze + tests | `.github/workflows/` |

**Key ideas**

- **The phone is the source of truth for play.** The server is a backup and lets a second phone see the same children.
- **Every record gets its ID on the phone**, and play records are append-only, so sending the same thing twice is harmless and nothing is lost offline.
- **Activities are data, not code.** The engine knows three formats; each activity is a JSON file.
- **Stars and stickers are calculated from play records**, never stored separately, so they can't disagree.

The full design is in [docs/01-technical-design.md](docs/01-technical-design.md).

---

## Try it on a phone

The quickest way to see it: install a test APK on an Android phone (Android 7 or newer).

1. Get `app-release.apk` (see [Build a release APK](#build-a-release-apk), or ask the team for the latest build).
2. Open it on the phone and allow **Install unknown apps** for the app you opened it from. If Play Protect warns about an unknown app, tap **More details → Install anyway**.
3. Open AbilityKids and tap **Try without an account**.

Test mode works fully offline. Signing up needs a server the phone can reach (see below).

---

## Run the server

You need **Docker Desktop**.

```powershell
docker compose up -d --build
```

This starts three containers:

| Service | URL | What |
|---|---|---|
| `api` | http://localhost:8080/api/docs | The API, with interactive docs (dev only) |
| `mailpit` | http://localhost:8025 | Catches verification emails, so sign-up codes show up here |
| `db` | `localhost:5432` | PostgreSQL (user/password `abilitykids`) |

Database migrations and the activity catalogue load automatically on start. Set `API_PORT` to use a port other than 8080.

```powershell
docker compose logs -f api     # watch the API
docker compose down            # stop (data is kept)
docker compose down -v         # stop and delete the database
```

**After changing activities**, rebuild the API so the server knows about them: `docker compose up -d --build`. Otherwise backups of play in new activities wait until it does.

**Running the API without Docker:** copy `backend/.env.example` to `backend/.env`, start just the database with `docker compose up -d db`, then:

```powershell
cd backend
python -m venv .venv
.venv\Scripts\pip install -r requirements-dev.txt
.venv\Scripts\alembic upgrade head
.venv\Scripts\python -m app.modules.activities.seed     # load the activity catalogue from content/
.venv\Scripts\uvicorn app.main:app --reload --port 8080
```

---

## Run and build the app

You need the **Flutter SDK** (stable; built with 3.50) and **Android Studio** (for the Android SDK and its JDK 21; newer Java versions don't work with the Android build). Check with `flutter doctor`.

```powershell
python tools/sync_content.py      # copy content/ into the app (do this after any content change)
cd app
flutter pub get
flutter run                       # on a connected phone or emulator
```

After changing database tables in `app/lib/data/db/`, regenerate the code: `dart run build_runner build --delete-conflicting-outputs`.

### Which server the app talks to

The server address is built into the app with `--dart-define=API_BASE_URL=...`:

| Where the app runs | `API_BASE_URL` | Notes |
|---|---|---|
| Android emulator | *(default)* `http://10.0.2.2:8080` | 10.0.2.2 is the PC, seen from the emulator |
| Phone on a USB cable | `http://127.0.0.1:8080` | Then run `adb reverse tcp:8080 tcp:8080` so the phone's port 8080 reaches the PC |
| Any phone, anywhere | `https://your-server-address` | A public tunnel or a deployed server |

Plain `http://` is allowed in development builds only.

### Build a release APK

```powershell
python tools/sync_content.py
cd app
flutter build apk --release --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

The APK is at `app/build/app/outputs/flutter-apk/app-release.apk`. It runs on any Android phone (all processor types in one file). Install it over USB with:

```powershell
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Notes:

- **Test on phones with release builds.** Some budget phones show a black screen with debug builds.
- Without `android/key.properties`, release builds are signed with the debug key. That's fine for testing; a build signed with a different key can't install over it (uninstall first).
- Screens without a phone: `$env:SCREENSHOTS=1; flutter test test/screenshots_test.dart --update-goldens` writes PNGs to `app/test/screenshots/`.

---

## Add or change activities

Activities are JSON files in `content/activities/`; no app code needed.

1. Copy a similar activity and give it a new `id`. The format is described in [docs/01 §6.5](docs/01-technical-design.md) and `content/schema/activity.schema.json`.
2. Add pictures under `content/media/images/` (square PNG, transparent background, at least 256 px).
3. List the voice clips needed, then record them or generate placeholders:

   ```powershell
   python tools/audio_script.py content
   python tools/generate_voice.py content --piper path\to\piper.exe --model path\to\en_GB-cori-high.onnx
   ```

   A real recording saved at the same path replaces a generated clip. Piper is at https://github.com/rhasspy/piper/releases.
4. Add a sticker in `content/rewards.json` and an idea for home in `content/suggestions.json`.
5. Check everything, then copy it into the app:

   ```powershell
   python tools/validate_content.py content
   python tools/sync_content.py
   ```

6. Rebuild the app and the API.

Content rules: plain short phrases, one idea per step, familiar objects and places, nothing that needs reading to play, and every picture and clip credited in [content/media/CREDITS.md](content/media/CREDITS.md).

---

## Tests

```powershell
# App
cd app
flutter analyze
flutter test

# Backend (needs the database: docker compose up -d db)
cd backend
.venv\Scripts\pytest -q
.venv\Scripts\ruff check . ; .venv\Scripts\ruff format --check .

# Content
python tools/validate_content.py content
```

The app tests include full play-throughs of every activity at every difficulty and a two-phone backup test against a fake server. Backend tests use the `abilitykids_test` database created by `backend/docker/initdb/`; if your database volume is older than that script, run `docker compose down -v` once.

CI runs all three on every pull request.

---

## Project layout

```
AbilityKids/
├── app/                 Flutter app
│   ├── lib/core/          theme, router, audio, config
│   ├── lib/data/          SQLite database, content loader, accounts, sync
│   ├── lib/features/      activity engine and screens, child mode, grown-ups area
│   ├── lib/shared/        buttons, pictures, animations, Tembo
│   └── test/              unit, widget and screenshot tests
├── backend/             FastAPI service, Alembic migrations, tests
├── content/             activities (JSON), pictures, voice clips, rewards, schema
├── tools/               validate, sync and generate content
├── docs/                design, build plan, data protection, images
└── docker-compose.yml   local server stack
```

---

## Status and roadmap

**Now:** a working test build. 15 activities, accounts with consent, multiple children, per-child settings, progress view, backup across phones, test mode.

**Next**

- [ ] Public server address for testers, real verification emails, signed release builds and a release pipeline
- [ ] Review of all activities and wording by a speech therapist, OT or early-childhood educator
- [ ] Real voice recordings, then Kiswahili
- [ ] A small supervised pilot (after the data protection steps below)

---

## Privacy

AbilityKids is designed around Kenya's Data Protection Act and the ODPC's guidance on children's data:

- For each child: a **nickname, an age range and an animal picture**. No real names, birthdays, photos, diagnoses or location.
- **Talk board taps are never stored.**
- No ads, no analytics, no trackers.
- Parents give recorded consent and verify their email, and can delete a child or the whole account at any time.

Details and the steps still needed before real families use it: [docs/03-data-protection.md](docs/03-data-protection.md).

---

## Docs

- [Technical design](docs/01-technical-design.md): screens, database, API, activity engine, sync
- [Build plan](docs/02-build-plan.md): milestones, CI/CD, acceptance checklist
- [Kenya data protection findings](docs/03-data-protection.md)

Work happens on a milestone branch, CI must pass, then it's merged to `main`.

---

## Credits

- Pictures: [Fluent Emoji](https://github.com/microsoft/fluentui-emoji) by Microsoft (MIT)
- Placeholder voice: [Piper](https://github.com/rhasspy/piper) TTS, voice `en_GB-cori-high`
- Font: Baloo 2 by Ek Type (SIL Open Font License)
- Sound effects: generated by `tools/generate_sfx.py`

Full details in [content/media/CREDITS.md](content/media/CREDITS.md).
