"""Stillway's own music and place sounds, made from nothing but numbers. No samples, nobody else's tunes.
Usage: python3 scripts/assets/music.py <output folder>   (needs numpy, scipy and ffmpeg)"""
import sys, os, subprocess, numpy as np
from scipy.signal import fftconvolve, butter, sosfilt, sosfiltfilt
SR = 44100
rng = np.random.default_rng(7)
f = lambda n: 440 * 2 ** ((n - 69) / 12)
NAMES = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
def note(s):
    n = NAMES[s[0]]; s = s[1:]
    while s and s[0] in '#b': n += 1 if s[0] == '#' else -1; s = s[1:]
    return n + 12 * (int(s) + 1)
def lp(x, hz, order=2): return sosfilt(butter(order, min(hz, SR * .45), 'low', fs=SR, output='sos'), x, axis=-1)
def hp(x, hz, order=2): return sosfilt(butter(order, hz, 'high', fs=SR, output='sos'), x, axis=-1)
def bp(x, a, b, order=2): return sosfilt(butter(order, [a, b], 'band', fs=SR, output='sos'), x, axis=-1)

def piano(n, dur, vel=.6, soft=.5):
    """A felt piano: partials that die away at their own pace, two strings slightly apart, a small thump of felt."""
    hz = f(n); ring = min(7.5, 5.5 * (261 / hz) ** .35); L = int(SR * min(dur + 1.1, ring + .5)); t = np.arange(L) / SR
    y = np.zeros((2, L)); B = 2.2e-4 * (hz / 261) ** 1.2
    for k in range(1, int(min(18, 9000 / hz)) + 1):
        fk = hz * k * np.sqrt(1 + B * k * k)
        a = k ** -(1.25 + soft * .9) * np.exp(-k * (1 - vel) * .16) * (1 if k % 7 else .4)
        d = ring / (1 + .33 * (k - 1))
        env = .72 * np.exp(-t * 3.2 / d) + .28 * np.exp(-t * .9 / d)
        for c, det in ((0, -.35), (1, .35)):
            y[c] += a * env * np.sin(2 * np.pi * fk * (1 + det * 5.8e-4) * t + rng.uniform(0, .3) + k)
    rel = np.clip((dur + .95 - t) / .55, 0, 1) ** 1.5
    atk = np.clip(t / (.004 + .006 * soft), 0, 1)
    th = lp(rng.normal(0, 1, L), 420) * np.exp(-t * 55) * .22 * vel
    pan = np.clip((n - 60) / 60, -.35, .35)
    return (y * np.array([[1 - pan], [1 + pan]]) + th) * atk * rel * vel * .3

def pad(ns, dur, bright=900, vel=.3, attack=1.6):
    L = int(SR * (dur + 2.2)); t = np.arange(L) / SR; y = np.zeros((2, L))
    for n in ns:
        for i in range(5):
            det = (i - 2) * .0021 + rng.normal(0, .0003); hz = f(n) * (1 + det); ph = rng.uniform(0, 6.28)
            w = sum(np.sin(2 * np.pi * hz * k * t + ph * k) / k ** 1.35 for k in range(1, 9) if hz * k < 7000)
            p = .5 + .42 * np.sin(i * 2.4 + n); y += np.array([[1 - p], [p]]) * w
    env = np.clip(t / attack, 0, 1) ** 1.4 * np.clip((dur + 2.2 - t) / 2.2, 0, 1) ** 1.4
    return lp(y * env, bright) * vel * .055

def strings(ns, dur, vel=.4): 
    L = int(SR * (dur + 1.4)); t = np.arange(L) / SR; y = np.zeros((2, L))
    for n in ns:
        for i in range(4):
            vib = 1 + .0035 * np.sin(2 * np.pi * (4.7 + .25 * i) * t + i) * np.clip(t - .5, 0, 1); hz = f(n) * (1 + (i - 1.5) * .0016)
            ph = 2 * np.pi * np.cumsum(hz * vib) / SR; w = sum(np.sin(ph * k + i) / k for k in range(1, 13) if hz * k < 9000); p = .25 + .17 * i
            y += np.array([[1 - p], [p]]) * w
    env = np.clip(t / .55, 0, 1) ** 1.2 * np.clip((dur + 1.4 - t) / 1.4, 0, 1)
    return hp(lp(y * env, 2300), 150) * vel * .05

