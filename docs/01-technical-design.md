# AbilityKids — Technical Design Document

Status: **Draft v0.1 — planning, no code yet** · Date: 2026-11-30
Companion docs: [02-build-plan.md](02-build-plan.md) · [03-data-protection.md](03-data-protection.md)

This turns the MVP product spec into an engineering blueprint. Where the spec left a choice open, the decision is recorded in §1 so we don't relitigate it while building.

---

## 1. Decisions log

| # | Decision | Notes |
|---|----------|-------|
| D1 | **Offline-first, with a real backend from day one** | The child experience never needs the network. Parent registration needs it once. |
| D2 | **Rewards are derived, never submitted** | Device and server both compute stars/stickers from the same attempt records with the same rules. Nothing to "validate" or conflict on (§7). |
| D3 | **Client-generated UUIDs for every record** | Makes sync idempotent: re-sending the same attempt is a no-op. |
| D4 | **Choice board is outside scoring and rewards** | No right/wrong, no stars, and selections are **not recorded** (privacy — what a child asks for is personal). |
| D5 | **Assistance level is a defined, ordered enum** | `independent < retry < hint < demonstration`, plus `not_completed` (§6.3). |
| D6 | **Tap is the default interaction for ages 2–5** | Drag is an opt-in preference. Sequencing uses tap-to-place with per-step checking. |
| D7 | **English only; recorded human voice** | Audio files referenced from content JSON. Missing audio degrades to visual-only, never crashes. |
| D8 | **Content = JSON files in the repo + a validation script** | Bundled into the app as assets; the same files seed the backend's activity catalogue. |
| D9 | **Parent dashboard is computed on-device from SQLite** | Works offline. The server holds the backed-up copy for restore and second devices. |
| D10 | **No diagnosis fields, nickname only, age range only** | Required by data-minimisation guidance (see 03-data-protection.md). |
| D11 | **No Flutter Web dashboard, no garden decorating in this build** | Sticker book is the progression mechanic. Both can come later. |
| D12 | **Android first; iOS only if a Mac is available** | Flutter keeps iOS possible, but building/signing iOS requires macOS + Xcode. |

---

## 2. System overview

```mermaid
flowchart TB
    subgraph Device["Flutter app (Android / iOS)"]
        UI_C[Child UI] --> ENG[Activity engine]
        UI_P[Parent UI] --> REPO
        ENG --> ADAPT[Adaptation rules]
        ENG --> REPO[Repositories]
        REPO --> DB[(SQLite via drift)]
        ASSETS[Bundled content JSON + media] --> ENG
        SYNC[Sync service] --> DB
    end
    SYNC <-->|HTTPS /api/v1/sync| API[FastAPI]
    UI_P -->|register / login| API
    API --> PG[(PostgreSQL)]
    CONTENT[content/ JSON] -->|seed script| PG
    CONTENT -->|bundled at build| ASSETS
```

### Repository layout

```
AbilityKids/
├── app/                     Flutter application
├── backend/                 FastAPI service
│   ├── app/
│   │   ├── main.py
│   │   ├── core/            config, security (JWT, hashing), db session
│   │   ├── modules/
│   │   │   ├── auth/        register, verify, login, refresh, consent
│   │   │   ├── children/    profiles + preferences
│   │   │   ├── activities/  catalogue (read-only, seeded from content/)
│   │   │   ├── progress/    attempts, sessions, rewards derivation
│   │   │   └── sync/        push/pull protocol
│   │   └── models/          SQLAlchemy models
│   ├── alembic/             migrations
│   └── tests/
├── content/
│   ├── activities/*.json
│   ├── rewards.json
│   ├── suggestions.json
│   ├── media/images/…  media/audio/en/…
│   └── schema/activity.schema.json
├── tools/
│   ├── validate_content.py  schema + referenced-file checks
│   └── audio_script.py      emits the list of clips to record
├── docs/
├── .github/workflows/       ci.yml, release.yml
├── backend/Dockerfile
├── docker-compose.yml       dev: postgres + api + mailpit
└── docker-compose.prod.yml  prod: postgres + api (GHCR image) + caddy
```

