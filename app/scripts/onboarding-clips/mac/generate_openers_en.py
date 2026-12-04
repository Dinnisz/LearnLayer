#!/usr/bin/env python3
"""English opener clips: Kokoro "af_heart", local and free, into LearnLayer/Resources/OpenerClips/en.
Lines mirror VoiceTutorOpener (English): every intent x 3 variants, point 1...8. Existing clips are skipped."""
import os, re, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "LearnLayer", "Resources", "OpenerClips", "en")
KOKORO = os.environ.get("KOKORO_MODELS", "/Users/dinissantos/Documents/Projetos/nexo-voice-experiments/kokoro-en-compare/models/")
lines = []
for n in range(1, 9):
    lines += [f"Let's go to point {n}.", f"Right, point {n}.", f"OK, point {n}."]
lines += ["Let's go to the last point.", "Right, the last point.", "OK, the last point.",
          "Here's just a hint.", "Let me give you a hint.", "Just a hint, then.",
          "Let me explain it another way.", "Let's try it another way.", "Let me put it differently.",
          "Let's take a look.", "Let's get into it.", "So, let's see.",
          "Good question, let's see.", "Good question.", "Let's look at that."]
def name(l):
    return "opener-en-" + "-".join(p for p in re.sub(r"[^a-z0-9]", "-", l.lower()).split("-") if p)
import soundfile as sf
from kokoro_onnx import Kokoro
kk = Kokoro(KOKORO + "kokoro-v1.0.onnx", KOKORO + "voices-v1.0.bin")
os.makedirs(OUT, exist_ok=True)
for l in lines:
    dst = os.path.join(OUT, name(l) + ".m4a")
    if os.path.exists(dst): continue
    samples, sr = kk.create(l, voice="af_heart", speed=1.0, lang="en-us")
    with tempfile.NamedTemporaryFile(suffix=".wav") as tmp:
        sf.write(tmp.name, samples, sr)
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", tmp.name, dst], check=True)
    print("ok", name(l))
