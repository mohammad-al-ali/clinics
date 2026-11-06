"""Exercise real Arabic speech recognition using only generated test audio."""

import argparse
import json
import re
import subprocess
import tempfile
import time
import unicodedata
import wave
from pathlib import Path


SAMPLES = (
    ("name", "أَنْشِئْ سِجِلًّا لِمَرِيضٍ جَدِيدٍ اسْمُهُ لِينَا حَسَنٌ."),
    ("phone", "رَقْمُ الْهَاتِفِ صِفْرٌ وَاحِدٌ اِثْنَانِ ثَلَاثَةٌ أَرْبَعَةٌ خَمْسَةٌ."),
    ("silence", ""),
)


def normalize(text):
    letters = (
        character for character in unicodedata.normalize("NFKC", text)
        if not unicodedata.category(character).startswith("M") and character != "ـ"
    )
    return re.sub(r"[^\w]+", " ", "".join(letters)).strip()


def run_clip(cli, model, folder, label, reference):
    source = folder / f"{label}-source.wav"
    audio = folder / f"{label}.wav"
    output = folder / label
    if reference:
        subprocess.run(
            ["espeak-ng", "-v", "ar", "-s", "135", "-w", str(source), reference],
            check=True, timeout=20,
        )
        subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(source), "-ar", "16000",
             "-ac", "1", "-c:a", "pcm_s16le", str(audio)],
            check=True, timeout=20,
        )
    else:
        with wave.open(str(audio), "wb") as silence:
            silence.setparams((1, 2, 16000, 0, "NONE", "not compressed"))
            silence.writeframes(bytes(32000))
    with wave.open(str(audio), "rb") as wav:
        seconds = wav.getnframes() / wav.getframerate()
    started = time.perf_counter()
    subprocess.run(
        [str(cli), "-m", str(model), "-f", str(audio), "-l", "ar", "-t", "2",
         "-ng", "-otxt", "-of", str(output)],
        check=True, timeout=90, stdout=subprocess.DEVNULL,
    )
    elapsed = time.perf_counter() - started
    transcript = output.with_suffix(".txt").read_text(encoding="utf-8").strip()
    return {
        "sample": label,
        "audio_seconds": round(seconds, 3),
        "cli_seconds_including_model_load": round(elapsed, 3),
        "reference": reference,
        "transcript": transcript,
        "normalized_exact_match": normalize(reference) == normalize(transcript),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("whisper_cli", type=Path)
    parser.add_argument("model", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        results = [
            run_clip(args.whisper_cli, args.model, Path(temp), label, reference)
            for label, reference in SAMPLES
        ]
    report = {
        "source": "eSpeak NG Arabic and generated silence",
        "model": args.model.name,
        "samples": results,
    }
    payload = json.dumps(report, ensure_ascii=False, indent=2)
    Path("voice-smoke.json").write_text(payload + "\n", encoding="utf-8")
    print(payload)


if __name__ == "__main__":
    main()