def pluck(n, dur, vel=.5):
    """A nylon string (a delay line that loses its brightness)."""
    N = int(SR / f(n)); L = int(SR * min(dur + 1.2, 3.2)); b = lp(rng.uniform(-1, 1, N), 3200); y = np.zeros(L); buf = b.copy(); g = .9965 - max(0, (n - 60)) * .0002
    for i in range(0, L, N):
        m = min(N, L - i); y[i:i + m] = buf[:m]; buf = g * (.5 * buf + .5 * np.roll(buf, 1))
    y *= np.exp(-np.arange(L) / SR * 1.1) * np.clip((L - np.arange(L)) / (SR * .1), 0, 1); p = .5 + .2 * np.sin(n)
    return np.array([y * (1 - p), y * p]) * vel * .9

def bass(n, dur, vel=.5):
    L = int(SR * (dur + .25)); t = np.arange(L) / SR; y = np.sin(2 * np.pi * f(n) * t) + .32 * np.sin(4 * np.pi * f(n) * t) + .08 * np.sin(6 * np.pi * f(n) * t)
    y *= np.clip(t / .012, 0, 1) * np.exp(-t * .8) * np.clip((dur + .25 - t) / .2, 0, 1); return np.array([y, y]) * vel * .3
def kick(vel=.6):
    t = np.arange(int(SR * .32)) / SR; y = np.sin(2 * np.pi * (48 * t + 3.4 * (1 - np.exp(-t * 34)))) * np.exp(-t * 13); return np.array([y, y]) * vel * .55
def brush(vel=.3, a=1800, b=7000, d=26):
    t = np.arange(int(SR * .25)) / SR; y = bp(rng.normal(0, 1, (2, len(t))), a, b) * np.exp(-t * d) * np.clip(t / .006, 0, 1); return y * vel * .3
def tom(n=43, vel=.6):
    t = np.arange(int(SR * .9)) / SR; y = np.sin(2 * np.pi * (f(n) * t + 1.6 * (1 - np.exp(-t * 22)))) * np.exp(-t * 5.5) + lp(rng.normal(0, 1, len(t)), 900) * np.exp(-t * 30) * .2; return np.array([y, y]) * vel * .4

class Song:
    def __init__(s, bpm, bars, beats=4): s.b = 60 / bpm; s.beats = beats; s.T = bars * beats * s.b; s.y = np.zeros((2, int(SR * (s.T + 12)))); s.bars = bars
    def put(s, at, y, human=.007):
        i = max(0, int(SR * (at * s.b + rng.normal(0, human)))); m = min(y.shape[1], s.y.shape[1] - i)
        if m > 0: s.y[:, i:i + m] += y[:, :m]
    def out(s, path, room=2.6, wet=.26, loud=-19):
        L = int(SR * room * 1.4); t = np.arange(L) / SR; ir = rng.normal(0, 1, (2, L)) * np.exp(-t * 6.9 / room); ir = hp(lp(ir, 3600), 220); ir[:, :int(.018 * SR)] *= .25; ir /= np.sqrt((ir ** 2).sum(1, keepdims=True))
        w = np.array([fftconvolve(s.y[c], ir[c])[:s.y.shape[1]] for c in (0, 1)]); y = s.y + w * wet * 1.6
        end = int(SR * (s.T + 5)); y = y[:, :end]; k = int(SR * 4.5); y[:, -k:] *= np.linspace(1, 0, k) ** 1.6; y = hp(y, 32); y = np.tanh(y / np.abs(y).max() * 1.25) / np.tanh(1.25) * .8
        save(y, path, loud)
