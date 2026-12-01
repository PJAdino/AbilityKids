# AbilityKids — 5-Day Build Plan

Team: you + Claude Code · Target: **a working Android build plus a working backend, tested with test data**
Design: [01-technical-design.md](01-technical-design.md)

## Reality check

The original spec estimated 10–14 weeks for a small team. Five days is possible only because:

- the scope is fixed by the technical design (8 activities, 3 formats, no web dashboard, no garden);
- Claude Code writes most of the code while you drive, test on real devices, and produce content (images + recorded audio);
- we accept "working and tested with test data", not "pilot-ready with real families".

**Real families can't use the app at the end of day 5.** Before any child's real data is collected you need ODPC registration, a DPIA, a privacy notice and a specialist content review. See [03-data-protection.md](03-data-protection.md). Those run in parallel with the build but won't be finished by day 5.

## Milestones and checkpoints

Every day ends with a milestone. A milestone is reached only when **all** of these hold:

1. Work happens on a branch (`m1-foundations`, `m2-engine`, …). A pull request to `main` on `github.com/PJAdino/AbilityKids`.
2. CI is green on the pull request.
3. You run the milestone's demo checklist on your machine or phone and approve it.
4. Merge to `main` and tag it (`v0.1.0` … `v0.5.0`). The tag triggers the release pipeline.

| Milestone | Tag | Demo checkpoint |
|-----------|-----|-----------------|
| **M0 Toolchain & repo** (Day 0) | `v0.0.1` | `flutter doctor` OK; docs + CI skeleton pushed; CI runs |
| **M1 Foundations** (Day 1) | `v0.1.0` | `docker compose up` → API healthy; register/login via the API docs page; content validator passes; empty app launches on a phone |
| **M2 Engine** (Day 2) | `v0.2.0` | All 3 activity formats playable offline; preferences change presentation; help ladder works |
| **M3 Experience** (Day 3) | `v0.3.0` | Register → child profiles → play → stickers, all on a phone; parental gate works |
| **M4 Sync & dashboard** (Day 4) | `v0.4.0` | Airplane-mode play syncs on reconnect without duplicates; dashboard correct; deletion works |
| **Content pack** (after M4) | `v0.4.5` | 5+ routines, 2+ animal sets, feelings, counting, colours/shapes, bigger talk board; all validate with 0 warnings; each reviewed by someone who works with young children |
| **M5 Release** (Day 5) | `v0.5.0` | Signed APK from the GitHub Release installs on a clean phone and talks to the deployed API |

## Docker packaging