Packaging, milestones and CI/CD: see [02-build-plan.md](02-build-plan.md).

---

## 3. Screens and navigation

### 3.1 Parent area (behind a parental gate once set up)

| Screen | Purpose | Online? |
|--------|---------|---------|
| Welcome | App intro, "Get started" / "I have an account" | – |
| Privacy notice & consent | Plain-language notice; parent confirms they are 18+ and the child's parent/guardian; explicit checkbox | Online |
| Register | Email + password | Online |
| Verify email | 6-digit code sent to email | Online |
| Log in | Email + password | Online (first time per device) |
| Children list | Profiles, add child, "Start playing" per child | Offline OK |
| Child profile edit | Nickname, age range (2–3 / 3–4 / 4–5), avatar from a fixed set | Offline OK |
| Preferences | Settings from §6.1, with a live preview | Offline OK |
| Child dashboard | Recent activity, skills practised, assistance trend, stickers, suggestions | Offline OK |
| Account & privacy | Sync now, export data, delete a child, delete account / withdraw consent, log out | Delete/export need online |

### 3.2 Child area

| Screen | Purpose |
|--------|---------|
| Who's playing? | Big avatar tiles (skipped when there is one child) |
| World | Three large environment buttons: Animal Village, Number Garden, Daily Life Town + Sticker Book + Talk Board |
| Environment | 2–4 large activity tiles with picture + audio label |
| Activity | Rendered by the engine (§6) |
| Reward | Star animation (respecting animation pref) + sticker if newly earned |
| Sticker book | Grid of earned / not-yet-earned (silhouette) stickers |
| Talk board | Choice board (§6.4) — always reachable from World |
| "All done for now" | Natural stopping point after 5 activities or 15 minutes (whichever first), with an offline-play suggestion for the parent |

### 3.3 Parental gate

Exiting the child area or opening the parent area: **press and hold the corner button for 2 s**, then answer a simple multiplication (e.g. "7 × 3") on a number pad. Prevents toddlers wandering into settings; no password needed offline.

```mermaid
flowchart LR
    W[Welcome] --> CN[Consent] --> R[Register] --> V[Verify] --> CL[Children list]
    L[Log in] --> CL
    CL --> PE[Profile edit] --> PR[Preferences]
    CL --> D[Dashboard]
    CL -->|Start playing| WHO[Who's playing?] --> WORLD[World]
    WORLD --> ENV[Environment] --> ACT[Activity] --> RW[Reward] --> ENV
    WORLD --> SB[Sticker book]
    WORLD --> TB[Talk board]
    WORLD -->|parental gate| CL
```

### 3.4 Child-UI rules (ages 2–5)

- Touch targets **≥ 96 dp** in child screens (well above the 48 dp adult guideline); ≥ 24 dp spacing between targets.
- No text required to operate anything; every tile has a picture and optional audio label.
- No timers, no countdowns, no failure screens, no red X / buzzer.
- Landscape and portrait both supported; layout scales from a 5" phone to a 10" tablet using a single responsive grid.
- Back navigation in child mode only via on-screen "home" button; Android system back is captured (never exits the app from a child screen).
- Respect the OS "reduce motion" setting in addition to the in-app preference.

---

## 4. Flutter app design

### 4.1 Packages

| Need | Package |
|------|---------|
| Navigation | `go_router` |
| State | `flutter_riverpod` |
| Local DB | `drift` (+ `sqlite3_flutter_libs`) |
| HTTP | `dio` |
| Token storage | `flutter_secure_storage` |
| Audio | `just_audio` |
| IDs | `uuid` |
| Connectivity | `connectivity_plus` |

No game engine (Flame/Unity). Standard widgets, `AnimatedContainer`/`AnimationController`, `GestureDetector`.

### 4.2 Module structure