def save(y, path, loud=-19):
    raw = (np.clip(y.T, -1, 1) * 32000).astype('<i2').tobytes()
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 's16le', '-ar', str(SR), '-ac', '2', '-i', '-', '-af', f'loudnorm=I={loud}:TP=-2:LRA=11', '-ar', '44100', '-c:a', 'aac', '-b:a', '128k', path], input=raw, check=True)
    print(os.path.basename(path), round(y.shape[1] / SR, 1), 's', os.path.getsize(path) // 1024, 'KB')

def window(o):  # quiet piano in D, lots of space
    s = Song(58, 20); prog = [('D2', 'A2 F#3 A3 D4'), ('B1', 'F#2 D3 F#3 B3'), ('G1', 'D2 B2 D3 G3'), ('A1', 'E2 C#3 E3 A3'), ('F#1', 'C#2 A2 C#3 F#3'), ('G1', 'D2 B2 D3 A3'), ('E2', 'B2 G3 B3 D4'), ('A1', 'E2 D3 E3 A3')]
    tune = {1: 'F#5:1.5 E5:.5 D5:2', 2: 'A4:1 D5:1 F#5:2', 3: 'G5:1.5 F#5:.5 D5:2', 4: 'E5:3', 5: 'A5:1.5 F#5:.5 E5:1 C#5:1', 6: 'D5:1 B4:1 D5:2', 7: 'G5:2 F#5:1 E5:1', 8: 'E5:4', 10: 'A5:1.5 B5:.5 F#5:2', 11: 'G5:1 A5:1 D5:2', 12: 'C#5:2 E5:2', 13: 'F#5:1.5 E5:.5 C#5:2', 14: 'B4:1 D5:1 G5:2', 15: 'F#5:2 E5:2', 16: 'D5:4', 17: 'F#5:4', 18: 'D5:4'}
    for b in range(20):
        r, ch = prog[b % 8] if b < 18 else ('D2', 'A2 F#3 A3 D4'); at = b * 4; dyn = .42 + .12 * np.sin(b / 19 * np.pi)
        s.put(at, piano(note(r), 3.6 * s.b, dyn, .8))
        for i, n in enumerate(ch.split()):
            if b == 19: s.put(at + i * .3, piano(note(n), 4 * s.b, .3, .9)); continue
            for rep in (0, 2) if b >= 8 else (0,): s.put(at + .5 + i * .5 + rep * (1 if rep else 0), piano(note(n), (3.4 - i * .4) * s.b, dyn * (.62 - .05 * i - .1 * (rep > 0)), .85)) if not (rep and i > 1) else None
        if 8 <= b < 18: s.put(at, pad([note(r) + 24, note(ch.split()[1]) + 12], 4 * s.b, 750, .5))
        t = 0
        for m in tune.get(b, '').split(): n, d = m.split(':'); s.put(at + t, piano(note(n), float(d) * s.b * 1.1, dyn + .12, .6)); t += float(d)
    s.out(o + '/window.m4a', 3.4, .34, -21)

def kitchen(o):  # warm, slow three-four in F
    s = Song(76, 28, 3); prog = ['F2 C3 A3 E4', 'D2 A2 F3 C4', 'Bb1 F2 D3 A3', 'C2 G2 E3 Bb3', 'A1 E2 C3 G3', 'D2 A2 F3 E4', 'G1 D2 Bb2 F3', 'C2 G2 D3 E3']
    tune = {4: 'C5:2 A4:1', 5: 'F5:2 E5:1', 6: 'D5:3', 7: 'E5:1 D5:1 C5:1', 8: 'A5:2 G5:1', 9: 'F5:1 E5:1 D5:1', 10: 'F5:2 D5:1', 11: 'C5:3', 12: 'C5:1 E5:1 G5:1', 13: 'A5:2 F5:1', 14: 'G5:1 F5:1 D5:1', 15: 'E5:3', 16: 'A5:2 C6:1', 17: 'A5:1 G5:1 F5:1', 18: 'D5:2 F5:1', 19: 'G5:3', 20: 'E5:2 C5:1', 21: 'D5:1 F5:1 A5:1', 22: 'Bb5:2 A5:1', 23: 'G5:3', 24: 'F5:3', 25: 'C5:3', 26: 'A4:3'}
    for b in range(28):
        ns = [note(x) for x in prog[b % 8].split()] if b < 27 else [note(x) for x in 'F2 C3 A3 C4'.split()]; at = b * 3
        s.put(at, pluck(ns[0], 3 * s.b, .55)); s.put(at, bass(ns[0] if ns[0] > 33 else ns[0] + 12, 2.6 * s.b, .25))
        for i, k in enumerate((1, 2, 3, 2, 1)): s.put(at + .5 + i * .5, pluck(ns[k], 1.4 * s.b, .34 + .05 * (i == 1)))
        s.put(at, pad([ns[1] + 12, ns[2], ns[3]], 3 * s.b, 850, .42 + .25 * (12 <= b < 24)))
        t = 0
        for m in tune.get(b, '').split(): n, d = m.split(':'); s.put(at + t, piano(note(n) - (12 if b < 12 else 0), float(d) * s.b, .44, .8)); t += float(d)
    s.out(o + '/kitchen.m4a', 2.0, .24, -20)

def walking(o):  # calm but going somewhere, G
    s = Song(92, 28); prog = ['G2 D3 B3 G4', 'E2 B2 G3 E4', 'C2 G2 E3 D4', 'D2 A2 F#3 E4'] * 2 + ['A2 E3 C4 G4', 'B1 F#2 D3 A3', 'C2 G2 E3 B3', 'D2 A2 G3 A3']
    tune = {8: 'D5:1.5 B4:.5 G4:2', 9: 'B4:1 E5:1 D5:2', 10: 'E5:1.5 D5:.5 G4:2', 11: 'A4:4', 12: 'D5:1.5 G5:.5 B4:2', 13: 'E5:1 G5:1 D5:2', 14: 'C5:1 E5:1 G5:2', 15: 'F#5:4', 16: 'G5:1.5 E5:.5 C5:2', 17: 'F#5:1 D5:1 B4:2', 18: 'E5:1 G5:1 B5:2', 19: 'A5:4', 20: 'D5:1.5 B4:.5 G4:2', 21: 'B4:1 E5:1 G5:2', 22: 'E5:2 D5:2', 23: 'A4:4', 24: 'G4:4', 25: 'B4:4'}
    for b in range(28):
        ns = [note(x) for x in prog[b % 12].split()] if b < 27 else [note(x) for x in 'G2 D3 B3 G4'.split()]; at = b * 4
        if b == 27:
            for i, n in enumerate(ns): s.put(at + i * .12, piano(n, 4 * s.b, .4, .8))
            break
        for i, k in enumerate((1, 2, 3, 2, 1, 3, 2, 3)): s.put(at + i * .5, piano(ns[k], .9 * s.b, .3 + .07 * (i in (0, 3, 6)), .85))
        s.put(at, bass(ns[0], 1.8 * s.b, .42)); s.put(at + 2.5, bass(ns[0], 1.2 * s.b, .3))
        if b >= 4:
            for q in (0, 2): s.put(at + q, kick(.32))
            for q in range(8): s.put(at + q * .5, brush(.12 + .08 * (q % 2 == 0) + .1 * (q in (2, 6)), 2500, 8000, 40))
        if b >= 12: s.put(at, pad([ns[1] + 12, ns[2], ns[3]], 4 * s.b, 950, .45))
        t = 0
        for m in tune.get(b, '').split(): n, d = m.split(':'); s.put(at + t, piano(note(n), float(d) * s.b, .52, .5)); t += float(d)
    s.out(o + '/walking.m4a', 1.7, .2, -19)

def morning(o):  # hopeful, grows, in Eb
    s = Song(84, 28); prog = ['Eb2 Bb2 G3 Eb4', 'C2 G2 Eb3 Bb3', 'Ab1 Eb2 C3 G3', 'Bb1 F2 D3 F3']; prog2 = ['Ab1 Eb2 C3 G3', 'Bb1 F2 D3 Bb3', 'G1 D2 Bb2 G3', 'C2 G2 Eb3 D4']
    tune = {4: 'G4:1 Bb4:1 Eb5:2', 5: 'D5:1 C5:1 Bb4:2', 6: 'C5:1 Eb5:1 G5:2', 7: 'F5:4', 8: 'G5:1.5 F5:.5 Eb5:2', 9: 'D5:1 Eb5:1 G5:2', 10: 'C5:1 Eb5:1 Ab5:2', 11: 'G5:2 F5:2', 12: 'Eb5:1 G5:1 C6:2', 13: 'Bb5:2 F5:2', 14: 'G5:1.5 Bb5:.5 D5:2', 15: 'Eb5:4', 16: 'Eb5:1 G5:1 C6:2', 17: 'D6:2 Bb5:2', 18: 'G5:1 Bb5:1 D6:2', 19: 'Eb6:4', 20: 'G5:1.5 F5:.5 Eb5:2', 21: 'D5:1 Eb5:1 G5:2', 22: 'C5:2 Eb5:2', 23: 'F5:4', 24: 'G5:4', 25: 'Eb5:4'}
    for b in range(28):
        p = prog2 if 12 <= b < 20 else prog; ns = [note(x) for x in p[b % 4].split()] if b < 27 else [note(x) for x in prog[0].split()]; at = b * 4; g = min(1, b / 14) if b < 20 else max(.35, 1 - (b - 20) / 7)
        s.put(at, piano(ns[0], 3.8 * s.b, .35 + .2 * g, .7)); 
        if b < 27:
            for i in range(8): s.put(at + i * .5, piano(ns[(1, 2, 3, 2)[i % 4]] + (12 if g > .8 and i % 4 == 2 else 0), .8 * s.b, .24 + .16 * g + .05 * (i % 4 == 0), .75))
        if b >= 6: s.put(at, strings([ns[1] + 12, ns[2] + 12, ns[3] + 12], 4 * s.b, .25 + .5 * g))
        s.put(at, pad([ns[1] + 12, ns[2]], 4 * s.b, 700 + 700 * g, .4))
        if b >= 10 and b < 26: s.put(at, bass(ns[0] + (12 if ns[0] < 33 else 0), 3.7 * s.b, .45 * g))
        if 12 <= b < 20:
            for q in (0, 2, 3.5): s.put(at + q, kick(.4))
            for q in range(8): s.put(at + q * .5, brush(.16 + .1 * (q % 4 == 2), 3000, 9000, 34))
        t = 0
        for m in tune.get(b, '').split(): n, d = m.split(':'); s.put(at + t, piano(note(n), float(d) * s.b, .42 + .22 * g, .45)); t += float(d)
    s.out(o + '/morning.m4a', 2.6, .28, -18)

def saturday(o):  # light, plucked, skipping, in A
    s = Song(112, 32); prog = ['A2 E3 C#4 E4', 'F#2 C#3 A3 E4', 'D2 A2 F#3 D4', 'E2 B2 G#3 D4']; prog2 = ['D2 A2 F#3 C#4', 'E2 B2 G#3 B3', 'C#2 G#2 E3 B3', 'F#2 C#3 A3 C#4']
    tune = {4: 'E5:.5 C#5:.5 A4:1 E5:.5 F#5:.5 E5:1', 5: 'C#5:.5 E5:.5 A5:1 G#5:.5 E5:.5 C#5:1', 6: 'D5:.5 F#5:.5 A5:1 F#5:1 D5:1', 7: 'E5:1.5 D5:.5 B4:2', 8: 'E5:.5 C#5:.5 A4:1 E5:.5 F#5:.5 A5:1', 9: 'G#5:.5 E5:.5 C#5:1 E5:2', 10: 'F#5:.5 A5:.5 D6:1 C#6:.5 A5:.5 F#5:1', 11: 'E5:1 G#5:1 B5:2', 12: 'A5:1 F#5:1 D5:2', 13: 'B5:1 G#5:1 E5:2', 14: 'G#5:1 E5:1 C#5:2', 15: 'A5:2 C#6:2', 16: 'A5:.5 B5:.5 C#6:1 A5:1 F#5:1', 17: 'B5:.5 C#6:.5 B5:1 G#5:2', 18: 'E5:.5 G#5:.5 B5:1 G#5:1 E5:1', 19: 'F#5:1 E5:1 C#5:2'}
    for k in range(4, 12): tune[k + 16] = tune[k]
    tune[28] = 'E5:2 C#5:2'; tune[29] = 'A4:4'
    for b in range(32):
        p = prog2 if 12 <= b < 20 else prog; ns = [note(x) for x in p[b % 4].split()] if b < 31 else [note(x) for x in prog[0].split()]; at = b * 4
        if b == 31:
            for i, n in enumerate(ns): s.put(at + i * .05, pluck(n + 12, 3, .5))
            break
        for q in (.5, 1.5, 2.5, 3.5): 
            for i, k in enumerate((1, 2, 3)): s.put(at + q + i * .02, pluck(ns[k] + 12, .5 * s.b, .24))
        for q in (0, 1, 2, 3): s.put(at + q, pluck(ns[0] + (0 if q % 2 == 0 else 7) + 12, .7 * s.b, .4))
        s.put(at, bass(ns[0] + 12 if ns[0] < 38 else ns[0], .9 * s.b, .4)); s.put(at + 2, bass(ns[0] + (12 if ns[0] < 38 else 0) , .9 * s.b, .34))
        if b >= 4:
            for q in (0, 2): s.put(at + q, kick(.42))
            for q in (1, 3): s.put(at + q, brush(.55, 1500, 6500, 22))
            for q in range(8): s.put(at + q * .5 + (.05 if q % 2 else 0), brush(.13, 5000, 11000, 60))
        if b >= 12: s.put(at, pad([ns[1] + 12, ns[2] + 12], 4 * s.b, 1100, .28))
        t = 0
        for m in tune.get(b, '').split(): n, d = m.split(':'); (s.put(at + t, piano(note(n), float(d) * s.b * .8, .5, .35)), s.put(at + t, pluck(note(n), float(d) * s.b, .2))); t += float(d)
    s.out(o + '/saturday.m4a', 1.1, .15, -18)

def ridge(o):  # wide and strong, D minor to F
    s = Song(72, 26); prog = ['D2 A2 F3 A3', 'Bb1 F2 D3 A3', 'F1 C2 A2 G3', 'C2 G2 E3 G3']
    tune = {6: 'A4:3 G4:1', 7: 'F4:4', 8: 'C5:3 A4:1', 9: 'G4:4', 10: 'D5:3 C5:1', 11: 'A4:2 F5:2', 12: 'E5:3 C5:1', 13: 'E5:4', 14: 'A5:3 G5:1', 15: 'F5:2 D5:2', 16: 'C6:3 A5:1', 17: 'G5:4', 18: 'A5:2 D6:2', 19: 'F5:3 D5:1', 20: 'C5:2 A5:2', 21: 'G5:4', 22: 'F5:4', 23: 'D5:4'}
    for b in range(26):
        ns = [note(x) for x in prog[b % 4].split()] if b < 25 else [note(x) for x in 'D2 A2 D3 A3'.split()]; at = b * 4; g = min(1, .25 + b / 15) if b < 22 else .45
        s.put(at, pad([ns[0] + 12, ns[1] + 12, ns[2], ns[3]], 4 * s.b, 500 + 900 * g, .7)); s.put(at, bass(ns[0] + (12 if ns[0] < 31 else 0), 3.9 * s.b, .5 * g + .15))
        if b >= 2: s.put(at, strings([ns[1] + 12, ns[2] + 12, ns[3] + 12], 4 * s.b, .8 * g))
        if b >= 6 and b < 25:
            for i in range(8): s.put(at + i * .5, piano(ns[(1, 3, 2, 3)[i % 4]] + 12, .7 * s.b, .2 + .14 * g, .8))
        if 10 <= b < 22:
            for q, v in ((0, .8), (1.5, .4), (2, .6), (3, .4), (3.5, .5)): s.put(at + q, tom(38 if q != 3.5 else 43, v * g))
        t = 0
        for m in tune.get(b, '').split(): n, d = m.split(':'); (s.put(at + t, strings([note(n)], float(d) * s.b, .9 * g)), s.put(at + t, piano(note(n), float(d) * s.b, .5 * g + .1, .4))); t += float(d)
    s.out(o + '/ridge.m4a', 3.2, .3, -18)

def places(o):
    N = SR * 24; t = np.arange(N) / SR; W = lambda: rng.normal(0, 1, (2, N))
    slow = lambda hz, lo=0, hi=1: lo + (hi - lo) * (lambda x: (x - x.min()) / (x.max() - x.min()))(sosfiltfilt(butter(2, hz, 'low', fs=100, output='sos'), rng.normal(0, 1, N // 441 + 1))).repeat(441)[:N]
    def loop(y): k = SR * 3; w = np.linspace(0, 1, k); z = y[:, k:].copy(); z[:, -k:] = z[:, -k:] * np.sqrt(1 - w) + y[:, :k] * np.sqrt(w); return z / np.abs(z).max() * .7
    def drops(n, a, b, d, v): 
        y = np.zeros((2, N))
        for i in rng.integers(0, N - 4000, n): L = int(SR * d); tt = np.arange(L) / SR; p = rng.uniform(.1, .9); y[:, i:i + L] += np.array([[1 - p], [p]]) * np.sin(2 * np.pi * rng.uniform(a, b) * tt) * np.exp(-tt * 5 / d) * v * rng.uniform(.2, 1)
        return y
    save(loop(bp(W(), 500, 7500, 1) * .35 + lp(W(), 350) * .5 + drops(2600, 1400, 5200, .012, .7)), o + '/place-rain.m4a', -26)
    y = np.zeros((2, N)); 
    for a, b in ((180, 420), (380, 760), (700, 1500)): y += bp(W(), a, b) * slow(.18, .1, 1) * (300 / a) ** .5
    save(loop(y + lp(W(), 160) * .7), o + '/place-wind.m4a', -27)
    sw = np.clip(np.sin(2 * np.pi * t / 8 - 1.2), -.2, 1) + .25; save(loop(lp(W(), 900) * sw * .9 + bp(W(), 1200, 6500, 1) * np.clip(np.sin(2 * np.pi * t / 8 - 1.9), 0, 1) ** 2 * .5 + lp(W(), 220) * .5), o + '/place-waves.m4a', -25)
    save(loop(lp(W(), 260) * .6 + bp(W(), 400, 1500) * .08 * slow(.6, .4, 1) + drops(320, 900, 4200, .006, 2.4) + drops(60, 300, 900, .02, 1.4)), o + '/place-fire.m4a', -27)
    cr = np.zeros((2, N)); 
    for k, (hz, rate, p) in enumerate(((4300, 2.7, .3), (4650, 3.3, .75), (3900, 2.1, .5))): pulse = (np.sin(2 * np.pi * 34 * t) > 0) * (np.sin(2 * np.pi * rate * t + k) > .35) * slow(.1, .3, 1); cr += np.array([[1 - p], [p]]) * np.sin(2 * np.pi * hz * t) * lp(pulse, 300) * .12
    save(loop(cr + lp(W(), 300) * .12), o + '/place-night.m4a', -30)
    y = lp(W(), 420) * .8 * slow(.3, .7, 1) + bp(W(), 700, 2600) * .1
    for k in np.arange(.4, 23, 1.55):
        for d, v in ((0, 1), (.17, .8), (.62, .55), (.79, .45)): i = int((k + d) * SR); L = min(int(SR * .12), N - i); tt = np.arange(L) / SR; y[:, i:i + L] += (np.sin(2 * np.pi * 92 * tt) + bp(rng.normal(0, 1, L), 300, 1800) * .6) * np.exp(-tt * 38) * v * 1.1
    save(loop(y), o + '/place-train.m4a', -27)
    save(loop(lp(W(), 240) + bp(W(), 90, 130) * .6), o + '/place-room.m4a', -34)
    y = lp(W(), 500) * .1 + bp(W(), 2000, 6000) * .012
    for _ in range(46):
        i = int(rng.uniform(0, 22) * SR); p = rng.uniform(.1, .9); base = rng.uniform(2300, 4600); amp = rng.uniform(.04, .16)
        for j in range(rng.integers(2, 7)):
            L = int(SR * rng.uniform(.05, .13)); 
            if i + L > N: break
            tt = np.arange(L) / L; ph = 2 * np.pi * np.cumsum(base * (1 + rng.uniform(-.12, .2) * np.sin(np.pi * tt * rng.integers(1, 3)))) / SR; y[:, i:i + L] += np.array([[1 - p], [p]]) * np.sin(ph) * np.sin(np.pi * tt) ** 1.5 * amp; i += L + int(SR * rng.uniform(.03, .12))
    save(loop(y), o + '/place-birds.m4a', -30)

if __name__ == '__main__':
    o = sys.argv[1]; os.makedirs(o, exist_ok=True); which = sys.argv[2:] or ['window', 'kitchen', 'walking', 'morning', 'saturday', 'ridge', 'places']
    for w in which: rng = np.random.default_rng(7); globals()[w](o)
