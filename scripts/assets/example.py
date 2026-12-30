"""Pictures and voice of the example film. Usage: example.py <graded pictures> <kokoro folder> <output>"""
import sys, json, re, subprocess, numpy as np
from PIL import Image
src, kok, out = sys.argv[1:4]
use = {1: '1', 2: '2', 3: '3', 4: '4', 5: 'lake', 6: '6', 7: '7', 8: '8', 9: '9', 10: '10', 11: '11', 12: '12'}
for n, k in use.items():
    im = Image.open(f'{src}/{k}.jpg').convert('RGB')
    if im.width > 2200: im = im.resize((2200, round(im.height * 2200 / im.width)), Image.LANCZOS)
    im.save(f'{out}/scene-{n:02d}.jpg', quality=88, optimize=True, progressive=False)
from kokoro_onnx import Kokoro
K = Kokoro(f'{kok}/kokoro-v1.0.onnx', f'{kok}/voices-v1.0.bin')
swift = open('Packages/StillwayKit/Sources/StillwayKit/Example.swift').read()
lines = re.findall(r'words: "([^"]+)"', swift)
assert len(lines) == 12
voice, times = 'am_michael', {}
for n, text in enumerate(lines, 1):
    parts = re.findall(r'[^.?!]+[.?!]+', text); y = []; t = 0; words = []; sr = 24000
    for i, p in enumerate(parts):
        a, sr = K.create(p.strip().replace('’', "'"), voice=voice, speed=.88, lang='en-us')
        loud = np.where(np.abs(a) > .012)[0]; a = a[max(0, loud[0] - 600):loud[-1] + 1800]
        w = p.split(); k = np.array([len(x) + 2 + (2 if x.endswith(',') else 0) for x in w], float); d = len(a) / sr; at = t + .02
        for x, l in zip(w, k / k.sum() * (d - .08)): words.append({'text': x, 'at': round(at, 3), 'length': round(l, 3)}); at += l
        y.append(a); t += d
        if i < len(parts) - 1: g = .62; y.append(np.zeros(int(g * sr))); t += g
    y = np.concatenate(y); assert [x['text'] for x in words] == text.split()
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 's16le', '-ar', str(sr), '-ac', '1', '-i', '-', '-af', 'highpass=f=70,loudnorm=I=-17:TP=-1.5:LRA=9', '-ar', '44100', '-c:a', 'aac', '-b:a', '96k', f'{out}/voice-{n:02d}.m4a'], input=(np.clip(y, -1, 1) * 32000).astype('<i2').tobytes(), check=True)
    times[f'voice-{n:02d}.m4a'] = {'length': round(len(y) / sr, 3), 'words': words}
json.dump(times, open(f'{out}/voice.json', 'w'), ensure_ascii=False)
print({k: v['length'] for k, v in times.items()}, sum(v['length'] for v in times.values()))
