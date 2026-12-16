#!/usr/bin/env python3
"""Prints duration, peak, RMS, spectral centroid and the most similar other
file (cosine similarity of a 24-band log spectrum + envelope shape) for each
sfx WAV, so near-duplicate sounds stand out without listening.

Usage: python3 tools/sfx_report.py [prefix ...]   (default: every file)
"""
import os
import sys
import wave

import numpy as np

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'apps', 'client', 'assets', 'sfx')


def load(path):
    with wave.open(path) as w:
        sr = w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), '<i2').astype(float) / 32768
    return x, sr


def features(x, sr):
    X = np.abs(np.fft.rfft(x * np.hanning(len(x)), 1 << int(np.ceil(np.log2(len(x) + 1)))))
    f = np.fft.rfftfreq((len(X) - 1) * 2, 1 / sr)
    centroid = float((f * X).sum() / (X.sum() + 1e-12))
    edges = np.geomspace(40, sr / 2, 25)
    bands = np.array([X[(f >= a) & (f < b)].sum() for a, b in zip(edges[:-1], edges[1:])])
    bands = np.log10(bands + 1e-6)
    bands -= bands.mean()
    # amplitude envelope, 16 points over the file (shape, not length)
    hop = max(1, len(x) // 16)
    envl = np.array([np.sqrt(np.mean(x[i * hop:(i + 1) * hop] ** 2) + 1e-12) for i in range(16)])
    envl = envl / (envl.max() + 1e-12)
    return centroid, np.concatenate([bands / (np.linalg.norm(bands) + 1e-12), envl / (np.linalg.norm(envl) + 1e-12) * 0.6])


def main():
    prefixes = sys.argv[1:]
    names = sorted(n[:-4] for n in os.listdir(DIR) if n.endswith('.wav'))
    rows = []
    total = 0
    for n in names:
        x, sr = load(os.path.join(DIR, n + '.wav'))
        total += os.path.getsize(os.path.join(DIR, n + '.wav'))
        cen, vec = features(x, sr)
        rows.append((n, len(x) / sr, np.abs(x).max(), np.sqrt(np.mean(x ** 2)), cen, vec))
    vecs = np.array([r[5] for r in rows])
    sim = vecs @ vecs.T / np.outer(np.linalg.norm(vecs, axis=1), np.linalg.norm(vecs, axis=1))
    print(f'{"name":16s} {"dur":>5s} {"peak":>6s} {"rms":>6s} {"centroid":>8s}  closest (sim)')
    for i, (n, d, pk, rms, cen, _) in enumerate(rows):
        if prefixes and not any(n.startswith(p) for p in prefixes):
            continue
        s = sim[i].copy()
        s[i] = -1
        k = int(np.argmax(s))
        print(f'{n:16s} {d:5.2f} {20 * np.log10(pk + 1e-12):6.1f} {20 * np.log10(rms + 1e-12):6.1f} {cen:8.0f}  {rows[k][0]} ({s[k]:.3f})')
    print(f'{len(rows)} files, {total / 1e6:.2f} MB')


if __name__ == '__main__':
    main()
