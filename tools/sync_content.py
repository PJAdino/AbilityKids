"""Copy content/ into the Flutter app's assets and refresh the pubspec asset list.

Usage:
    python tools/sync_content.py

The repo keeps one copy of content in content/. The app bundles a generated copy in
app/assets/content/ (git-ignored). Flutter asset folders aren't recursive, so this
script also rewrites the block between the markers in app/pubspec.yaml.
Run it after changing content, and before `flutter run` / `flutter build`.
"""

import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SRC = REPO / "content"
DEST = REPO / "app" / "assets" / "content"
PUBSPEC = REPO / "app" / "pubspec.yaml"
BEGIN = "    # BEGIN generated content assets (tools/sync_content.py)"
END = "    # END generated content assets"


SKIP_SUFFIXES = {".md"}
SKIP_NAMES = {"Thumbs.db", "desktop.ini"}


def wanted_files() -> dict[Path, Path]:
    """Destination path -> source path for everything the app bundles."""
    files: dict[Path, Path] = {}
    for p in (SRC / "activities").glob("*.json"):
        files[DEST / "activities" / p.name] = p
    for name in ("rewards.json", "suggestions.json", "voice.json"):
        if (SRC / name).is_file():
            files[DEST / name] = SRC / name
    media = SRC / "media"
    if media.is_dir():
        for p in media.rglob("*"):
            if p.is_file() and p.suffix not in SKIP_SUFFIXES and p.name not in SKIP_NAMES and not p.name.startswith("."):
                files[DEST / "media" / p.relative_to(media)] = p
    return files


def main() -> int:
    # Update in place rather than delete-and-copy: sync tools such as OneDrive
    # hold locks on folders, which makes deleting the whole tree fail on Windows.
    files = wanted_files()
    for dest, src in files.items():
        if not dest.is_file() or dest.read_bytes() != src.read_bytes():
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dest)
    if DEST.exists():
        for p in DEST.rglob("*"):
            if p.is_file() and p not in files:
                p.unlink()
        for d in sorted((p for p in DEST.rglob("*") if p.is_dir()), key=lambda p: len(p.parts), reverse=True):
            if not any(d.iterdir()):
                try:
                    d.rmdir()
                except OSError:
                    pass  # locked by a sync tool; an empty folder is harmless

    dirs = sorted(
        {p.parent.relative_to(REPO / "app").as_posix() + "/" for p in DEST.rglob("*") if p.is_file()}
    )
    block = [BEGIN, *[f"    - {d}" for d in dirs], END]

    text = PUBSPEC.read_text(encoding="utf-8")
    if BEGIN not in text or END not in text:
        print(f"Markers not found in {PUBSPEC}", file=sys.stderr)
        return 1
    head, rest = text.split(BEGIN, 1)
    _, tail = rest.split(END, 1)
    PUBSPEC.write_text(head + "\n".join(block) + tail, encoding="utf-8")

    files = sum(1 for p in DEST.rglob("*") if p.is_file())
    print(f"Synced {files} files in {len(dirs)} asset folders into {DEST.relative_to(REPO)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
