"""Transcribe one fictional sample from GitLab project Secure Files."""

import array
import json
import math
import os
import subprocess
import sys
import tempfile
import wave
from pathlib import Path
from urllib.request import Request, urlopen


FILENAMES = {f"clinics-voice-test.{extension}" for extension in ("m4a", "mp3", "wav")}
MAX_BYTES = 5 * 1024 * 1024


def get_secure_file(path):
    base = os.environ["CI_API_V4_URL"]
    project = os.environ["CI_PROJECT_ID"]
    request = Request(f"{base}/projects/{project}/secure_files{path}")
    request.add_unredirected_header("JOB-TOKEN", os.environ["CI_JOB_TOKEN"])
    with urlopen(request, timeout=30) as response:
        data = response.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("The sample must be at most 5 MB.")
    return data


def run_quietly(command):
    result = subprocess.run(
        command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90
    )
    if result.returncode != 0:
        raise ValueError(f"{Path(command[0]).name} could not process the sample.")


def transcribe(cli, model, folder):
    files = json.loads(get_secure_file("?per_page=100"))
    matches = [entry for entry in files if entry["name"] in FILENAMES]
    if len(matches) != 1:
        raise ValueError("Upload exactly one clinics-voice-test.m4a, .mp3 or .wav to Secure Files.")

    sample = folder / "sample"
    wav = folder / "sample.wav"
    sample.write_bytes(get_secure_file(f"/{int(matches[0]['id'])}/download"))
    run_quietly([
        "ffmpeg", "-nostdin", "-v", "error", "-i", str(sample), "-map", "0:a:0",
        "-t", "16", "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", str(wav),
    ])
    with wave.open(str(wav), "rb") as audio:
        duration = audio.getnframes() / audio.getframerate()
        frames = array.array("h", audio.readframes(audio.getnframes()))
    if not 0 < duration <= 15:
        raise ValueError("Record a non-empty clip of 15 seconds or less.")
    rms = math.sqrt(sum(value * value for value in frames) / len(frames))
    if rms < 100:
        return "لم يُرصد صوت كافٍ. أعد التسجيل بالقرب من الميكروفون.\n"

    output = folder / "transcript"
    run_quietly([
        cli, "-m", model, "-f", str(wav), "-l", "ar", "-t", "2",
        "-ng", "-otxt", "-of", str(output),
    ])
    text = output.with_suffix(".txt").read_text(encoding="utf-8").strip()
    return (text or "لم يظهر نص. جرّب مقطعًا أوضح.") + "\n"


if __name__ == "__main__":
    try:
        with tempfile.TemporaryDirectory() as temp:
            result = transcribe(sys.argv[1], sys.argv[2], Path(temp))
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        raise SystemExit(f"Voice test failed: {error}") from None
    Path("voice-result.txt").write_text(result, encoding="utf-8")
    print("Open the voice-result.txt job artifact to view the result.")
