"""Run from landing/ with Python 3 and ffmpeg after replacing voice MP3s."""
from pathlib import Path
import array
import json
import subprocess

waves = {}
for path in sorted(Path('public/media/voices').glob('*.mp3')):
    pcm = subprocess.check_output(['ffmpeg', '-v', 'error', '-i', str(path),
                                   '-ac', '1', '-ar', '8000', '-f', 's16le', '-'])
    samples = array.array('h', pcm)
    # RMS every 25ms, normalised per recording and compressed for quiet syllables.
    levels = []
    for i in range(0, len(samples), 200):
        chunk = samples[i:i+200]
        levels.append((sum(x*x for x in chunk) / len(chunk)) ** .5)
    peak = max(levels) or 1
    waves[path.stem] = ''.join(format(round(15*(x/peak)**.65), 'x') for x in levels)
Path('src/components/voiceLevels.json').write_text(json.dumps(waves, indent=2)+'\n')