```
app/lib/
├── main.dart
├── core/        theme, router, api client, secure storage, connectivity
├── data/
│   ├── db/      drift tables + DAOs
│   ├── content/ ContentRepository (loads + parses bundled JSON)
│   └── sync/    SyncService
├── features/
│   ├── auth/            consent, register, verify, login
│   ├── profiles/        children list, edit, preferences
│   ├── dashboard/
│   ├── child_shell/     who's playing, world, environment, sticker book, stopping point
│   ├── parental_gate/
│   └── engine/
│       ├── activity_controller.dart   state machine (§6.2)
│       ├── adaptation.dart            escalation ladder (pure functions)
│       ├── presentation_config.dart   prefs → concrete render config
│       ├── renderers/match_view.dart
│       ├── renderers/sequence_view.dart
│       ├── renderers/choice_board_view.dart
│       └── feedback/                  audio + visual feedback widgets
└── shared/      big tile, avatar, star burst, audio button
```

`adaptation.dart` and `presentation_config.dart` are **pure Dart with no Flutter imports** so they're unit-tested directly.

### 4.3 Local database (drift / SQLite)

Mirrors the server tables in §5 that the device needs, plus sync bookkeeping:

| Table | Key fields | Sync |
|-------|-----------|------|
| `parent_session` | parent_id, email, access/refresh stored in secure storage (not SQLite) | – |
| `children` | id, nickname, age_range, avatar_id, updated_at, deleted_at, `dirty` | push + pull |
| `child_preferences` | child_id, …settings…, updated_at, `dirty` | push + pull |
| `sessions` | id, child_id, started_at, ended_at, `dirty` | push |
| `attempts` | id, child_id, activity_id, …(§5), `dirty` | push + pull |
| `sync_state` | last_cursor, last_success_at | – |

Stars and stickers are **not stored**; they're computed from `attempts` (§7).

---

## 5. Backend design

### 5.1 Stack

FastAPI · SQLAlchemy 2.0 · Alembic · Pydantic v2 · psycopg 3 · PostgreSQL 16 · `argon2-cffi` (password hashing) · `PyJWT` · pytest + httpx. Local Postgres via Docker Compose.

### 5.2 Database schema

```mermaid
erDiagram
    PARENT ||--o{ CONSENT : gives
    PARENT ||--o{ REFRESH_TOKEN : holds
    PARENT ||--o{ CHILD : manages
    CHILD ||--|| CHILD_PREFERENCES : has
    CHILD ||--o{ SESSION : plays
    CHILD ||--o{ ATTEMPT : records
    SESSION ||--o{ ATTEMPT : contains
    ACTIVITY ||--o{ ATTEMPT : receives
    PARENT ||--o{ AUDIT_EVENT : triggers
```

| Table | Columns (type) | Constraints / notes |
|-------|---------------|---------------------|
| `parents` | id uuid, email citext, password_hash text, email_verified_at timestamptz null, created_at, updated_at, deleted_at null | unique(email) |
| `email_codes` | id, parent_id, code_hash, purpose (`verify`/`reset`), expires_at, used_at | 10-min expiry, 5 tries |
| `consents` | id, parent_id, notice_version text, consented_at, withdrawn_at null | Proves consent per notice version |
| `refresh_tokens` | id, parent_id, token_hash, device_id, expires_at, revoked_at | Rotated on every refresh |
| `children` | id uuid (client), parent_id, nickname varchar(30), age_range enum(`2-3`,`3-4`,`4-5`), avatar_id text, language text default `en`, created_at, updated_at, deleted_at, server_seq bigint | index(parent_id); server_seq from a global sequence |
| `child_preferences` | child_id pk/fk, instructions enum, sound_effects enum, animations enum, difficulty enum, choice_count smallint null, feedback enum, interaction enum, auto_adapt bool, updated_at, server_seq | |
| `activities` | id text, version int, environment, skill_area, type, title, sticker_id, suggestion_id, item_count int, active bool | pk(id); seeded from content/ |
| `sessions` | id uuid (client), child_id, started_at, ended_at null, server_seq | |
| `attempts` | id uuid (client), child_id, session_id null, activity_id, activity_version, difficulty, started_at, ended_at, outcome enum(`completed`,`not_completed`), assistance enum, items_total, items_independent, choices_reduced bool, received_at, server_seq | pk(id) → idempotent; index(child_id, started_at) |
| `audit_events` | id, parent_id, action (`consent_given`, `consent_withdrawn`, `child_deleted`, `export`, `account_deleted`, `login`), at | No child content in audit rows |

