"""Validate AbilityKids content.

Usage:
    python tools/validate_content.py content            # missing media = warnings
    python tools/validate_content.py content --strict   # missing media = errors (release builds)

Checks:
  - every activity file matches content/schema/activity.schema.json
  - ids are unique and match the file name
  - match items: `correct` is one of the options, option ids unique
  - sequence items: core_steps are real step ids, in the same order as steps
  - sticker_id / suggestion_id resolve to rewards.json / suggestions.json
  - every referenced image and audio file exists under content/media/
Exit code 1 if there are errors.
"""

import argparse
import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []

    def error(self, where: str, msg: str) -> None:
        self.errors.append(f"ERROR   {where}: {msg}")

    def warn(self, where: str, msg: str) -> None:
        self.warnings.append(f"WARNING {where}: {msg}")


def load_json(path: Path, report: Report) -> dict | None:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        report.error(path.name, f"cannot read JSON: {exc}")
        return None


def media_refs(doc: dict) -> list[tuple[str, str]]:
    """(kind, relative path) for every image/audio reference in an activity."""
    refs: list[tuple[str, str]] = []

    def walk(node):
        if isinstance(node, dict):
            for key, value in node.items():
                if key in ("image", "icon") and isinstance(value, str):
                    refs.append(("image", value))
                elif key == "audio" and isinstance(value, str):
                    refs.append(("audio", value))
                else:
                    walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(doc)
    return refs


def check_activity(doc: dict, name: str, report: Report) -> None:
    if doc["id"] != Path(name).stem:
        report.error(name, f"id '{doc['id']}' must match the file name")

    if doc["type"] == "match":
        for item in doc["items"]:
            where = f"{name} item '{item['id']}'"
            ids = [o["id"] for o in item["options"]]
            if len(ids) != len(set(ids)):
                report.error(where, "option ids must be unique")
            if item["correct"] not in ids:
                report.error(where, f"correct '{item['correct']}' is not one of the options")

    elif doc["type"] == "sequence":
        for item in doc["items"]:
            where = f"{name} item '{item['id']}'"
            ids = [s["id"] for s in item["steps"]]
            if len(ids) != len(set(ids)):
                report.error(where, "step ids must be unique")
            missing = [c for c in item["core_steps"] if c not in ids]
            if missing:
                report.error(where, f"core_steps not in steps: {missing}")
            elif [i for i in ids if i in item["core_steps"]] != item["core_steps"]:
                report.error(where, "core_steps must keep the same order as steps")

    elif doc["type"] == "choice_board":
        ids = [t["id"] for t in doc["tiles"]]
        if len(ids) != len(set(ids)):
            report.error(name, "tile ids must be unique")


def validate(content: Path, strict: bool) -> Report:
    report = Report()
    schema = load_json(content / "schema" / "activity.schema.json", report)
    rewards = load_json(content / "rewards.json", report) or {}
    suggestions = load_json(content / "suggestions.json", report) or {}
    if schema is None:
        return report

    validator = Draft202012Validator(schema)
    sticker_ids = {s["id"] for s in rewards.get("stickers", [])}
    suggestion_ids = {s["id"] for s in suggestions.get("suggestions", [])}
    media = content / "media"
    seen: dict[str, str] = {}

    files = sorted((content / "activities").glob("*.json"))
    if not files:
        report.error("content/activities", "no activity files found")

    for path in files:
        doc = load_json(path, report)
        if doc is None:
            continue
        schema_errors = sorted(validator.iter_errors(doc), key=lambda e: list(e.path))
        for err in schema_errors:
            loc = "/".join(str(p) for p in err.path) or "(root)"
            report.error(path.name, f"{loc}: {err.message}")
        if schema_errors:
            continue

        if doc["id"] in seen:
            report.error(path.name, f"duplicate id '{doc['id']}' (also in {seen[doc['id']]})")
        seen[doc["id"]] = path.name

        check_activity(doc, path.name, report)

        if "sticker_id" in doc and doc["sticker_id"] not in sticker_ids:
            report.error(path.name, f"sticker_id '{doc['sticker_id']}' not in rewards.json")
        if "suggestion_id" in doc and doc["suggestion_id"] not in suggestion_ids:
            report.error(path.name, f"suggestion_id '{doc['suggestion_id']}' not in suggestions.json")

        for kind, rel in sorted(set(media_refs(doc))):
            if not (media / rel).is_file():
                msg = f"missing {kind} media/{rel}"
                # Audio is optional at runtime (visual fallback); images are not.
                if strict and kind == "image":
                    report.error(path.name, msg)
                else:
                    report.warn(path.name, msg)

    for sticker in rewards.get("stickers", []):
        if not (media / sticker["image"]).is_file():
            msg = f"missing image media/{sticker['image']}"
            (report.error if strict else report.warn)("rewards.json", msg)

    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("content", type=Path, help="path to the content/ directory")
    parser.add_argument("--strict", action="store_true", help="treat missing images as errors")
    parser.add_argument("--quiet", action="store_true", help="hide warnings")
    args = parser.parse_args()

    report = validate(args.content, args.strict)
    for line in report.errors + ([] if args.quiet else report.warnings):
        print(line)
    print(f"\n{len(report.errors)} error(s), {len(report.warnings)} warning(s)")
    return 1 if report.errors else 0


if __name__ == "__main__":
    sys.exit(main())
