#!/usr/bin/env python3
# Port of LearnLayer/Resources/kokoro_speak.py @ main 2026-11-26.
"""LearnLayer's local English voice: Kokoro "af_heart", free, on this computer.
Started by src-tauri/src/kokoro.rs with the Kokoro venv's python: argv = model.onnx voices.bin.
Prints "ready" once loaded, then for each stdin line {"text": ..., "out": path} writes a wav
to path and prints "ok", or "err <reason>". Nothing leaves the machine."""
import json, sys

def main():
    import soundfile as sf
    from kokoro_onnx import Kokoro
    kokoro = Kokoro(sys.argv[1], sys.argv[2])
    print("ready", flush=True)
    for line in sys.stdin:
        try:
            request = json.loads(line)
            samples, rate = kokoro.create(request["text"], voice="af_heart", speed=1.0, lang="en-us")
            sf.write(request["out"], samples, rate)
            print("ok", flush=True)
        except Exception as error:  # one bad sentence must not stop the voice
            print("err " + str(error).replace("\n", " "), flush=True)

if __name__ == "__main__":
    main()