Not stored anywhere: real names, date of birth, diagnosis, photos, location, choice-board selections, device advertising IDs.

### 5.3 API (all under `/api/v1`)

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| POST | `/auth/register` | – | Create parent + consent record, send verify code |
| POST | `/auth/verify-email` | – | Confirm 6-digit code |
| POST | `/auth/login` | – | Returns access (15 min) + refresh (30 days) tokens |
| POST | `/auth/refresh` | refresh | Rotate tokens |
| POST | `/auth/logout` | access | Revoke refresh token |
| GET | `/children` | access | List profiles |
| POST | `/children` | access | Create (client supplies id) |
| PATCH | `/children/{id}` | access | Edit profile |
| DELETE | `/children/{id}` | access | Soft delete → purge within 30 days |
| PATCH | `/children/{id}/preferences` | access | Update preferences |
| GET | `/children/{id}/progress` | access | Attempts summary + derived rewards |
| GET | `/activities` | access | Catalogue (id, version, type, env) |
| POST | `/sync` | access | Push local changes, pull server changes (§8) |
| GET | `/account/export` | access | JSON export of all parent + child data |
| DELETE | `/account` | access | Withdraw consent + delete everything |
| GET | `/health` | – | Liveness |

Errors use one shape: `{"error": {"code": "email_taken", "message": "…"}}`.

**Register**

```http
POST /api/v1/auth/register
{
  "email": "parent@example.com",
  "password": "••••••••••",
  "confirms_adult_and_guardian": true,
  "consent_notice_version": "2026-12-01"
}
→ 201 {"parent_id": "…", "email_verification": "sent"}
```

Rejected with `consent_required` if the checkbox is false or the notice version is not current. Password ≥ 10 chars. Login and verify are rate-limited per IP and per email.

**Login**

```http
POST /api/v1/auth/login
{"email": "parent@example.com", "password": "••••••••••", "device_id": "c0f1…"}
→ 200 {"access_token": "…", "refresh_token": "…", "expires_in": 900, "parent": {"id": "…", "email_verified": true}}
```

**Sync** — see §8.

---

## 6. Activity engine

### 6.1 Preferences → presentation

| Preference | Values | Default |
|-----------|--------|---------|
| `instructions` | `audio` · `visual` · `both` | `both` |
| `sound_effects` | `normal` · `reduced` · `muted` | `normal` |
| `animations` | `normal` · `reduced` · `off` | `normal` |
| `difficulty` | `supported` · `standard` · `advanced` | `supported` for age 2–3, else `standard` |
| `choice_count` | `null` (use difficulty) · 2 · 3 · 4 | `null` |
| `feedback` | `audio` · `visual` · `both` | `both` |
| `interaction` | `tap` · `drag` | `tap` |
| `auto_adapt` | on / off | on |

Difficulty supplies defaults that individual settings override:

| | supported | standard | advanced |
|-|-----------|----------|----------|
| Match: choices shown | 2 | 3 | 4 |
| Sequence: steps | 2 | 3 | 4 |
| Hint after wrong tries | 1 | 2 | 2 |
| Items per activity | 3 | 4 | 5 |

`PresentationConfig.from(preferences, activity, ageRange)` resolves all of this into one immutable object the renderers read. Changing preferences never touches progress data.

### 6.2 Activity lifecycle (state machine)

```mermaid
stateDiagram-v2
    [*] --> Intro: load activity + prefs
    Intro --> AwaitInput: instruction played/shown
    AwaitInput --> Evaluate: child taps
    Evaluate --> Celebrate: correct
    Evaluate --> Escalate: incorrect
    Escalate --> AwaitInput: retry / hint / fewer choices
    Escalate --> Demonstrate: ladder exhausted
    Demonstrate --> AwaitInput: child copies
    Celebrate --> AwaitInput: next item
    Celebrate --> Complete: last item
    AwaitInput --> Abandoned: child leaves
    Complete --> [*]: write attempt (completed)
    Abandoned --> [*]: write attempt (not_completed)
```

The engine never sends taps to the server. One `attempt` row is written per activity run, on completion or exit.

### 6.3 Adaptation ladder (per item, deterministic)

