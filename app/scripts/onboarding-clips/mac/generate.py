#!/usr/bin/env python3
"""Generates the onboarding voice clips (m4a/aac) into LearnLayer/Resources/OnboardingClips.

  generate.py en                      Kokoro "af_heart", local, free (needs kokoro_onnx).
  generate.py pt --cost-cap 0.45      ElevenLabs Flash v2.5 via OpenRouter, voice Joana (pt-PT).

The OpenRouter key is read from the Keychain (service LearnLayer.OpenRouter) inside this
script; it is never an argument and never written anywhere. Existing clips are skipped, so a
rerun never pays twice. Every paid call is appended to --spend-log.
"""
import argparse, json, os, subprocess, sys, tempfile, urllib.request, urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "LearnLayer", "Resources", "OnboardingClips")
MODEL, VOICE, RATE = "elevenlabs/eleven-flash-v2.5", "nJ5NFqyKb8kn9JBPmo6i", 20.0 / 1_000_000
KOKORO = os.environ.get("KOKORO_MODELS", "/Users/dinissantos/Documents/Projetos/nexo-voice-experiments/kokoro-en-compare/models/")

def to_m4a(src, dst):
    subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", src, dst], check=True)

def keychain_key():
    r = subprocess.run(["security", "find-generic-password", "-s", "LearnLayer.OpenRouter", "-a", "api-key", "-w"],
                       capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout.strip():
        sys.exit("no OpenRouter key in the Keychain")
    return r.stdout.strip()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("lang", choices=["en", "pt"])
    ap.add_argument("--cost-cap", type=float, required=False)
    ap.add_argument("--spend-log")
    args = ap.parse_args()
    lines = json.load(open(os.path.join(HERE, "lines.json")))
    os.makedirs(OUT, exist_ok=True)
    todo = [(k, v[args.lang]) for k, v in lines.items()
            if not os.path.exists(os.path.join(OUT, f"onboarding_{k}_{args.lang}.m4a"))]
    if not todo:
        print("nothing to do"); return
    if args.lang == "pt":
        chars = sum(len(t) for _, t in todo)
        estimate = chars * RATE
        print(f"pt: {len(todo)} clips, {chars} characters, estimate ${estimate:.4f}")
        if args.cost_cap is None: sys.exit("--cost-cap is required for paid calls")
        if estimate > args.cost_cap: sys.exit(f"estimate over the cap {args.cost_cap}")
        key, spent = keychain_key(), 0.0
        for k, text in todo:
            cost = len(text) * RATE
            if spent + cost > args.cost_cap: sys.exit("cost cap reached")
            body = {"model": MODEL, "input": text, "voice": VOICE, "response_format": "mp3",
                    "provider": {"options": {"elevenlabs": {"language_code": "pt"}}}}
            req = urllib.request.Request("https://openrouter.ai/api/v1/audio/speech", json.dumps(body).encode(),
                {"Authorization": "Bearer " + key, "Content-Type": "application/json", "X-Title": "LearnLayer"})
            try:
                data = urllib.request.urlopen(req, timeout=60).read()
            except urllib.error.HTTPError as e:
                sys.exit(f"{k}: HTTP {e.code} {e.read()[:300]!r}")
            spent += cost
            if args.spend_log:
                with open(args.spend_log, "a") as f:
                    f.write(f"{k} chars={len(text)} model={MODEL} voice=Joana cost=${cost:.5f} total=${spent:.5f}\n")
            with tempfile.NamedTemporaryFile(suffix=".mp3") as tmp:
                tmp.write(data); tmp.flush()
                to_m4a(tmp.name, os.path.join(OUT, f"onboarding_{k}_pt.m4a"))
            print("ok", k)
    else:
        import soundfile as sf
        from kokoro_onnx import Kokoro
        kk = Kokoro(KOKORO + "kokoro-v1.0.onnx", KOKORO + "voices-v1.0.bin")
        for k, text in todo:
            samples, sr = kk.create(text, voice="af_heart", speed=1.0, lang="en-us")
            with tempfile.NamedTemporaryFile(suffix=".wav") as tmp:
                sf.write(tmp.name, samples, sr)
                to_m4a(tmp.name, os.path.join(OUT, f"onboarding_{k}_en.m4a"))
            print("ok", k)

main()
