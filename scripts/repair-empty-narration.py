"""Repair only empty color/count clips with the project's pinned local Piper voice."""

import argparse
import hashlib
import io
from pathlib import Path
import wave


MODEL_SHA256 = "6f52a751e2349abe7a76735eb09dc1875298c77ea2342ffd2fef79ff81b87f22"
CONFIG_SHA256 = "141d612cc0a95ed7efc1ca936b845c2364967f2e9217c5dbfcf69fc4d6c65860"


def frames(data):
    with wave.open(io.BytesIO(data), "rb") as audio:
        return audio.getnframes(), audio.readframes(audio.getnframes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--model", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    source = root / "public/audio"
    empty = [p for p in sorted(source.rglob("*.wav")) if frames(p.read_bytes())[0] == 0]
    if args.check:
        if empty:
            raise RuntimeError(f"{len(empty)} WAVs have no audio frames: {empty}")
        print("All bundled web WAVs contain audio frames")
        return
    if not empty:
        print("No empty narration needs repair")
        return
    if not args.model:
        parser.error("--model is required to repair empty clips")
    for path, digest in [(args.model, MODEL_SHA256),
                         (Path(str(args.model) + ".json"), CONFIG_SHA256)]:
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise RuntimeError(f"Voice does not match the pinned LJSpeech model: {path}")
    from piper import PiperVoice

    voice = PiperVoice.load(args.model)
    words = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
    replacements = {}
    for path in empty:
        relative = path.relative_to(source)
        if relative.parent == Path("coloring/colors"):
            text = path.stem.replace("_", " ").capitalize()
        elif relative.parent == Path("learning/speech") and path.stem.startswith("count_"):
            number = int(path.stem.removeprefix("count_"))
            if not 1 <= number <= 10:
                raise RuntimeError(f"Unknown counting clip: {path}")
            text = words[number - 1]
        else:
            raise RuntimeError(f"Refusing to replace non-color/count audio: {path}")
        android = root / "app/src/main/assets" / relative
        if android.read_bytes() != path.read_bytes():
            raise RuntimeError(f"Canonical Android/web audio differs: {relative}")
        output = io.BytesIO()
        with wave.open(output, "wb") as audio:
            voice.synthesize_wav(text + ".", audio)
        data = output.getvalue()
        count, samples = frames(data)
        if count < 2205 or not any(samples):
            raise RuntimeError(f"Synthesis did not produce audible PCM: {relative}")
        replacements[path] = data
        replacements[android] = data
    for path, data in replacements.items():
        path.write_bytes(data)
    print(f"Repaired {len(empty)} empty clips in Android/web; run sync-ios-assets.ts next")


if __name__ == "__main__":
    main()