| Wrong tries on this item | Response | Item assistance becomes |
|--------------------------|----------|------------------------|
| 0 (correct first time) | Positive feedback | `independent` |
| 1 | Gentle "Let's try again" — the wrong option softly shakes and dims | `retry` |
| 2 (1 on *supported*) | **Hint**: correct option pulses + audio prompt ("Look at the elephant") | `hint` |
| 3 | **Fewer choices**: remove one distractor (min 2) — sets `choices_reduced` | `hint` |
| 4 | **Demonstration**: an animated hand moves to the correct answer, then the child taps it | `demonstration` |

- Activity `assistance` = the **highest** item assistance in the run. `items_independent` counts the items solved with none.
- With `auto_adapt` off, steps 3–4 are skipped (retry + hint only, repeating).
- Wrong answers use neutral feedback only. No sound or animation that signals "failure".
- These records describe what happened in the app. The dashboard must never label a child from them.

### 6.4 Activity formats

**Match** — one prompt, N options, one correct. Covers: animal pictures, "find the animal", counting (prompt = 3 apples, options = numeral/dot cards), identical shapes, "which one is red?", everyday objects.

**Sequence** — K step cards shown shuffled with K empty slots. Default *tap-to-place*: tap a card and it flies into the next empty slot; if it's wrong for that slot it gently returns (the ladder applies per slot). With `interaction = drag`, cards are dragged instead, with the same checking.

**Choice board** — a grid of tiles (Water, Food, Help, Toilet, Play, …). Tapping one enlarges it and plays its phrase ("I want water"). No correct answer, no attempt record, no stars. Tile count follows `choice_count` (default 4–6 visible, larger on tablets).

### 6.5 Content format

One file per activity in `content/activities/`. JSON Schema in `content/schema/activity.schema.json`; `tools/validate_content.py` checks schema, unique IDs, that every referenced image/audio file exists (missing audio = warning, missing image = error), that each match item has ≥ 4 options (so every difficulty works), and that stickers/suggestions resolve.

**Match example**

```json
{
  "schema_version": 1,
  "id": "animal_find_01",
  "version": 1,
  "type": "match",
  "environment": "animal_village",
  "skill_area": "communication",
  "title": "Find the animal",
  "instruction": { "text": "Find the elephant", "audio": "audio/en/find_the_animal.m4a" },
  "items": [
    {
      "id": "elephant",
      "prompt":  { "text": "Elephant", "image": "images/animals/elephant.png", "audio": "audio/en/elephant.m4a" },
      "correct": "elephant",
      "options": [
        { "id": "elephant", "image": "images/animals/elephant.png", "label": "Elephant" },
        { "id": "lion",     "image": "images/animals/lion.png",     "label": "Lion" },
        { "id": "giraffe",  "image": "images/animals/giraffe.png",  "label": "Giraffe" },
        { "id": "zebra",    "image": "images/animals/zebra.png",    "label": "Zebra" }
      ],
      "hint": { "text": "Look at the elephant", "audio": "audio/en/hint_look_elephant.m4a" }
    }
  ],
  "sticker_id": "sticker_elephant",
  "suggestion_id": "suggest_animal_book"
}
```

The engine shows the correct option plus `choices − 1` distractors picked from `options`, shuffled.

**Sequence example**

```json
{
  "schema_version": 1,
  "id": "routine_wash_hands",
  "version": 1,
  "type": "sequence",
  "environment": "daily_life_town",
  "skill_area": "independence",
  "title": "Washing hands",
  "instruction": { "text": "Put the pictures in order", "audio": "audio/en/put_in_order.m4a" },
  "items": [
    {
      "id": "wash_hands",
      "steps": [
        { "id": "tap_on",  "image": "images/routines/tap_on.png",  "label": "Turn on the tap", "audio": "audio/en/turn_on_tap.m4a" },
        { "id": "soap",    "image": "images/routines/soap.png",    "label": "Use soap",        "audio": "audio/en/use_soap.m4a" },
        { "id": "rinse",   "image": "images/routines/rinse.png",   "label": "Rinse",           "audio": "audio/en/rinse.m4a" },
        { "id": "dry",     "image": "images/routines/dry.png",     "label": "Dry your hands",  "audio": "audio/en/dry_hands.m4a" }
      ],
      "core_steps": ["tap_on", "soap", "dry"]
    }
  ],
  "sticker_id": "sticker_soap",
  "suggestion_id": "suggest_routine_teeth"
}
```

