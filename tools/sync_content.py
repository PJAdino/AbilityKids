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


def main() -> int:
    if DEST.exists():
        shutil.rmtree(DEST)
    DEST.mkdir(parents=True)
    shutil.copytree(SRC / "activities", DEST / "activities")
    for name in ("rewards.json", "suggestions.json"):
        shutil.copy2(SRC / name, DEST / name)
    media = SRC / "media"
    if media.is_dir():
        shutil.copytree(
            media, DEST / "media", ignore=shutil.ignore_patterns("*.md", ".*", "Thumbs.db")
        )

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
