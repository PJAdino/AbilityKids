"""List every audio clip the content needs, with the words to record.

Usage:
    python tools/audio_script.py content                 # print a table
    python tools/audio_script.py content --csv out.csv   # write a recording sheet

Recording tips: quiet room, phone 20 cm from mouth, warm and slow voice,
save with the exact file name shown, into content/media/<path>.
Until real recordings exist, tools/generate_voice.py fills the gaps with a
synthetic voice.
"""

import argparse
import csv
import json
import sys
from pathlib import Path


def collect(content: Path) -> dict[str, str]:
    """Map audio path -> words to say."""
    clips: dict[str, str] = {}

    def add(audio: str | None, words: str) -> None:
        if audio and audio not in clips:
            clips[audio] = words

    for path in sorted((content / "activities").glob("*.json")):
        doc = json.loads(path.read_text(encoding="utf-8"))
        instruction = doc.get("instruction", {})
        add(instruction.get("audio"), instruction.get("text", ""))
        for item in doc.get("items", []):
            for key in ("prompt", "hint"):
                media = item.get(key, {})
                add(media.get("audio"), media.get("text", ""))
            for option in item.get("options", []) + item.get("steps", []):
                add(option.get("audio"), option.get("label", ""))
        for tile in doc.get("tiles", []):
            add(tile.get("audio"), tile.get("phrase", ""))
    voice = content / "voice.json"
    if voice.is_file():
        for lines in json.loads(voice.read_text(encoding="utf-8"))["lines"].values():
            for line in lines:
                add(line.get("audio"), line.get("text", ""))
    return clips


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("content", type=Path)
    parser.add_argument("--csv", type=Path, help="write a CSV recording sheet")
    args = parser.parse_args()

    clips = collect(args.content)
    media = args.content / "media"
    rows = [(p, words, "yes" if (media / p).is_file() else "no") for p, words in sorted(clips.items())]

    if args.csv:
        with args.csv.open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["file", "say", "recorded"])
            writer.writerows(rows)
        print(f"Wrote {len(rows)} clips to {args.csv}")
    else:
        width = max((len(r[0]) for r in rows), default=10)
        for path, words, done in rows:
            print(f"[{'x' if done == 'yes' else ' '}] {path:<{width}}  \"{words}\"")
    recorded = sum(1 for r in rows if r[2] == "yes")
    print(f"\n{recorded}/{len(rows)} recorded")
    return 0


if __name__ == "__main__":
    sys.exit(main())