`steps` are in the correct order. `core_steps` is the subset used at lower difficulty (2 steps uses the first and last core steps).

**Choice board example**

```json
{
  "schema_version": 1,
  "id": "talk_board_basic",
  "version": 1,
  "type": "choice_board",
  "environment": "talk_board",
  "skill_area": "communication",
  "title": "Talk board",
  "tiles": [
    { "id": "water",  "image": "images/talk/water.png",  "label": "Water",  "phrase": "I want water", "audio": "audio/en/i_want_water.m4a" },
    { "id": "food",   "image": "images/talk/food.png",   "label": "Food",   "phrase": "I'm hungry",   "audio": "audio/en/im_hungry.m4a" },
    { "id": "help",   "image": "images/talk/help.png",   "label": "Help",   "phrase": "Help me please", "audio": "audio/en/help_me.m4a" },
    { "id": "toilet", "image": "images/talk/toilet.png", "label": "Toilet", "phrase": "I need the toilet", "audio": "audio/en/need_toilet.m4a" },
    { "id": "play",   "image": "images/talk/play.png",   "label": "Play",   "phrase": "I want to play", "audio": "audio/en/want_play.m4a" }
  ]
}
```

### 6.6 Initial content set (8 activities)

| Environment | Activity | Type | Skill area |
|-------------|----------|------|-----------|
| Animal Village | Match the animal picture | match | cognitive |
| Animal Village | Find the animal ("Where is the lion?") | match | communication |
| Number Garden | Count 1–5 | match | numeracy |
| Number Garden | Same shape | match | cognitive |
| Number Garden | Which colour? | match | cognitive |
| Daily Life Town | Washing hands | sequence | independence |
| Daily Life Town | Brushing teeth | sequence | independence |
| Daily Life Town | Things at home | match | independence |
| (World) | Talk board | choice_board | communication |

*Animal sounds* is deferred: it needs licensed animal recordings, and the prompt is audio-only, which conflicts with the visual-only preference.

Images: an openly licensed icon set used consistently (license and attribution recorded in `content/media/LICENSES.md`). Audio: about 60 short clips recorded by us. `tools/audio_script.py` generates the exact list from the JSON.

---

## 7. Rewards and dashboard

**Rules (`rewards.json`, shared by app and server):**

- **Star**: +1 for every `completed` attempt, at any assistance level. Participation is what's rewarded.
- **Sticker**: an activity's `sticker_id` is earned on its first `completed` attempt. Stickers are permanent.
- Both are computed as `f(attempts)`. They are never sent as data, so a tampered client can only award itself stars on its own screen, and the server's copy stays correct.

**Dashboard (computed locally):**

| Panel | Source |
|-------|--------|
| Recent activity | Last 20 attempts: activity, date, outcome phrased plainly ("Completed", "Completed with a hint", "Completed after a demonstration", "Stopped early") |
| Skills practised | Attempt counts grouped by `skill_area` for the last 7 / 30 days |
| Support used | Per activity: share of runs that were independent vs. with support, over time |
| Stickers & stars | Derived totals + sticker grid |
| Try this at home | `suggestions.json` entry for the most recently completed activities (max 3) |

Fixed footer copy: *"This shows what [nickname] did in AbilityKids. It isn't an assessment of development."*

---

## 8. Offline sync

### 8.1 Principles

1. Every record has a client-generated UUID, so pushes are idempotent.
2. Attempts and sessions are **append-only**: insert-or-ignore, so there are never conflicts.
3. Children and preferences are **last-write-wins** on `updated_at` (good enough for one or two parent devices).
4. Pull uses a **server sequence number** (`server_seq`), not timestamps, so device clock drift can't lose changes.
5. Sync is never required for anything a child does.

### 8.2 Protocol