| Image / service | Purpose |
|-----------------|---------|
| `backend/Dockerfile` | Multi-stage, `python:3.12-slim`, non-root user, `gunicorn` + `uvicorn` workers. Runs `alembic upgrade head` on start, then the API. Healthcheck on `/api/v1/health` |
| `docker-compose.yml` (dev) | `db` (postgres:16), `api` (built locally, hot reload), `mailpit` (captures verification emails at http://localhost:8025, so no real email provider is needed in dev) |
| `docker-compose.prod.yml` | `db` + `api` pulled from `ghcr.io/pjadino/abilitykids-api:<tag>` + `caddy` (automatic HTTPS). Secrets come from a server-side `.env` and are never committed |
| Content | `content/` is baked into the API image (to seed the activity catalogue) and bundled into the APK, from the same commit |

The Flutter app is a phone app, not a container. CI builds it inside the official Flutter toolchain so builds are reproducible.

## CI/CD (GitHub Actions)

```mermaid
flowchart LR
    PR[Pull request / push to main] --> C[content: validate JSON + media]
    PR --> B[backend: ruff + pytest with Postgres service + docker build]
    PR --> A[app: flutter analyze + test + debug APK artifact]
    TAG[Tag v*] --> IMG[Build & push API image to GHCR]
    TAG --> APK[Build signed release APK → GitHub Release]
    IMG --> DEP[Deploy: SSH to server → compose pull + up -d → health check]
```

| Workflow | Trigger | Jobs |
|----------|---------|------|
| `.github/workflows/ci.yml` | every PR, push to `main` | `content`, `backend`, `app` (in parallel; all must pass to merge) |
| `.github/workflows/release.yml` | tag `v*` | build + push API image; signed APK attached to a GitHub Release; deploy to the server (from M5 on, once a server exists) |

**Secrets** (GitHub → Settings → Secrets, added by you, never in the repo): `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY`. Production `JWT_SECRET`, `DATABASE_URL` and SMTP settings live only in the server's `.env`.

**Deploy target (decide by Day 4):** a Linux VPS running Docker Compose. It's portable to a Kenyan hosting provider later (see 03-data-protection.md §4), and the pipeline is just "SSH in, pull, restart". Test data only until the pilot steps are done.

**Branch protection on `main`** (you set it in GitHub settings): require a PR and passing `ci.yml` checks.

## Day 0 — setup (before day 1, ~2–3 hours)

The machine has Python 3.12, Docker 29, Git, Java 26 and an Android SDK (platform 34). Flutter and Android Studio are being installed.

- [ ] Flutter SDK (stable) at `C:\src\flutter`, on PATH
- [ ] Android Studio (brings JDK 21 for Gradle; Java 26 is too new for Android builds) + SDK command-line tools + licenses accepted
- [ ] `flutter doctor` passes for Android
- [ ] A real Android phone with USB debugging (and a tablet if you have one)
- [ ] GitHub SSH host key trusted on this machine, so `git push` works
- [ ] Initial commit (docs, `.gitignore`, CI skeleton) pushed to `main` → **M0**
- [ ] Decide: app name / package id (e.g. `com.abilitykids.app`), data controller entity
- [ ] Pick the image set (an openly licensed icon set) so content can start on day 1

## Day 1 — Foundations

| Owner | Work | Done when |
|-------|------|-----------|
| Claude | Repo scaffold, `docker-compose.yml`, FastAPI skeleton, config, DB session, Alembic | `GET /health` OK against local Postgres |
| Claude | Models + first migration (all tables in design §5.2) | `alembic upgrade head` clean |
| Claude | Auth: register (with consent), verify email (dev: code printed to log), login, refresh, logout | pytest green incl. "consent required" |
| Claude | Children + preferences CRUD with parent scoping | Cross-parent isolation test green |
| Claude | Activity JSON Schema + `validate_content.py` + `audio_script.py` | Validator runs on the sample files |
| Claude | Flutter scaffold: theme, router, drift DB, content loader | App launches on emulator, lists bundled activities |
| You | Write 3 sample activities (match, sequence, talk board) using the examples | Validator passes |

## Day 2 — Activity engine

| Owner | Work | Done when |
|-------|------|-----------|
| Claude | `PresentationConfig` + adaptation ladder (pure Dart) + unit tests | Ladder tests green |
| Claude | Activity controller state machine | Unit tests for complete / abandon paths |
| Claude | Match renderer, sequence renderer (tap-to-place; drag optional), choice board | All 3 sample activities playable on a phone |
| Claude | Feedback (audio/visual per prefs), hint pulse, demonstration hand, reduced/off animation modes | Toggling each pref visibly changes the activity |
| Claude | Attempt + session written to SQLite | Rows visible after playing |
| You | Play every mode on a real phone; write the remaining 5 activities; start recording audio | Feedback list for day 3 |

## Day 3 — Parent and child experience

| Owner | Work | Done when |
|-------|------|-----------|
| Claude | Consent → register → verify → login screens wired to API | New account end-to-end on device |
| Claude | Children list, profile edit, preferences (with live preview) | Two children with different prefs play differently |
| Claude | Parental gate, child shell (who's playing, world, environments), stopping point | A toddler can't reach settings; the parent can |
| Claude | Rewards derivation (shared rules), star animation, sticker book | Stickers appear after first completion |
| You | Finish audio recordings (~60 clips); drop them into `content/media/audio/en/` | Validator shows 0 missing-audio warnings |

## Day 4 — Sync and dashboard

| Owner | Work | Done when |
|-------|------|-----------|
| Claude | `/sync` endpoint + validation + pull by `server_seq` | pytest: same batch twice → identical state; invalid attempts rejected |
| Claude | Client SyncService (dirty flags, batching, triggers, token refresh) | Airplane-mode play → reconnect → records on server |
| Claude | Dashboard: recent activity, skills, support used, stickers, suggestions | Matches what was played |
| Claude | Account: export, delete child, delete account | Deletion removes data server-side and locally |
| You | Second-device test: log in on another device and see the same children and progress | – |

## Content pack: more activities (after Day 4, before release)

Added after the first on-phone test (2026-12-01): three sample activities aren't enough. The engine and media pipeline are built, so new activities are content files (JSON + Fluent Emoji pictures + generated voice), not new code. Each format follows an established approach, so we extend proven ideas rather than invent new ones:

| Format | Established approach |
|--------|----------------------|
| Match | Match-to-sample picture matching (early learning, special education) |
| Sequence | Visual schedules: picture routines, a standard support for autistic children |
| Talk board | Picture-based AAC, as in PECS cards and AAC apps used by therapists |

| Owner | Work | Done when |
|-------|------|-----------|
| Claude | **Daily routines** (sequence), at least 5: brushing teeth, getting dressed, mealtime, bedtime, using the toilet, putting on shoes | Each plays with "watch me first" and validates |
| Claude | **Animals** (match): a farm set familiar in Kenya (cow, goat, chicken, sheep, donkey, camel, dog, cat) and a second wild set (rhino, crocodile, ostrich, buffalo, …) | Random animal selection per run so rounds vary |
| Claude | **Feelings** (match): happy, sad, angry, scared, tired. Recognising emotions is a high-value skill for neurodivergent children | Uses face pictures; neutral wording, no "good/bad" feelings |
| Claude | **Number Garden** (match): counting 1–5 ("find 3 apples") | Fills the empty world on the map |
| Claude | **Colours and shapes, everyday objects** (match) | – |
| Claude | **Bigger talk board**: tired, hurt, hug, outside, more, all done | Tiles still ≥96 dp on a 5" phone |
| Claude | Rewards: a sticker per new activity; suggestions for offline play | Sticker book shows them |
| You (+ reviewer) | Review wording, routine steps and pictures with someone who works with young or neurodivergent children | Changes applied before release |

Content rules: plain short phrases, one idea per step, culturally familiar objects and places, no text needed to play, every clip and picture credited in `content/media/CREDITS.md`.

## Day 5 — Hardening and release build

| Owner | Work | Done when |
|-------|------|-----------|
| You + Claude | Real-device pass: phone + tablet, portrait, every pref combination on 2 activities | Checklist below all ticked |
| Claude | Fix list from testing | – |
| Claude | Release pipeline: image to GHCR, signed APK to a GitHub Release, deploy job to the VPS (Compose + Caddy HTTPS) | Tag `v0.5.0` deploys automatically and the health check passes |
| Claude | README (setup, run, content authoring, release process) | APK from the Release installs on a clean phone |
| You | Demo run-through using test accounts only | – |

### Acceptance checklist (day 5)

- [ ] Parent can register (with consent), verify, log in
- [ ] Create, edit and delete 2+ child profiles
- [ ] Preferences visibly change presentation (instructions, sound, animation, choices, feedback, tap/drag)
- [ ] All activities (incl. the content pack) + talk board playable
- [ ] Wrong answers follow the ladder: retry → hint → fewer choices → demonstration
- [ ] Stars and stickers earned; sticker book shows them
- [ ] Dashboard shows history, skills, support used, suggestions
- [ ] Full session in airplane mode, then syncs correctly on reconnect
- [ ] Re-sync creates no duplicates
- [ ] Toddler can't exit to settings without the parental gate
- [ ] Works on phone and tablet in portrait (landscape layouts are later work)
- [ ] Account deletion removes server data

## Cut list (if we fall behind, cut in this order)

1. Drag interaction mode (tap only)
2. Data export endpoint (deletion stays)
3. Pulling attempts to a second device (push-only backup)
4. Tablet-specific layout tuning (responsive scaling only)
5. "Which colour?" and "Things at home" activities (6 activities left)
6. Automatic deploy job (deploy by hand with `docker compose` on the server; CI and the image build stay)

**Never cut:** consent, the parental gate, offline play, idempotent sync, deletion.

## Risks

| Risk | Mitigation |
|------|-----------|
| Flutter/Android tooling setup eats day 1 | Do day 0 first; Claude can start the backend while you finish setup |
| Audio recording takes longer than planned | The engine works visual-only; missing audio is a warning, not a blocker |
| No Mac → no iOS build | Android is the deliverable; iOS later on a Mac or a CI macOS runner |
| Sync bugs found late | Sync tests written on day 4 before the client; idempotency is designed in from day 1 (UUIDs) |
| Activities aren't right for the age group | Get any early-childhood or speech/OT practitioner to look at the 8 activities, even for an hour, before real families use them |

## In parallel with the build (you, non-code)

- [ ] Identify the data controller entity
- [ ] Start ODPC registration
- [ ] Find a specialist reviewer (early-childhood educator, speech therapist or OT)
- [ ] Book a consultation with a Kenyan data protection lawyer to review the privacy notice and DPIA before the pilot
