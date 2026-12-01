"""Fill missing voice clips with a synthetic voice (Piper TTS), until real recordings exist.

Usage:
    python tools/generate_voice.py content --piper path/to/piper.exe --model path/to/voice.onnx
    python tools/generate_voice.py content ... --force      # regenerate every clip
    python tools/generate_voice.py content ... --only ui     # only paths containing "ui"

Piper: https://github.com/rhasspy/piper (MIT). Voice used for the MVP: en_GB-cori-high,
trained on public-domain LibriVox recordings. A real recording saved at the same path
replaces a generated clip; without --force, existing files are never overwritten.
"""

import argparse
import subprocess
import sys
from pathlib import Path

from audio_script import collect

# Slightly slower than normal speech, with a pause after sentences: easier for small children.
LENGTH_SCALE = "1.2"
SENTENCE_SILENCE = "0.3"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("content", type=Path)
    parser.add_argument("--piper", type=Path, required=True, help="path to the piper executable")
    parser.add_argument("--model", type=Path, required=True, help="path to the .onnx voice model")
    parser.add_argument("--force", action="store_true", help="overwrite existing clips")
    parser.add_argument("--only", default="", help="only clips whose path contains this text")
    args = parser.parse_args()

    media = args.content / "media"
    made = skipped = 0
    for rel, words in sorted(collect(args.content).items()):
        if args.only not in rel:
            continue
        out = media / rel
        if out.suffix != ".wav":
            print(f"skip {rel}: Piper writes .wav; change the content path to .wav", file=sys.stderr)
            continue
        if out.exists() and not args.force:
            skipped += 1
            continue
        out.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            [
                str(args.piper),
                "--model", str(args.model),
                "--output_file", str(out),
                "--length_scale", LENGTH_SCALE,
                "--sentence_silence", SENTENCE_SILENCE,
                "--quiet",
            ],
            input=words.encode("utf-8"),
            check=True,
        )  # fmt: skip
        made += 1
        print(f"made {rel}  \"{words}\"")
    print(f"\n{made} generated, {skipped} already present")
    return 0


if __name__ == "__main__":
    sys.exit(main())