```http
POST /api/v1/sync
{
  "device_id": "c0f1…",
  "cursor": 18234,                      // last server_seq seen; null on first sync
  "push": {
    "children":    [ {"id": "…", "nickname": "Ami", "age_range": "3-4", "avatar_id": "lion", "updated_at": "…", "deleted_at": null} ],
    "preferences": [ {"child_id": "…", "instructions": "visual", "…": "…", "updated_at": "…"} ],
    "sessions":    [ {"id": "…", "child_id": "…", "started_at": "…", "ended_at": "…"} ],
    "attempts":    [ {"id": "…", "child_id": "…", "session_id": "…", "activity_id": "animal_find_01", "activity_version": 1,
                      "difficulty": "supported", "started_at": "…", "ended_at": "…", "outcome": "completed",
                      "assistance": "hint", "items_total": 3, "items_independent": 2, "choices_reduced": false} ]
  }
}
→ 200
{
  "cursor": 18301,
  "accepted": { "attempts": ["…"], "sessions": ["…"], "children": ["…"], "preferences": ["…"] },
  "rejected": [ {"entity": "attempt", "id": "…", "reason": "unknown_activity"} ],
  "pull": { "children": [...], "preferences": [...], "attempts": [...] },
  "has_more": false
}
```

- Push batches have at most 200 records per entity. The client loops while `has_more` is true or the outbox is non-empty.
- **Server-side validation of attempts:** the child belongs to the caller; the activity and version exist; `ended_at ≥ started_at`; `started_at` is not more than 10 min in the future and not more than 180 days old; `items_independent ≤ items_total ≤ activity.item_count`; enum values are valid. Rejected records are marked on the device and not retried, and the reason is logged with no child content.
- **Accepted** records have `dirty` cleared locally.
- A child row with `deleted_at` set propagates the deletion. The server purges it after 30 days.

### 8.3 When sync runs

On app start, when connectivity is regained, after each completed activity (debounced 30 s), and from "Sync now" in the parent area. It runs in the foreground only (no background workers in this build). A failure is silent in child mode; the parent area shows "Last synced …".

### 8.4 Auth while offline

- Tokens live in secure storage. Child mode never checks them.
- If the refresh token has expired, sync pauses and the parent area shows "Log in to back up progress". Local play and the dashboard keep working.
- Logging out on a device asks whether to keep or remove that device's local data.

---

## 9. Security and privacy (engineering checklist)

- HTTPS only. HSTS on the API host.
- Passwords hashed with argon2id. JWT access tokens are 15 min. Refresh tokens are hashed at rest and rotated, and reuse revokes the token family.
- Every query is scoped by `parent_id` from the token. Each module has a test that one parent can't read another's children.
- Postgres has encryption at rest (managed provider). Backups are encrypted. The local SQLite file sits in app-private storage.
- Logs contain IDs only: no email, no nickname, no request bodies.
- No analytics SDKs, ads SDKs, crash reporters that collect device identifiers, or third-party trackers in this build.
- Admin access to the production database: named individuals only, MFA on the cloud console.
- Deletion: a child is soft-deleted immediately and hard-deleted within 30 days. Account deletion withdraws consent and deletes all data within 30 days. Both are audit-logged.

Legal requirements behind these: [03-data-protection.md](03-data-protection.md).

---

## 10. Testing strategy

| Layer | What | Tool |
|-------|------|------|
| Content | Schema + file references for every activity | `tools/validate_content.py` (also in CI) |
| Engine logic | Adaptation ladder, PresentationConfig, reward derivation | Dart unit tests |
| Widgets | Match/sequence render correct number of options; tap flow completes | Flutter widget tests |
| API | Auth, consent required, cross-parent isolation, sync idempotency (push the same batch twice → same state), validation rejections | pytest + httpx against a test Postgres |
| Manual | Real Android phone + tablet, airplane mode play → reconnect → sync | Checklist in build plan |

---

## 11. Open questions

1. **Who is the data controller?** A registered company, an NGO or you personally? It goes on the privacy notice and the ODPC registration.
2. **Hosting region** — see 03-data-protection.md §4 (cross-border transfer).
3. **Mac access for iOS builds?**
4. **Specialist reviewer** — to be found. A short review of this content format and the 8 activities before any real family uses the app.
