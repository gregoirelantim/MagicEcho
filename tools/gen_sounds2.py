#!/usr/bin/env python3
"""Magic Echo sound design v2: one cast sound per ability per hero, hero
impacts, and the core game / UI effects (original synthesis, CC0).

Usage: python3 tools/gen_sounds2.py [name ...]  ->  apps/client/assets/sfx/*.wav
       python3 tools/gen_sounds2.py --list

Files: h<hero>_<slot>.wav (slot basic, s1, s2, s3, ult, form), h<hero>_hit.wav
(basic attack impact) and h<hero>_hit2.wav (spell / ultimate impact), plus
the core names shared with gen_sounds.py (this script owns them now; the
older script still makes the music and the remaining effects).

Engine: TPT state-variable filters (swept, resonant), FFT band shaping,
poly-BLEP oscillators, FM and ring modulation, Karplus-Strong strings, modal
partials (metal / glass / wood / bells), formant voices (growl, howl,
whisper, horn), granular crackle / rustle / rattle, tanh saturation and a
small Schroeder reverb. Every sound is layered (transient + body + tail),
low-passed against hiss and peak-normalised to -1 dBFS. numpy only;
deterministic (each sound seeds its own RNG from its name).
"""
import os
import sys
import wave
import zlib

import numpy as np

SR = 22050
PEAK = 10 ** (-1 / 20)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'apps', 'client', 'assets', 'sfx')
R = np.random.default_rng(0)


# ===================================================================== core

def N(d):
    return max(1, int(round(SR * d)))


def tt(d):
    return np.arange(N(d)) / SR


def bc(v, n):
    return np.array(np.broadcast_to(np.asarray(v, dtype=float), (n,)))


def nz(x, v=1.0):
    m = np.max(np.abs(x)) if len(x) else 0
    return x * (v / m) if m > 1e-12 else x


def fit(x, n):
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def at(x, t):
    return np.concatenate([np.zeros(N(t)), x]) if t > 0 else x


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def j(v, amt=0.01):
    """Random detune / jitter of a value (richness between layers)."""
    return v * (1 + R.uniform(-amt, amt))


# ---------------------------------------------------------------- envelopes

def perc(d, a=0.002, tau=0.1):
    t = tt(d)
    e = np.exp(-np.maximum(t - a, 0) / tau)
    if a > 0:
        e *= np.sin(np.clip(t / a, 0, 1) * np.pi / 2)
    return e


def swell(d, peak=0.5, a_pow=2.0, r_pow=1.5):
    u = np.linspace(0, 1, N(d))
    p = min(max(peak, 1e-3), 0.999)
    return np.where(u < p, (u / p) ** a_pow, np.clip((1 - u) / (1 - p), 0, 1) ** r_pow)


def adsr(d, a=0.01, dc=0.1, s=0.6, r=0.2):
    n = N(d)
    an, dn, rn = N(a), N(dc), N(r)
    sn = max(0, n - an - dn - rn)
    e = np.concatenate([np.linspace(0, 1, an), np.linspace(1, s, dn), np.full(sn, s), np.linspace(s, 0, rn)])
    return fit(e, n)


def ramp(d, v0, v1, curve=1.0):
    u = np.linspace(0, 1, N(d)) ** curve
    if v0 > 0 and v1 > 0:
        return v0 * (v1 / v0) ** u
    return v0 + (v1 - v0) * u


def seg(d, pts):
    """Exponential curve through (fraction, value) points."""
    u = np.linspace(0, 1, N(d))
    return np.exp(np.interp(u, [p[0] for p in pts], np.log([p[1] for p in pts])))


def lfo_noise(d, rate):
    """Smooth random modulation in [-1, 1] (cosine-interpolated points)."""
    n = N(d)
    k = max(2, int(d * rate) + 2)
    pts = R.uniform(-1, 1, k)
    x = np.linspace(0, k - 1.001, n)
    i = x.astype(int)
    fr = (1 - np.cos(np.pi * (x - i))) / 2
    return pts[i] * (1 - fr) + pts[i + 1] * fr


def flicker(d, rate=18, depth=0.6):
    return 1 - depth * 0.5 * (1 + lfo_noise(d, rate))


# -------------------------------------------------------------- oscillators

def cyc(freq, n, ph=0.0):
    return np.cumsum(bc(freq, n)) / SR + ph


def sine(freq, d, ph=0.0):
    return np.sin(2 * np.pi * cyc(freq, N(d), ph))


def _blep(t, dt):
    out = np.zeros_like(t)
    m = t < dt
    u = t[m] / dt[m]
    out[m] = 2 * u - u * u - 1
    m = t > 1 - dt
    u = (t[m] - 1) / dt[m]
    out[m] = u * u + 2 * u + 1
    return out


def saw(freq, d, ph=None):
    n = N(d)
    dt = bc(freq, n) / SR
    t = (np.cumsum(dt) + (R.uniform() if ph is None else ph)) % 1
    return 2 * t - 1 - _blep(t, dt)


def square(freq, d, pw=0.5, ph=None):
    n = N(d)
    dt = bc(freq, n) / SR
    t = (np.cumsum(dt) + (R.uniform() if ph is None else ph)) % 1
    return np.where(t < pw, 1.0, -1.0) + _blep(t, dt) - _blep((t + 1 - pw) % 1, dt)


def fm(fc, ratio, index, d, fb_ratio=None):
    """Two-operator FM; `index` may be an envelope array."""
    n = N(d)
    f = bc(fc, n)
    mod = bc(index, n) * np.sin(2 * np.pi * cyc(f * ratio, n))
    return np.sin(2 * np.pi * cyc(f, n) + mod)


def fmbell(f, d, ratio=1.4, index=2.0, tau=0.3, itau=None):
    t = tt(d)
    idx = index * np.exp(-t / (itau or tau * 0.4))
    return fm(f, ratio, idx, d) * np.exp(-t / tau) * np.clip(t / 0.002, 0, 1)


# ----------------------------------------------------------- noise, filters

def fftband(x, lo=None, hi=None, order=2, slope=0.0):
    """Zero-phase Butterworth-like band shaping (+ optional spectral tilt,
    slope -1 pink / -2 brown). Padded so nothing wraps around."""
    n = len(x)
    m = 1 << int(np.ceil(np.log2(n + 4096)))
    X = np.fft.rfft(x, m)
    f = np.fft.rfftfreq(m, 1 / SR)
    f[0] = 1e-3
    H = np.ones_like(f)
    if hi:
        H /= np.sqrt(1 + (f / hi) ** (2 * order))
    if lo:
        H /= np.sqrt(1 + (lo / f) ** (2 * order))
    if slope:
        H *= (np.maximum(f, 30) / 1000) ** (slope / 2)
    return np.fft.irfft(X * H, m)[:n]


def noise(d, lo=None, hi=None, slope=0.0, order=2):
    return nz(fftband(R.standard_normal(N(d)), lo, hi, order, slope))


def svf(x, fc, q=0.707, mode='lp'):
    """Topology-preserving state-variable filter, per-sample cutoff / Q."""
    n = len(x)
    fc = np.clip(bc(fc, n), 20, SR * 0.45)
    k = 1 / bc(q, n)
    g = np.tan(np.pi * fc / SR)
    a1 = 1 / (1 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    xs, A1, A2, A3 = x.tolist(), a1.tolist(), a2.tolist(), a3.tolist()
    lpo = [0.0] * n
    bpo = [0.0] * n
    ic1 = ic2 = 0.0
    for i in range(n):
        v3 = xs[i] - ic2
        v1 = A1[i] * ic1 + A2[i] * v3
        v2 = ic2 + A2[i] * ic1 + A3[i] * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        lpo[i] = v2
        bpo[i] = v1
    lpa, bpa = np.array(lpo), np.array(bpo)
    if mode == 'lp':
        return lpa
    if mode == 'bp':
        return bpa * k  # unity gain at fc
    return x - k * bpa - lpa


def bp(x, fc, q=1.0):
    return svf(x, fc, q, 'bp')


def lp(x, fc, q=0.707):
    return svf(x, fc, q, 'lp')


def hp(x, fc, q=0.707):
    return svf(x, fc, q, 'hp')


# ------------------------------------------------------------------ effects

def sat(x, drive=2.0):
    return nz(np.tanh(drive * nz(x)))


def ring(x, f):
    return x * np.sin(2 * np.pi * cyc(f, len(x)))


def _comb(x, D, g):
    y = x.copy()
    for k in range(D, len(y), D):
        e = min(k + D, len(y))
        y[k:e] += g * y[k - D:e - D]
    return y


def _allpass(x, D, g):
    y = -g * x
    y[D:] += x[:-D]
    for k in range(D, len(y), D):
        e = min(k + D, len(y))
        y[k:e] += g * y[k - D:e - D]
    return y


def rev(x, wet=0.2, rt=0.8, size=1.0, damp=4200, pre=0.012):
    """Schroeder reverb: 6 combs (RT60 `rt`) -> damping -> 2 all-passes.
    The wet signal is matched to the dry RMS, so `wet` is a true ratio."""
    n = len(x) + N(min(rt * 1.1, 2.2))
    xx = fit(x, n)
    src = np.zeros(n)
    p = N(pre)
    src[p:] = xx[:n - p]
    acc = np.zeros(n)
    for dl in (0.0297, 0.0371, 0.0411, 0.0437, 0.0313, 0.0353):
        D = max(1, int(dl * size * SR))
        acc += _comb(src, D, 10 ** (-3 * D / (rt * SR)))
    acc = fftband(acc, 200, damp, 1)
    for dl, g in ((0.0050, 0.7), (0.0017, 0.7)):
        acc = _allpass(acc, max(1, int(dl * SR)), g)
    rd = np.sqrt(np.mean(xx ** 2)) + 1e-12
    rw = np.sqrt(np.mean(acc ** 2)) + 1e-12
    return xx * (1 - wet * 0.5) + acc * (rd / rw) * wet


# ========================================================== building blocks

METAL = [1, 2.76, 5.40, 8.93, 13.34]
GLASS = [1, 2.32, 4.25, 6.63, 9.38]
WOOD = [1, 2.57, 4.21, 6.73]
MARIMBA = [1, 3.93, 9.24]
BELL = [0.5, 1, 1.19, 1.56, 2.0, 2.51, 3.01]


def modal(f, ratios, taus, amps, d, jitter=0.004):
    t = tt(d)
    out = np.zeros(len(t))
    for r, tau, a in zip(ratios, taus, amps):
        ff = f * r * (1 + R.uniform(-jitter, jitter))
        if ff > SR * 0.42:
            continue
        out += a * np.sin(2 * np.pi * ff * t) * np.exp(-t / tau)
    return nz(out * np.clip(t / 0.0008, 0, 1))


def metal(f, d=0.4, tau=0.2, bright=0.7):
    k = len(METAL)
    return modal(f, METAL, [tau / (1 + 0.5 * i) for i in range(k)], [bright ** i for i in range(k)], d, 0.012)


def glass(f, d=0.4, tau=0.15):
    return modal(f, GLASS, [tau / (1 + 0.4 * i) for i in range(5)], [1, 0.6, 0.45, 0.3, 0.2], d)


def wood(f, d=0.15, tau=0.03):
    body = modal(f, WOOD, [tau / (1 + 1.2 * i) for i in range(4)], [1, 0.5, 0.3, 0.15], d, 0.02)
    return nz(mix(body, click(0.004, f * 1.5, 5000) * 0.35))


def marimba(f, d=0.5, tau=0.18):
    return modal(f, MARIMBA, [tau, tau * 0.25, tau * 0.08], [1, 0.35, 0.12], d)


def bell(f, d=1.2, tau=0.6):
    return modal(f, BELL, [tau * 1.4, tau, tau * 0.8, tau * 0.6, tau * 0.5, tau * 0.4, tau * 0.3],
                 [0.6, 1, 0.5, 0.35, 0.4, 0.2, 0.15], d, 0.003)


def click(d=0.005, lo=1500, hi=7000):
    """Sharp transient: a few ms of band-limited noise."""
    return nz(noise(d + 0.004, lo, hi)[:N(d)] * perc(d, 0.0003, d / 4))


def thump(f0=150, f1=50, d=0.3, tau=0.08, drive=1.5, drop=0.03):
    """Kick-like body: fast pitch drop, saturated so phones hear harmonics."""
    t = tt(d)
    f = f1 + (f0 - f1) * np.exp(-t / drop)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau) * np.clip(t / 0.0015, 0, 1)
    return sat(x, drive) if drive > 0 else nz(x)


def swoosh(d=0.3, f0=500, fpk=2200, f1=800, q=1.2, peak=0.45, slope=0.0, a_pow=2.0, r_pow=1.5):
    """Air swing: noise through a resonant band-pass sweeping f0 -> fpk -> f1,
    loudest at `peak` (fraction of d)."""
    fc = seg(d, [(0, f0), (peak, fpk), (1, f1)])
    return nz(bp(noise(d, 60, 9000, slope), fc, q) * swell(d, peak, a_pow, r_pow))


def blade(d=0.2, f0=1400, fpk=4500, f1=2200, q=4.0, peak=0.4):
    """Thin blade swish: whistling resonant layer over an airy one."""
    return nz(mix(swoosh(d, f0, fpk, f1, q, peak) * 0.8, swoosh(d, f0 * 0.5, fpk * 0.55, f1 * 0.5, 0.8, peak, -0.5) * 0.6))


def heavy_swing(d=0.4, f0=140, fpk=700, f1=220, peak=0.5):
    """Wide low whoosh of a hammer / axe / flail."""
    return nz(mix(swoosh(d, f0, fpk, f1, 0.9, peak, -1.2) * 1.0,
                  swoosh(d, j(f0 * 3, .05), fpk * 2.4, f1 * 3, 2.5, peak * 1.05, -0.5) * 0.35))


def riser(d, f0=300, f1=3000, q=1.5, a_pow=2.5):
    """Reverse-whoosh build-up."""
    fc = ramp(d, f0, f1, 1.5)
    return nz(bp(noise(d, 60, 8000, -0.5), fc, q) * swell(d, 0.94, a_pow, 0.6))


def grains(d, rate, glen=(0.002, 0.008), lo=1000, hi=5000, power=2.0, env=None, order=2):
    """Granular texture: `rate` random noise bursts per second."""
    n = N(d)
    out = np.zeros(n)
    for _ in range(R.poisson(max(rate * d, 0.5))):
        m = N(R.uniform(*glen))
        s = int(R.integers(0, max(1, n - m)))
        a = R.uniform(0.05, 1) ** power * (1 if R.random() < 0.5 else -1)
        g = R.standard_normal(m) * np.exp(-np.arange(m) / (m / 4)) * a
        out[s:s + m] += g[:n - s]
    out = fftband(out, lo, hi, order)
    if env is not None:
        out = out * fit(env, n)
    return nz(out)


def crackle(d, rate=120, lo=1200, hi=5000, env=None):
    return grains(d, rate, (0.0005, 0.003), lo, hi, 2.5, env)


def rustle(d, rate=300, lo=900, hi=5500, env=None):
    return grains(d, rate, (0.003, 0.025), lo, hi, 1.4, env)


def gravel(d, rate=250, lo=180, hi=2200, env=None):
    return grains(d, rate, (0.003, 0.016), lo, hi, 1.8, env)


def tinkles(d, count, lo, hi, tau=(0.02, 0.08), kind='glass', spread=None, env_t=None):
    """Randomly timed small struck pings (ice shards, coins, debris)."""
    out = np.zeros(N(d))
    for i in range(count):
        t0 = R.exponential(spread) if spread else R.uniform(0, d * 0.8)
        t0 = min(t0, d * 0.85)
        f = R.uniform(lo, hi)
        ta = R.uniform(*tau)
        pd = min(ta * 5, d - t0)
        if pd <= 0.005:
            continue
        if kind == 'glass':
            p = modal(f, GLASS[:3], [ta, ta * 0.6, ta * 0.4], [1, 0.5, 0.3], pd)
        elif kind == 'metal':
            p = modal(f, METAL[:4], [ta, ta * 0.7, ta * 0.5, ta * 0.4], [1, 0.6, 0.4, 0.25], pd, 0.02)
        else:
            p = modal(f, WOOD[:3], [ta, ta * 0.5, ta * 0.3], [1, 0.4, 0.2], pd, 0.02)
        a = R.uniform(0.3, 1)
        out = mix(out, at(p * a, t0))
    return nz(fit(out, N(d)))


def shatter(d=0.5, count=16, lo=1800, hi=6000):
    shards = tinkles(d, count, lo, hi, (0.015, 0.07), 'glass', spread=0.035)
    burst = noise(d, 1200, 6500) * perc(d, 0.0005, 0.025)
    crunch = crackle(d, 500, 1500, 6000, perc(d, 0.001, 0.06))
    return nz(mix(shards * 0.8, burst * 0.6, crunch * 0.5))


def rattle(d, rate=150, lo=1600, hi=4800, env=None, tau=(0.004, 0.015)):
    """Chain links: dense tiny metallic clinks + a low clatter layer."""
    n = N(d)
    out = np.zeros(n)
    for _ in range(R.poisson(max(rate * d, 1))):
        t0 = R.uniform(0, d * 0.95)
        ta = R.uniform(*tau)
        f = R.uniform(lo, hi)
        pd = min(ta * 6, d - t0)
        if pd <= 0.003:
            continue
        p = modal(f, [1, 2.43, 3.87], [ta, ta * 0.6, ta * 0.4], [1, 0.5, 0.3], pd, 0.03)
        out = mix(out, at(p * R.uniform(0.2, 1), t0))
    out = fit(out, n)
    clatter = grains(d, rate * 0.8, (0.002, 0.006), 500, 2500, 1.5)
    out = nz(out) + clatter * 0.35
    if env is not None:
        out = out * fit(env, n)
    return nz(out)


def boom(d=0.8, tau=0.25, bright=2500, sub=70, drive=2.5):
    body = lp(noise(d, 40, 9000, -0.5), ramp(d, bright, 120, 0.4), 0.9) * perc(d, 0.002, tau)
    s = thump(sub * 2.2, sub * 0.7, d, tau * 1.2, 1.0, 0.04)
    return sat(mix(nz(body) * 1.1, s), drive)


def fire_roar(d, lo=120, hi=1600, rate=16, depth=0.6):
    return sat(noise(d, lo, hi, -1) * flicker(d, rate, depth), 1.6)


def pluck(f, d, t60=0.3, bright=0.6):
    """Karplus-Strong string (bows, crossbows)."""
    P = max(2, int(round(SR / f)))
    n = N(d)
    decay = 10 ** (-3 / (f * t60))
    exc = R.uniform(-1, 1, P)
    for _ in range(int((1 - bright) * 5)):
        exc = 0.5 * (exc + np.roll(exc, 1))
    z = np.zeros(n + P + 2)
    z[1:P + 1] = exc
    for k in range(P + 1, len(z), P):
        e = min(k + P, len(z))
        z[k:e] = decay * 0.5 * (z[k - P:e - P] + z[k - P - 1:e - P - 1])
    return nz(z[1:n + 1])


VOWELS = {
    'a': [(800, 1.0, 5), (1150, 0.55, 7), (2800, 0.22, 9)],
    'o': [(450, 1.0, 5), (800, 0.5, 7), (2830, 0.12, 9)],
    'u': [(325, 1.0, 5), (700, 0.3, 7), (2530, 0.08, 9)],
    'e': [(400, 1.0, 5), (1700, 0.45, 9), (2600, 0.25, 10)],
    'i': [(270, 1.0, 5), (2100, 0.35, 10), (3000, 0.25, 12)],
    'r': [(560, 1.0, 3.5), (980, 0.7, 4.5), (2350, 0.25, 6)],
}


def formant(x, v0, v1=None, qmul=1.0):
    d = len(x) / SR
    out = np.zeros(len(x))
    for (f0, g, q), (f1, _, _) in zip(VOWELS[v0], VOWELS[v1 or v0]):
        out += g * bp(x, ramp(d, f0, f1), q * qmul)
    return nz(out)


def growl(d, f0=110, f1=90, v0='r', v1=None, rough=0.6, breath=0.3):
    f = ramp(d, f0, f1) * (1 + 0.04 * lfo_noise(d, 9))
    src = saw(f, d) + 0.6 * saw(f * 0.5, d)
    src = src * (1 + rough * lfo_noise(d, 38)) + breath * noise(d, 300, 5000)
    return sat(formant(src, v0, v1), 2.2)


def howl(d, f0=320, f1=540, f2=430, v0='u', v1='o'):
    t = tt(d)
    f = seg(d, [(0, f0), (0.3, f1), (0.8, f2), (1, f2 * 0.82)]) * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t))
    src = saw(f, d) * 0.6 + sine(f, d) * 0.5 + 0.12 * noise(d, 500, 4000)
    return nz(formant(src, v0, v1) * adsr(d, 0.12, 0.2, 0.8, d * 0.35))


def whisper(d, v0='a', v1='i'):
    x = noise(d, 300, 6000)
    return nz(formant(x, v0, v1, 2.0) + 0.25 * noise(d, 2500, 5000))


def horn(d, f=233, scoop=0.1):
    t = tt(d)
    e = adsr(d, 0.06, 0.15, 0.75, d * 0.35)
    fr = f * (1 - scoop * np.exp(-t / 0.06)) * (1 + 0.004 * np.sin(2 * np.pi * 5 * t))
    src = saw(fr, d) + 0.5 * saw(fr * 1.004, d) + 0.3 * square(fr * 0.5, d)
    x = lp(src, 350 + 2400 * e ** 1.5, 1.1) * e
    return nz(x + 0.3 * bp(x, 1100, 2))


def creak(d, r0=40, r1=90, fcs=(520, 1250, 2300), q=12, jitter=0.25):
    """Stick-slip creak (wood, bow draw, rope, spring)."""
    n = N(d)
    x = np.zeros(n)
    rates = ramp(d, r0, r1)
    pos = 0.0
    while pos < n - 1:
        i = int(pos)
        x[i] += R.uniform(0.4, 1)
        pos += SR / rates[i] * (1 + R.uniform(-jitter, jitter))
    out = np.zeros(n)
    for k, fc in enumerate(fcs):
        out += bp(x, fc * (1 + 0.04 * lfo_noise(d, 3)), q) / (1 + k * 0.6)
    return nz(out)


def servo(d, f0=500, f1=1300, gear=34):
    t = tt(d)
    f = ramp(d, f0, f1, 0.7)
    x = square(f, d, 0.3)
    x = bp(x, f * 2, 3.5) + 0.4 * bp(x, f * 4.1, 6)
    return nz(x * (0.75 + 0.25 * np.sin(2 * np.pi * gear * t)))


def gunpop(d=0.25, tone=1.0):
    crack = click(0.004, 1200, 8000)
    body = noise(d, 100, 3200 * tone) * perc(d, 0.0004, 0.016)
    punch = thump(180 * tone, 60, d, 0.035, 1.0, 0.01)
    x = sat(mix(crack * 0.9, body, punch * 0.9), 4.0)
    return nz(rev(x, 0.3, rt=0.3, size=0.45, damp=3500, pre=0.004))


def drone(d, f, voices=3, det=0.006, ratio=2.0, index=0.8):
    out = np.zeros(N(d))
    for i in range(voices):
        out += fm(f * (1 + det * (i - (voices - 1) / 2)), ratio, index, d)
    return nz(out)


def zip_(d=0.15, f0=3500, f1=1600, q=5):
    """Projectile zip moving away (doppler-ish falling band)."""
    return nz(bp(noise(d, 300, 8000), ramp(d, f0, f1), q) * swell(d, 0.12, 1.0, 1.8))


def knock(d, f=900, tau=0.02, q=1.2):
    """Mid-range body (what a phone speaker actually plays of an impact)."""
    return nz(bp(noise(d, 100, 6000), f, q) * perc(d, 0.0005, tau))


def finish(x, hpf=55, lpf=9000, glue=1.3, maxd=1.5):
    """Band-limit (no rumble, no hiss), glue, trim the tail below -42 dB,
    cap the length (long fade if cut), peak-normalise to -1 dBFS."""
    x = fftband(np.asarray(x, dtype=float), hpf, lpf, 2)
    if glue:
        x = np.tanh(glue * nz(x))
    w = N(0.01)
    a = np.abs(x)
    env = np.convolve(a, np.ones(w) / w, 'same')
    nzi = np.nonzero(env > env.max() * 10 ** (-42 / 20))[0]
    if len(nzi):
        x = x[: nzi[-1] + 1]
    cut = len(x) > N(maxd)
    x = x[:N(maxd)].copy()
    n = len(x)
    fo = min(N(0.2) if cut else N(0.03), n // 3)
    x[:N(0.001)] *= np.linspace(0, 1, N(0.001))
    if fo:
        x[-fo:] *= np.linspace(1, 0, fo) ** 2
    return nz(x, PEAK)


def max_len(name):
    if name.endswith('_ult'):
        return 1.6
    if name.endswith('_hit2'):
        return 0.6
    if name.endswith('_hit'):
        return 0.35
    if name.endswith(('_basic', '_form')):
        return 0.45
    if name.startswith('h'):
        return 0.8
    return {'kill': 1.2, 'death': 1.4, 'respawn': 1.4, 'level_up': 1.1, 'explosion': 1.2, 'meteor': 0.6}.get(name, 1.0)


# ================================================================== sounds

SOUNDS = {}


def sfx(name, glue=1.3, lpf=9000):
    def deco(fn):
        SOUNDS[name] = (fn, glue, lpf)
        return fn
    return deco


# ------------------------------------------------- 0 Pyra, fire mage

@sfx('h0_basic')  # Boule de feu
def _():
    d = 0.38
    return mix(thump(300, 110, 0.12, 0.025, 2) * 0.45,
               swoosh(0.34, 380, 2600, 900, 0.9, 0.22, -0.5) * flicker(0.34, 25, 0.5),
               fire_roar(d, 150, 1400, 22) * swell(d, 0.15, 1, 2) * 0.6,
               crackle(d, 70, 1500, 4500, perc(d, 0.02, 0.12)) * 0.3)


@sfx('h0_s1')  # Traînée ardente: dash leaving fire
def _():
    d = 0.52
    return rev(mix(swoosh(d, 220, 1500, 380, 0.7, 0.33, -1) * flicker(d, 30, 0.8),
                   fire_roar(d, 70, 800, 20, 0.8) * swell(d, 0.3, 1.5, 1.2) * 0.85,
                   crackle(d, 320, 1400, 4200, swell(d, 0.6, 1, 1)) * 0.55,
                   thump(180, 70, 0.2, 0.05) * 0.35), 0.12, 0.5)


@sfx('h0_s2')  # Nova: charge 0.7 s then circle blast (blast = hit2)
def _():
    d = 0.66
    hum = fm(ramp(d, 110, 240, 2), 2.0, ramp(d, 0.5, 4), d) * swell(d, 0.92, 2.2, 3)
    return mix(riser(d, 250, 3200, 1.2) * 0.8 * flicker(d, 20, 0.4), hum * 0.5,
               crackle(d, 260, 1500, 5000, swell(d, 0.9, 2, 2)) * 0.35,
               at(fire_roar(0.18, 200, 2500, 30) * perc(0.18, 0.005, 0.05), 0.6) * 0.5)


@sfx('h0_s3')  # Orbe de cendres: slow piercing orb
def _():
    d = 0.6
    t = tt(d)
    wub = (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t))
    body = (sine(ramp(d, 120, 88), d) + 0.5 * sine(ramp(d, 240, 176), d)) * wub * swell(d, 0.12, 1, 1.5)
    return mix(thump(220, 80, 0.2, 0.05, 2) * 0.5, sat(body, 1.8) * 0.6,
               fire_roar(d, 80, 800, 10) * wub * swell(d, 0.2, 1, 1.3) * 0.7,
               crackle(d, 45, 2000, 5000, swell(d, 0.4, 1, 1)) * 0.35)


@sfx('h0_ult')  # Pluie de météores
def _():
    d = 1.5
    sky = swoosh(1.0, 3000, 1400, 220, 0.8, 0.55, -0.8)
    rumble = noise(d, 30, 220, -1) * swell(d, 0.45, 1.5, 1.2)
    booms = mix(at(boom(0.6, 0.18, 2200, 60) * 1.0, 0.78), at(boom(0.5, 0.14, 1800, 70) * 0.6, 1.0),
                at(boom(0.45, 0.12, 2600, 80) * 0.45, 1.18))
    return rev(mix(sky * 0.8, fire_roar(1.2, 90, 1500, 12) * swell(1.2, 0.6, 1.5, 1) * 0.6, rumble * 0.6, booms,
                   at(crackle(0.7, 200, 1500, 4500, perc(0.7, 0.01, 0.3)), 0.8) * 0.4), 0.3, 1.5)


@sfx('h0_hit')
def _():
    d = 0.32
    return mix(boom(d, 0.07, 3500, 90, 2) * 0.8, crackle(d, 150, 1500, 4500, perc(d, 0.002, 0.1)) * 0.45,
               lp(noise(d), ramp(d, 1500, 300), 1.5) * perc(d, 0.003, 0.06) * 0.6)


@sfx('h0_hit2')
def _():
    d = 0.65
    return rev(mix(boom(d, 0.16, 3000, 60, 3), fire_roar(d, 120, 1800, 18) * perc(d, 0.01, 0.2) * 0.7,
                   crackle(d, 220, 1500, 4500, perc(d, 0.01, 0.25)) * 0.45), 0.15, 0.7)


# ------------------------------------------------- 1 Glacius, ice knight

@sfx('h1_basic')  # Éclat de glace
def _():
    d = 0.3
    return mix(click(0.004, 2500, 7000) * 0.5, blade(0.2, 1800, 5200, 2600, 4.5, 0.35) * 0.6,
               tinkles(d, 4, 2400, 5200, (0.03, 0.07), spread=0.03) * 0.5,
               fmbell(j(2093, .02), d, 1.41, 2.5, 0.06) * 0.3, thump(500, 250, 0.06, 0.015, 1.5) * 0.25)


@sfx('h1_s1')  # Mur de glace: ice forms, slab lands
def _():
    d = 0.7
    t = tt(d)
    grind = noise(d, 300, 2500) * (0.6 + 0.4 * lfo_noise(d, 60)) * swell(d, 0.35, 1.5, 2)
    return rev(mix(crackle(d, 320, 1800, 6000, swell(d, 0.55, 1.2, 1.5)) * 0.6, grind * 0.35,
                   at(thump(160, 55, 0.45, 0.12, 2.5), 0.08) * 0.8, at(gravel(0.3, 300, 300, 2000, perc(0.3, 0.002, 0.08)), 0.08) * 0.4,
                   tinkles(d, 10, 1600, 4600, (0.04, 0.12)) * 0.4), 0.15, 0.7)


@sfx('h1_s2')  # Gel: freezing cone
def _():
    d = 0.52
    chord = mix(fmbell(1318, d, 2.0, 1.0, 0.25), fmbell(j(1976, .01), d, 2.0, 1.0, 0.22)) * swell(d, 0.25, 1, 1)
    return rev(mix(swoosh(d, 500, 2200, 900, 0.5, 0.18, -0.8) * 0.9, noise(d, 250, 1500, -1) * swell(d, 0.2, 1.5, 2) * 0.5,
                   crackle(d, 260, 1500, 4500, swell(d, 0.5, 1, 1.5)) * 0.3,
                   tinkles(d, 7, 2600, 4800, (0.02, 0.06)) * 0.25, chord * 0.3), 0.2, 0.8)


@sfx('h1_s3')  # Lance de givre: heavy precise throw
def _():
    d = 0.48
    t = tt(d)
    sing = fm(ramp(d, 1320, 1180) * (1 + 0.008 * np.sin(2 * np.pi * 7 * t)), 1.5, 1.4 * np.exp(-t / 0.12), d) * np.exp(-t / 0.22)
    crack = mix(crackle(0.06, 900, 1200, 4500, perc(0.06, 0.001, 0.015)), thump(400, 180, 0.06, 0.015, 2.5) * 0.7)
    return mix(crack * 0.6, swoosh(0.3, 200, 1000, 400, 1.2, 0.3, -1) * 0.6, at(sing, 0.02) * 0.9,
               at(metal(2480, 0.3, 0.08, 0.5), 0.02) * 0.2)


@sfx('h1_ult')  # Tombeau de givre
def _():
    d = 1.4
    chord = mix(*[at(fmbell(f, 1.1, 2.0, 1.4, 0.6), 0.05 + i * 0.05) for i, f in enumerate([1318, 1568, 1976, 2637])])
    return rev(mix(thump(120, 40, 0.8, 0.3, 3), boom(0.9, 0.25, 1500, 55) * 0.7,
                   crackle(1.1, 500, 1800, 6000, perc(1.1, 0.005, 0.45)) * 0.5,
                   tinkles(1.2, 24, 1800, 5500, (0.04, 0.15), spread=0.25) * 0.45, chord * 0.35), 0.35, 1.6)


@sfx('h1_hit')
def _():
    d = 0.25
    return mix(crackle(d, 650, 1000, 4500, perc(d, 0.001, 0.05)) * 0.8, thump(320, 150, 0.12, 0.03, 2.5) * 0.7,
               knock(d, 1300, 0.02, 2) * 0.5, tinkles(d, 3, 2800, 5200, (0.02, 0.05), spread=0.02) * 0.3)


@sfx('h1_hit2')
def _():
    d = 0.5
    return rev(mix(shatter(d, 18, 2000, 6000), thump(200, 70, 0.3, 0.06, 2.5) * 0.7,
                   crackle(0.2, 800, 1200, 4500, perc(0.2, 0.001, 0.05)) * 0.4), 0.15, 0.6)


# ------------------------------------------------- 2 Sylve, nature dryad

@sfx('h2_basic')  # Épine: thorn shot
def _():
    d = 0.24
    return mix(wood(780, 0.1, 0.025) * 0.7, swoosh(0.2, 1300, 3100, 2000, 6, 0.3) * 0.55,
               rustle(0.14, 400, 1200, 5000, perc(0.14, 0.005, 0.04)) * 0.35)


@sfx('h2_s1')  # Racines: roots erupt along a line
def _():
    d = 0.72
    return rev(mix(creak(0.55, 35, 70, (480, 1100, 2100), 10) * swell(0.55, 0.5, 1, 1) * 0.6,
                   gravel(d, 350, 150, 1500, swell(d, 0.3, 1, 1.5)) * 0.6,
                   noise(d, 30, 220, -1) * swell(d, 0.3, 1.2, 1.5) * 0.5,
                   rustle(d, 250, 900, 4500, swell(d, 0.5, 1, 1)) * 0.3,
                   thump(130, 50, 0.3, 0.08, 2) * 0.5), 0.15, 0.6)


@sfx('h2_s2')  # Floraison: healing bloom + bush
def _():
    d = 0.85
    notes = mix(*[at(marimba(j(f, .003), 0.5, 0.2), i * 0.07) for i, f in enumerate([523, 659, 784, 1046])])
    air = (fm(1046, 2.0, 0.6, d) + fm(1318, 2.0, 0.6, d)) * swell(d, 0.4, 1.5, 1.5)
    pad = (sine(262, d) + 0.6 * sine(392, d)) * swell(d, 0.45, 1.5, 1.5)
    return rev(mix(rustle(d, 400, 700, 3200, swell(d, 0.35, 1, 1.5)) * 0.3, notes * 0.85, air * 0.12, pad * 0.25), 0.3, 1.0)


@sfx('h2_s3', glue=2.2)  # Ronces: brambles burst after 0.5 s
def _():
    d = 0.6
    snaps = mix(*[at(wood(j(1700, .15), 0.06, 0.008), t) * a for t, a in ((0.36, 1), (0.41, 0.7), (0.47, 0.8), (0.52, 0.5))])
    return mix(rustle(d, 450, 900, 4500, swell(d, 0.7, 2, 1.5)) * 0.5, swoosh(0.45, 400, 2400, 900, 1.2, 0.85) * 0.4,
               snaps * 0.6, at(crackle(0.2, 300, 1000, 4000, perc(0.2, 0.001, 0.06)), 0.36) * 0.5)


@sfx('h2_ult')  # Forme sauvage: beast transformation
def _():
    d = 1.3
    roar = growl(1.0, 150, 95, 'a', 'o', 0.6) * adsr(1.0, 0.12, 0.2, 0.8, 0.45)
    return rev(mix(thump(120, 45, 0.4, 0.12, 2.5) * 0.6, at(roar, 0.08) * 0.8,
                   rustle(d, 600, 900, 5000, perc(d, 0.01, 0.35)) * 0.4, swoosh(0.6, 200, 1500, 300, 0.8, 0.3, -1) * 0.4), 0.3, 1.2)


@sfx('h2_form')  # Griffes: leap + claw swipe (wild form)
def _():
    d = 0.34
    claws = mix(*[at(blade(0.07, 1800, 4200, 2200, 3, 0.4), t) for t in (0.08, 0.11, 0.14)])
    rip = bp(noise(0.08, 200, 5000), ramp(0.08, 2500, 900), 1.5) * perc(0.08, 0.002, 0.025)
    return mix(swoosh(0.18, 250, 900, 350, 0.9, 0.5, -1) * 0.35, claws * 0.6, at(rip, 0.09) * 0.5,
               growl(0.3, 200, 130, 'a', 'r', 0.9) * adsr(0.3, 0.015, 0.08, 0.7, 0.12) * 0.75)


@sfx('h2_hit')
def _():
    d = 0.2
    return mix(wood(420, d, 0.03) * 0.8, rustle(0.12, 900, 1500, 5000, perc(0.12, 0.001, 0.03)) * 0.4,
               thump(220, 110, 0.12, 0.025, 2) * 0.4)


@sfx('h2_hit2')
def _():
    d = 0.45
    return rev(mix(wood(300, 0.25, 0.04) * 0.6, wood(650, 0.15, 0.02) * 0.4,
                   crackle(0.25, 260, 900, 3800, perc(0.25, 0.001, 0.06)) * 0.5, thump(150, 60, 0.3, 0.07, 2.5) * 0.7,
                   rustle(d, 600, 1200, 5000, perc(d, 0.005, 0.12)) * 0.4), 0.12, 0.5)


# ------------------------------------------------- 3 Umbra, shadow assassin

@sfx('h3_basic')  # Lame d'ombre: quick melee slash
def _():
    d = 0.24
    t = tt(d)
    sub = sine(ramp(d, 130, 60), d) * swell(d, 0.3, 1, 2)
    return mix(blade(0.18, 1500, 5000, 2500, 5, 0.35), sub * 0.4, whisper(d, 'i', 'a') * swell(d, 0.25, 1, 2) * 0.2)


@sfx('h3_s1')  # Pas de l'ombre: blink behind
def _():
    d = 0.42
    dark = ring(noise(0.3, 400, 2400), 160) * swell(0.3, 0.8, 2, 1)
    return mix(riser(0.26, 600, 3600, 2.5) * 0.7, whisper(d, 'u', 'a') * swell(d, 0.45, 1.5, 2) * 0.4,
               dark * 0.3, at(thump(160, 45, 0.18, 0.05, 2), 0.24) * 0.6, at(click(0.004, 800, 4000), 0.25) * 0.3)


@sfx('h3_s2')  # Voile: fade into stealth
def _():
    d = 0.85
    voices = fit(mix(whisper(d, 'a', 'u'), at(whisper(d - 0.06, 'i', 'o'), 0.06) * 0.7, at(whisper(d - 0.1, 'e', 'u'), 0.1) * 0.5), N(d))
    low = lp(saw(55, d), 300) * swell(d, 0.3, 1, 1.5)
    dissolve = lp(noise(d, 200, 7000), ramp(d, 4500, 350), 2) * swell(d, 0.1, 1, 1)
    return rev(mix(voices * swell(d, 0.25, 1.2, 1.8) * 0.55, low * 0.35, dissolve * 0.4), 0.4, 1.2)


@sfx('h3_s3')  # Kunaï du néant: very fast thrown blade
def _():
    d = 0.32
    tail = ring(noise(0.2, 800, 3000), 230) * perc(0.2, 0.01, 0.05)
    sub = sine(ramp(0.2, 220, 90), 0.2) * swell(0.2, 0.2, 1, 2)
    return mix(click(0.004, 1500, 5000) * 0.4, metal(1650, d, 0.07, 0.45) * 0.35,
               blade(0.14, 900, 3200, 1500, 7, 0.25) * 0.8, at(tail, 0.02) * 0.45, sub * 0.35)


@sfx('h3_ult')  # Marque fatale
def _():
    d = 1.4
    t = tt(d)
    toll = bell(110, 1.3, 0.55)
    toll = toll * 0.7 + ring(toll, 37) * 0.3
    sub = sine(45, d) * (0.7 + 0.3 * np.sin(2 * np.pi * 3 * t)) * swell(d, 0.3, 1, 1.5)
    chorus = mix(whisper(1.0, 'a', 'o'), at(whisper(0.9, 'i', 'u'), 0.1)) * swell(1.0, 0.4, 1.5, 1.5)
    return rev(mix(riser(0.25, 300, 2500, 2) * 0.5, at(toll, 0.22), at(thump(110, 35, 0.6, 0.2, 3), 0.22) * 0.7,
                   sub * 0.4, at(chorus, 0.2) * 0.35), 0.4, 1.8)


@sfx('h3_hit')
def _():
    d = 0.2
    return mix(click(0.003, 2500, 7000) * 0.6, noise(d, 2500, 6000) * perc(d, 0.0005, 0.02) * 0.5,
               thump(180, 90, 0.14, 0.04, 2) * 0.6, noise(d, 100, 900) * perc(d, 0.001, 0.03) * 0.4)


@sfx('h3_hit2')
def _():
    d = 0.5
    shim = ring(noise(d, 1000, 3000), 230) * perc(d, 0.002, 0.1)
    return rev(mix(boom(d, 0.12, 900, 50, 3) * 0.9, shim * 0.4, whisper(d, 'a', 'u') * perc(d, 0.02, 0.15) * 0.25,
                   click(0.004, 1500, 5000) * 0.4), 0.2, 0.9)


# ------------------------------------------------- 4 Brann, dwarf tank

@sfx('h4_basic')  # Coup de marteau
def _():
    d = 0.4
    return mix(heavy_swing(d, 120, 600, 200, 0.55), rattle(0.3, 50, 1200, 3000) * swell(0.3, 0.4, 1, 1) * 0.15)


@sfx('h4_s1')  # Charge runique: stomping charge
def _():
    d = 0.68
    steps = mix(*[at(mix(thump(110, 50, 0.16, 0.05, 2.5), gravel(0.12, 400, 200, 1800, perc(0.12, 0.001, 0.03)) * 0.4) * a, t)
                  for t, a in ((0, 0.6), (0.16, 0.8), (0.31, 1.0))])
    hum = fm(110, 2.0, 1.6, d) * swell(d, 0.6, 1.5, 1.5)
    return mix(steps, hum * 0.35, swoosh(0.5, 200, 1200, 300, 0.8, 0.6, -1) * 0.5,
               at(bell(659, 0.5, 0.18), 0.32) * 0.2)


@sfx('h4_s2')  # Rempart: stone barrier rises
def _():
    d = 0.8
    grind = (gravel(0.45, 500, 200, 1500) + 0.5 * lp(noise(0.45, 40, 900), 400) * (0.6 + 0.4 * lfo_noise(0.45, 40))) * swell(0.45, 0.85, 1.5, 0.6)
    slam = mix(thump(95, 40, 0.4, 0.14, 3), boom(0.4, 0.1, 1200, 60) * 0.6)
    return rev(mix(grind * 0.5, at(slam, 0.38), at(bell(523, 0.4, 0.25), 0.4) * 0.22,
                   at(gravel(0.3, 300, 300, 2500, perc(0.3, 0.001, 0.1)), 0.38) * 0.35), 0.2, 0.8)


@sfx('h4_s3')  # Onde de choc: ground slam cone
def _():
    d = 0.62
    return rev(mix(thump(120, 35, d, 0.18, 3), boom(d, 0.14, 1600, 55) * 0.7,
                   gravel(d, 700, 300, 3000, perc(d, 0.002, 0.2)) * 0.5,
                   crackle(0.3, 120, 800, 3000, perc(0.3, 0.002, 0.08)) * 0.4), 0.15, 0.7)


@sfx('h4_ult')  # Séisme
def _():
    d = 1.5
    slam = mix(thump(100, 28, 1.0, 0.45, 3.5), boom(1.1, 0.3, 1400, 45) * 0.8)
    rumble = noise(1.25, 25, 180, -1) * (0.7 + 0.3 * lfo_noise(1.25, 14)) * swell(1.25, 0.15, 1, 1.2)
    debris = gravel(1.2, 300, 300, 2500, perc(1.2, 0.01, 0.5))
    runes = mix(bell(330, 1.0, 0.5), at(bell(494, 0.9, 0.45), 0.04))
    return rev(mix(heavy_swing(0.32, 100, 500, 140, 0.8) * 0.5, at(slam, 0.25), at(rumble, 0.25) * 0.7,
                   at(debris, 0.27) * 0.4, at(runes, 0.25) * 0.18), 0.3, 1.8)


@sfx('h4_hit')
def _():
    d = 0.32
    return mix(metal(240, d, 0.12, 0.75) * 0.7, thump(200, 80, d, 0.06, 3) * 0.8, click(0.004, 1000, 5000) * 0.4,
               knock(d, 900, 0.025) * 0.5)


@sfx('h4_hit2')
def _():
    d = 0.52
    return rev(mix(boom(d, 0.12, 1800, 60, 3), gravel(d, 700, 250, 2600, perc(d, 0.002, 0.15)) * 0.55,
                   crackle(0.2, 180, 600, 2500, perc(0.2, 0.001, 0.05)) * 0.4, metal(180, 0.3, 0.08, 0.4) * 0.2), 0.15, 0.6)


# ------------------------------------------------- 5 Kael, star archer

@sfx('h5_basic')  # Flèche astrale
def _():
    d = 0.4
    return mix(pluck(98, d, 0.28, 0.6) * 0.8, click(0.003, 1500, 6000) * 0.5, at(zip_(0.18, 4200, 1900, 5), 0.02) * 0.4,
               at(mix(fmbell(2637, 0.25, 2.0, 1.0, 0.07), at(fmbell(3520, 0.2, 2.0, 1.0, 0.06), 0.03)), 0.03) * 0.15)


@sfx('h5_s1')  # Volée: five arrows fan
def _():
    d = 0.55
    strings = mix(*[at(pluck(f, 0.4, 0.25, 0.6), t) for f, t in ((98, 0), (104, 0.025), (92, 0.05))])
    zips = mix(*[at(zip_(0.17, j(f, 0.03), f * 0.45, 5), t) for f, t in ((2600, 0.02), (3100, 0.04), (2800, 0.06), (3400, 0.08), (2400, 0.1))])
    return mix(strings, thump(160, 90, 0.1, 0.03, 2) * 0.35, click(0.003, 1500, 6000) * 0.3, zips * 0.3,
               at(fmbell(2349, 0.3, 2.0, 1.0, 0.08), 0.05) * 0.12)


@sfx('h5_s2')  # Roulade: dodge roll + frenzy
def _():
    d = 0.42
    spark = mix(*[at(fmbell(f, 0.22, 2.0, 1.2, 0.07), t) for f, t in ((1568, 0.2), (1976, 0.25), (2637, 0.3))])
    return mix(swoosh(0.28, 400, 1600, 500, 0.8, 0.45, -0.5) * 0.8, at(thump(140, 70, 0.12, 0.04, 2), 0.18) * 0.5,
               at(gravel(0.15, 400, 400, 2500, perc(0.15, 0.002, 0.04)), 0.18) * 0.3, spark * 0.25)


@sfx('h5_s3')  # Flèche de liage: binding arrow
def _():
    d = 0.6
    t = tt(d)
    bind = (fm(ramp(d, 523, 784), 2.0, 1.2, d) + 0.6 * fm(ramp(d, 659, 988), 2.0, 1.0, d)) * (0.7 + 0.3 * np.sin(2 * np.pi * 14 * t))
    return mix(pluck(92, 0.4, 0.3, 0.65) * 0.7, click(0.003, 1500, 6000) * 0.4, at(zip_(0.2, 3800, 1700, 5), 0.02) * 0.4,
               bind * swell(d, 0.35, 1.5, 1.5) * 0.25, tinkles(d, 6, 3000, 5000, (0.03, 0.08), 'metal') * 0.2)


@sfx('h5_ult')  # Flèche du zénith: charged sky arrow
def _():
    d = 1.5
    draw = creak(0.5, 25, 70, (900, 1900, 3100), 14) * swell(0.5, 0.95, 1.5, 0.3)
    tension = fm(ramp(0.55, 220, 880, 1.5), 2.0, 1.5, 0.55) * swell(0.55, 0.97, 2.5, 0.3)
    chord = mix(*[at(fmbell(f, 1.0, 2.0, 1.2, 0.5), i * 0.03) for i, f in enumerate([1046, 1318, 1568, 2093])])
    rel = mix(pluck(73, 0.6, 0.4, 0.8), thump(180, 60, 0.3, 0.08, 2) * 0.6, click(0.004, 1500, 7000) * 0.5,
              swoosh(0.55, 4200, 2400, 700, 2, 0.08) * 0.6)
    return rev(mix(draw * 0.35, tension * 0.3, riser(0.55, 400, 4000, 2) * 0.3, at(rel, 0.55),
                   at(chord, 0.58) * 0.35), 0.35, 1.8)


@sfx('h5_hit')
def _():
    d = 0.16
    return mix(wood(560, d, 0.03), thump(260, 130, d, 0.025, 2.5) * 0.4, knock(d, 1400, 0.012, 2) * 0.5)


@sfx('h5_hit2')
def _():
    d = 0.48
    return rev(mix(wood(480, 0.15, 0.03) * 0.6, thump(200, 80, 0.3, 0.06, 2) * 0.6, boom(0.4, 0.08, 2200, 80, 2) * 0.4,
                   tinkles(d, 8, 2000, 4600, (0.05, 0.12), 'glass', spread=0.06) * 0.4), 0.2, 0.9)


# ------------------------------------------------- 6 Vesper, glass infiltrator

@sfx('h6_basic')  # Dague de verre
def _():
    d = 0.3
    ring_ = mix(glass(2350, d, 0.12), glass(2350 * 1.006, d, 0.12) * 0.7)
    return mix(click(0.003, 2500, 7000) * 0.4, ring_ * 0.35, blade(0.15, 2200, 5000, 3000, 6, 0.3) * 0.7)


@sfx('h6_s1')  # Mirage: glass decoy
def _():
    d = 0.75
    t = tt(d)
    rub = sum(sine(f * (1 + 0.003 * np.sin(2 * np.pi * 5 * t + k)), d) * a for k, (f, a) in enumerate(((1175, 1), (1180.5, 0.8), (1760, 0.4))))
    rub = rub * (0.75 + 0.25 * np.sin(2 * np.pi * 3 * t)) * swell(d, 0.4, 1.5, 1.5)
    rev_ping = glass(2794, 0.3, 0.12)[::-1]
    return rev(mix(rub * 0.45, tinkles(d, 9, 2600, 5000, (0.03, 0.09)) * 0.3, rev_ping * 0.35,
                   swoosh(d, 1200, 3500, 1500, 3, 0.4) * 0.25), 0.4, 1.2)


@sfx('h6_s2')  # Piège d'ombre: porcelain trap set
def _():
    d = 0.42
    t = tt(d)
    pulse = sine(80, d) * (0.5 + 0.5 * np.sin(2 * np.pi * 7 * t)) * swell(d, 0.4, 1, 1.5)
    return mix(glass(3100, 0.15, 0.03) * 0.5, at(glass(2600, 0.15, 0.04), 0.07) * 0.4,
               at(click(0.003, 1500, 6000), 0.1) * 0.35, sat(pulse, 2) * 0.35, swoosh(0.25, 600, 1800, 600, 1, 0.3) * 0.25)


@sfx('h6_s3')  # Pas de verre: glassy glide
def _():
    d = 0.34
    return mix(swoosh(0.3, 1200, 3800, 2200, 3, 0.3) * 0.75, at(glass(3520, 0.25, 0.1), 0.05) * 0.25,
               swoosh(0.3, 300, 900, 400, 0.8, 0.35, -1) * 0.4)


@sfx('h6_ult')  # Voile de fumée: smoke bomb
def _():
    d = 1.3
    pop = mix(thump(220, 80, 0.2, 0.04, 2.5), click(0.004, 1000, 5000) * 0.5, noise(0.2, 100, 2000) * perc(0.2, 0.001, 0.03) * 0.7)
    puff = noise(d, 400, 2600, -1) * perc(d, 0.06, 0.45) * (0.8 + 0.2 * lfo_noise(d, 10))
    return rev(mix(pop, puff * 0.6, tinkles(1.1, 12, 2500, 5000, (0.04, 0.12)) * 0.25,
                   swoosh(1.0, 250, 900, 300, 1, 0.35, -1) * 0.35), 0.3, 1.3)


@sfx('h6_hit')
def _():
    d = 0.22
    return mix(click(0.003, 2500, 7000) * 0.5, crackle(0.08, 600, 2500, 6000, perc(0.08, 0.001, 0.02)) * 0.4,
               glass(3800, d, 0.04) * 0.35, thump(200, 100, 0.12, 0.03, 2) * 0.45)


@sfx('h6_hit2')
def _():
    d = 0.5
    return rev(mix(shatter(d, 14, 1500, 5000), glass(1900, 0.3, 0.08) * 0.3, thump(180, 70, 0.25, 0.05, 2) * 0.5), 0.18, 0.7)


# ------------------------------------------------- 7 Hakon, hunter-trapper

@sfx('h7_basic')  # Carreau: crossbow
def _():
    d = 0.32
    return rev(mix(modal(3100, METAL[:3], [0.006, 0.004, 0.003], [1, .5, .3], 0.03) * 0.35,
                   at(pluck(70, 0.22, 0.09, 0.4), 0.004) * 0.9, at(wood(240, 0.15, 0.04), 0.004) * 0.8,
                   at(thump(160, 80, 0.1, 0.025, 3) * 0.6 + knock(0.1, 700, 0.015) * 0.5, 0.004),
                   at(zip_(0.14, 2600, 1400, 4), 0.012) * 0.3), 0.1, 0.35, 0.5)


@sfx('h7_s1', glue=2.2)  # Piège à mâchoires: spring tension then snap
def _():
    d = 0.48
    snap = mix(metal(420, 0.15, 0.05, 0.6), click(0.004, 1500, 7000) * 0.7, thump(200, 80, 0.12, 0.03, 2.5) * 0.7)
    return mix(creak(0.28, 60, 140, (2400, 3600), 12) * swell(0.28, 0.9, 1.5, 0.5) * 0.35, at(snap, 0.28),
               at(rattle(0.12, 200, 1800, 4000), 0.3) * 0.3, gravel(0.1, 300, 300, 1500, perc(0.1, 0.001, 0.03)) * 0.3)


@sfx('h7_s2')  # Mine à épines: plant + spikes + arm
def _():
    d = 0.46
    spikes = mix(*[at(modal(f, METAL[:3], [0.01, 0.007, 0.005], [1, .5, .3], 0.05), 0.12 + i * 0.022) * (0.6 + 0.08 * i)
                   for i, f in enumerate([1800, 2100, 2400, 2800, 3200, 3600])])
    return mix(thump(140, 60, 0.15, 0.04, 2) * 0.7, gravel(0.12, 400, 200, 1800, perc(0.12, 0.001, 0.03)) * 0.4,
               spikes * 0.5, at(wood(900, 0.08, 0.012), 0.34) * 0.4)


@sfx('h7_s3')  # Dérobade: quick evasive slip
def _():
    d = 0.4
    steps = mix(*[at(mix(rustle(0.06, 600, 900, 4000, perc(0.06, 0.002, 0.015)), thump(120, 70, 0.05, 0.015, 1) * 0.5), t)
                  for t in (0.05, 0.14, 0.23)])
    flap = swoosh(0.3, 250, 900, 350, 0.8, 0.35, -1) * (0.55 + 0.45 * np.abs(np.sin(2 * np.pi * 13 * tt(0.3))))
    return mix(flap * 0.6, steps * 0.8, creak(0.2, 60, 40, (700, 1500), 8) * swell(0.2, 0.3, 1, 1) * 0.2)


@sfx('h7_ult')  # Grande battue: hunting horn + drums
def _():
    d = 1.5
    call = mix(horn(0.55, 233, 0.12), at(horn(0.85, 349, 0.08), 0.42))
    drums = mix(thump(90, 45, 0.4, 0.15, 2.5), at(thump(90, 45, 0.4, 0.15, 2.5) * 0.8, 0.42))
    return rev(mix(call * 0.7, drums * 0.6, at(rustle(0.5, 300, 900, 4000, perc(0.5, 0.01, 0.2)), 0.42) * 0.2), 0.35, 1.8)


@sfx('h7_hit')
def _():
    d = 0.18
    return mix(wood(340, d, 0.03) * 0.9, thump(220, 110, d, 0.03, 3) * 0.6, click(0.004, 800, 4000) * 0.5,
               knock(d, 750, 0.02) * 0.6)


@sfx('h7_hit2')
def _():
    d = 0.42
    return mix(metal(380, d, 0.08, 0.6) * 0.5, at(metal(560, 0.3, 0.06, 0.5), 0.012) * 0.35,
               crackle(0.1, 800, 800, 3500, perc(0.1, 0.001, 0.025)) * 0.45, thump(170, 70, 0.25, 0.05, 2.5) * 0.7)


# ------------------------------------------------- 8 Morga, iron flail

@sfx('h8_basic', glue=2.2)  # Fléau: chain flail swing
def _():
    d = 0.46
    t = tt(d)
    swirl = heavy_swing(d, 150, 650, 220, 0.6) * (0.6 + 0.4 * np.sin(2 * np.pi * 11 * t))
    return mix(swirl, rattle(d, 200, 1400, 4000, swell(d, 0.5, 1, 1)) * 0.65)


@sfx('h8_s1')  # Grappin: hook + unspooling chain
def _():
    d = 0.52
    ratchet = mix(*[at(click(0.002, 1500, 5000), 0.03 + k * (0.018 + k * 0.0015)) * (1 - k / 18) for k in range(14)])
    return mix(thump(200, 80, 0.12, 0.03, 2) * 0.6, rattle(d, 380, 1800, 5000, perc(d, 0.01, 0.25)) * 0.5,
               zip_(0.22, 3600, 1600, 4) * 0.4, ratchet * 0.3)


@sfx('h8_s2')  # Balayage: big chain sweep
def _():
    d = 0.58
    return mix(heavy_swing(0.5, 90, 450, 130, 0.55), rattle(d, 320, 1300, 3800, swell(d, 0.5, 1, 1.2)) * 0.6,
               at(mix(metal(300, 0.25, 0.1, 0.5), thump(140, 60, 0.2, 0.05, 2.5) * 0.6), 0.34) * 0.5)


@sfx('h8_s3')  # Garde enchaînée: chains wrap and lock
def _():
    d = 0.58
    lock = mix(metal(520, 0.25, 0.06, 0.6), click(0.004, 1500, 6000) * 0.6, thump(180, 70, 0.15, 0.04, 2) * 0.7)
    hum = (lp(saw(82, d), 400) + fm(82, 3, 0.8, d) * 0.5) * swell(d, 0.6, 1.5, 1.5)
    return mix(rattle(0.36, 320, 1500, 4500, swell(0.36, 0.6, 1, 1)) * 0.5, at(lock, 0.32), sat(hum, 1.5) * 0.3)


@sfx('h8_ult')  # Arène de chaînes
def _():
    d = 1.5
    slams = mix(*[at(mix(metal(j(f, .02), 0.6, 0.25, 0.6), thump(140, 50, 0.3, 0.08, 2.5) * 0.7,
                         rattle(0.3, 300, 1500, 4500, perc(0.3, 0.002, 0.1)) * 0.4) * a, t)
                  for f, t, a in ((220, 0.0, 1.0), (185, 0.14, 0.85), (250, 0.26, 0.8), (165, 0.36, 0.9))])
    gong = metal(110, 1.4, 0.8, 0.5)
    return rev(mix(slams, gong * 0.35, rattle(1.0, 120, 1500, 4000, perc(1.0, 0.05, 0.35)) * 0.25), 0.3, 1.6)


@sfx('h8_hit')
def _():
    d = 0.3
    return mix(thump(130, 55, d, 0.07, 3), metal(210, d, 0.05, 0.4) * 0.35, noise(d, 100, 1500) * perc(d, 0.001, 0.02) * 0.4,
               rattle(0.15, 200, 1800, 4000, perc(0.15, 0.002, 0.04)) * 0.2)


@sfx('h8_hit2')
def _():
    d = 0.48
    return mix(metal(260, d, 0.18, 0.75) * 0.55, thump(140, 50, 0.35, 0.08, 3) * 0.8,
               rattle(0.4, 220, 1600, 4500, perc(0.4, 0.002, 0.12)) * 0.35)


# ------------------------------------------------- 9 Rikko, gadgeteer gunner

@sfx('h9_basic')  # Carreau ricochet: gun pop + tiny ricochet
def _():
    d = 0.32
    ric = fm(ramp(0.14, 3600, 1900), 1.5, 1.2, 0.14) * perc(0.14, 0.005, 0.05)
    return mix(gunpop(0.26, 1.0), at(ric, 0.02) * 0.2,
               at(modal(3400, METAL[:3], [0.005, 0.004, 0.003], [1, .5, .3], 0.03), 0.09) * 0.25)


@sfx('h9_s1')  # Grenade rebondissante: launcher + bounces
def _():
    d = 0.52
    thoonk = mix(bp(noise(0.15), ramp(0.15, 380, 220), 6) * perc(0.15, 0.002, 0.05), thump(180, 90, 0.15, 0.04, 2) * 0.7)
    bounces = mix(*[at(metal(j(1700, .05), 0.08, 0.02, 0.5) * a, t) for t, a in ((0.24, 0.8), (0.36, 0.55), (0.44, 0.35))])
    sizzle = noise(0.3, 2000, 4500) * swell(0.3, 0.3, 1, 1) * 0.12
    return mix(thoonk, bounces * 0.5, at(sizzle, 0.05))


@sfx('h9_s2')  # Propulseur: rocket boost
def _():
    d = 0.5
    t = tt(d)
    jet = lp(noise(d, 60, 8000, -0.5), ramp(d, 2600, 600), 1.6) * swell(d, 0.12, 1, 1.4) * (0.65 + 0.35 * np.sin(2 * np.pi * 52 * t))
    return mix(thump(180, 70, 0.12, 0.03, 2.5) * 0.6, metal(900, 0.15, 0.04, 0.5) * 0.3, click(0.004, 1000, 6000) * 0.4,
               sat(jet, 2.5) * 0.7, servo(0.45, 500, 1700, 40) * swell(0.45, 0.35, 1, 1.4) * 0.45)


@sfx('h9_s3')  # Disque scie: spinning saw launch
def _():
    d = 0.56
    t = tt(d)
    dop = ramp(d, 1.06, 0.94)
    spin = bp(ring(square(420 * dop, d, 0.3), 37), 1800 * dop, 3) * (0.6 + 0.4 * np.sin(2 * np.pi * 45 * t))
    whine = fm(2100 * dop, 1.5, 0.8, d) * 0.3
    return mix(click(0.004, 1500, 6000) * 0.4, thump(220, 100, 0.1, 0.025, 2) * 0.4, (nz(spin) + whine) * swell(d, 0.15, 1, 1.3) * 0.6)


@sfx('h9_ult')  # Chambre d'écho: turret spin-up + burst
def _():
    d = 1.45
    spin = servo(0.4, 300, 1600, 30) * swell(0.4, 0.9, 1.5, 0.4)
    shots = mix(*[at(gunpop(0.18, j(1.0, 0.08)) * (0.75 + 0.25 * R.random()), 0.36 + k * 0.085) for k in range(9)])
    rics = mix(*[at(fm(ramp(0.12, f, f * 0.5), 1.5, 1.2, 0.12) * perc(0.12, 0.004, 0.04), t)
                 for f, t in ((3800, 0.5), (3200, 0.72), (4200, 0.95))])
    shells = tinkles(0.8, 6, 3500, 5500, (0.02, 0.05), 'metal')
    return rev(mix(spin * 0.4, shots, rics * 0.15, at(shells, 0.45) * 0.15), 0.18, 0.8)


@sfx('h9_hit')
def _():
    d = 0.22
    ric = fm(ramp(0.12, 3000, 1500), 1.5, 1.2, 0.12) * perc(0.12, 0.004, 0.04)
    return mix(click(0.003, 1500, 7000) * 0.6, metal(2400, 0.12, 0.02, 0.5) * 0.4, at(ric, 0.01) * 0.25,
               thump(220, 110, 0.1, 0.025, 2) * 0.45)


@sfx('h9_hit2')
def _():
    d = 0.52
    return rev(mix(boom(d, 0.11, 3000, 80, 3), tinkles(d, 6, 1500, 4000, (0.02, 0.06), 'metal', spread=0.05) * 0.3,
                   crackle(0.3, 200, 1500, 4500, perc(0.3, 0.002, 0.08)) * 0.35), 0.15, 0.6)


# ------------------------------------------------- 10 Vhar, wolf berserker

@sfx('h10_basic')  # Haches jumelles: twin axes
def _():
    d = 0.4
    glint = mix(metal(1900, 0.2, 0.05, 0.4), at(metal(1700, 0.2, 0.05, 0.4) * 0.8, 0.1))
    return mix(heavy_swing(0.2, 220, 1300, 400, 0.45), at(heavy_swing(0.2, 200, 1100, 350, 0.45), 0.1) * 0.85,
               at(glint, 0.07) * 0.18, growl(0.25, 120, 100, 'r', None, 0.5) * perc(0.25, 0.03, 0.08) * 0.12)


@sfx('h10_s1')  # Bond sanglant: snarl, leap, land
def _():
    d = 0.62
    snarl = growl(0.32, 160, 115, 'a', 'r', 0.9) * adsr(0.32, 0.02, 0.1, 0.7, 0.12)
    land = mix(thump(110, 40, 0.2, 0.08, 3), gravel(0.15, 400, 200, 2000, perc(0.15, 0.001, 0.04)) * 0.4)
    return mix(snarl * 0.6, at(swoosh(0.36, 200, 1400, 300, 0.8, 0.5, -1), 0.05) * 0.6, at(land, 0.42) * 0.9)


@sfx('h10_s2')  # Tourbillon: whirlwind
def _():
    d = 0.68
    rot = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(ramp(d, 5, 8)) / SR) ** 2
    spin = bp(noise(d, 60, 8000, -1), ramp(d, 300, 900) * (1 + 0.5 * rot), 1.5) * rot * swell(d, 0.55, 1.2, 1.2)
    wind = noise(d, 200, 1200, -1) * swell(d, 0.5, 1.5, 1.5)
    glints = mix(*[at(metal(j(2100, 0.04), 0.12, 0.04, 0.4), t) * a for t, a in ((0.1, 0.5), (0.24, 0.7), (0.36, 0.9), (0.47, 0.8))])
    return mix(nz(spin), wind * 0.35, glints * 0.3, growl(d, 100, 130, 'r', 'a', 0.5) * swell(d, 0.6, 1.5, 1.5) * 0.2)


@sfx('h10_s3')  # Pacte: blood pact
def _():
    d = 0.75
    beat = lambda: mix(thump(70, 42, 0.2, 0.06, 2.5), at(thump(70, 42, 0.18, 0.05, 2.5) * 0.6, 0.13))
    squelch = bp(noise(0.18, 100, 3000), ramp(0.18, 1400, 300), 3) * perc(0.18, 0.005, 0.05)
    dark = lp(saw(ramp(d, 55, 65), d), 400) * swell(d, 0.8, 1.5, 1)
    return mix(beat(), at(beat(), 0.4) * 1.1, at(squelch, 0.08) * 0.35, dark * 0.3,
               growl(d, 90, 110, 'r', None, 0.4) * swell(d, 0.7, 2, 1) * 0.2)


@sfx('h10_ult')  # Refus de mourir: wolf howl + war drums
def _():
    d = 1.5
    drums = mix(thump(85, 40, 0.4, 0.14, 3), at(thump(85, 40, 0.4, 0.14, 3) * 0.8, 0.22))
    return rev(mix(drums * 0.7, at(howl(1.2, 300, 540, 440), 0.08) * 0.6,
                   at(growl(0.9, 120, 90, 'a', 'o', 0.7) * adsr(0.9, 0.05, 0.2, 0.6, 0.4), 0.0) * 0.3), 0.35, 1.8)


@sfx('h10_hit')
def _():
    d = 0.24
    return mix(thump(190, 90, d, 0.04, 3), knock(d, 800, 0.03) * 0.6,
               metal(1500, 0.15, 0.05, 0.3) * 0.15, click(0.004, 1500, 5000) * 0.35)


@sfx('h10_hit2')
def _():
    d = 0.45
    return mix(thump(160, 60, 0.35, 0.07, 3.5), knock(d, 650, 0.04) * 0.6,
               crackle(0.1, 700, 600, 3000, perc(0.1, 0.001, 0.025)) * 0.5, click(0.004, 1500, 5000) * 0.35,
               at(growl(0.3, 130, 100, 'r', None, 0.8) * perc(0.3, 0.02, 0.1), 0.03) * 0.25)


# ------------------------------------------------- 11 Nyx, cosmic controller

@sfx('h11_basic')  # Orbe du vide
def _():
    d = 0.4
    t = tt(d)
    body = fm(ramp(d, 380, 170), 1.5, 3.5 * np.exp(-t / 0.1), d) * swell(d, 0.12, 1, 1.4)
    return mix(sat(body, 2) * 0.8, sine(ramp(d, 120, 70), d) * perc(d, 0.01, 0.12) * 0.35,
               fmbell(1760, d, 2.01, 1.0, 0.12) * 0.15, ring(noise(d, 600, 2400), 90) * perc(d, 0.003, 0.05) * 0.25)


@sfx('h11_s1')  # Transposition: swap places
def _():
    d = 0.5
    a = fm(ramp(0.32, 300, 900, 1.5), 2.0, 1.0, 0.32)
    b = fm(ramp(0.32, 900, 300, 1.5), 2.0, 1.0, 0.32)
    return mix((a + b) * swell(0.32, 0.8, 1.5, 0.4) * 0.35, riser(0.3, 500, 3500, 2) * 0.4,
               at(mix(click(0.004, 1000, 5000) * 0.6, thump(260, 90, 0.15, 0.04, 2)), 0.3) * 0.6,
               at(fmbell(2349, 0.2, 2.0, 1.5, 0.06), 0.31) * 0.2)


@sfx('h11_s2')  # Puits de gravité
def _():
    d = 0.82
    t = tt(d)
    sub = sine(ramp(d, 70, 48), d) * (0.6 + 0.4 * np.sin(2 * np.pi * ramp(d, 4, 9) * t))
    swirl = bp(noise(d, 100, 6000), ramp(d, 3000, 300, 0.7), 2) * swell(d, 0.5, 1.5, 1.2)
    hum = drone(d, 110, 3, 0.008, 1.5, 1.2) * swell(d, 0.4, 1.5, 1.2)
    return rev(mix(sat(sub, 2) * 0.6 * swell(d, 0.3, 1, 1), swirl * 0.4, hum * 0.3,
                   crackle(d, 60, 300, 1500, swell(d, 0.6, 1, 1)) * 0.2), 0.25, 1.0)


@sfx('h11_s3')  # Pli: space fold blink
def _():
    d = 0.32
    z = ring(sine(ramp(0.2, 1400, 200, 0.6), 0.2), 330) * perc(0.2, 0.004, 0.06)
    return mix(z * 0.6, click(0.003, 1000, 5000) * 0.4, riser(0.12, 1500, 5000, 3) * 0.3,
               at(thump(200, 70, 0.12, 0.04, 2) * 0.4, 0.1))


@sfx('h11_ult')  # Singularité
def _():
    d = 1.5
    swirl = mix(riser(0.85, 200, 4200, 2), fm(ramp(0.85, 110, 440, 1.5), 1.5, ramp(0.85, 0.5, 4), 0.85) * swell(0.85, 0.95, 2, 0.3) * 0.5)
    imp = boom(0.5, 0.15, 2000, 60, 2.5)[::-1]
    hit = mix(thump(90, 28, 0.6, 0.25, 3.5), fmbell(1318, 0.6, 3.3, 3, 0.25) * 0.25)
    chord = drone(0.7, 110, 3, 0.007, 1.5, 1.0) + drone(0.7, 165, 3, 0.007, 1.5, 0.8) * 0.7
    return rev(mix(swirl * 0.5, at(imp, 0.4) * 0.5, at(hit, 0.85), at(chord * perc(0.7, 0.01, 0.3), 0.85) * 0.35), 0.4, 2.0)


@sfx('h11_hit')
def _():
    d = 0.25
    return mix(thump(160, 70, d, 0.06, 2), fm(1318, 3.3, 2.0, d) * perc(d, 0.002, 0.05) * 0.25,
               ring(noise(d, 1000, 3000), 230) * perc(d, 0.002, 0.04) * 0.3)


@sfx('h11_hit2')
def _():
    d = 0.5
    shimmer = fmbell(880, 0.3, 3.3, 2.0, 0.1)[::-1]
    return rev(mix(shimmer * 0.2, at(thump(140, 45, 0.4, 0.15, 3.5), 0.05), at(knock(0.2, 500, 0.05), 0.05) * 0.4,
                   at(crackle(0.3, 150, 300, 1800, perc(0.3, 0.002, 0.1)), 0.05) * 0.3,
                   at(ring(noise(0.3, 500, 2500), 77) * perc(0.3, 0.002, 0.08), 0.05) * 0.3), 0.2, 1.0)


# ------------------------------------------------------------- core sounds

@sfx('ui_click', glue=0)
def _():
    d = 0.06
    return mix(modal(2200, [1, 2.4], [0.008, 0.004], [1, 0.4], d) * 0.6, click(0.003, 2000, 6000) * 0.4,
               sine(600, d) * perc(d, 0.0005, 0.008) * 0.4)


@sfx('ui_select', glue=0)
def _():
    d = 0.14
    return mix(fmbell(1568, d, 2.0, 1.0, 0.045), click(0.002, 2500, 6000) * 0.2, marimba(784, d, 0.04) * 0.3)


@sfx('ui_confirm', glue=0)
def _():
    d = 0.45
    return rev(mix(marimba(784, 0.35, 0.12), at(marimba(1175, 0.4, 0.15), 0.07),
                   at(fmbell(2349, 0.3, 2.0, 0.8, 0.1), 0.08) * 0.2), 0.18, 0.5)


@sfx('ui_error', glue=0)
def _():
    def bonk(f, d):
        return lp(square(f, d, 0.5), 1200) * perc(d, 0.003, 0.05)
    return mix(bonk(196, 0.14), at(bonk(165, 0.18), 0.1)) * 0.8


@sfx('ui_lock', glue=1.0)
def _():
    d = 0.5
    return rev(mix(thump(200, 80, 0.2, 0.05, 2), click(0.004, 1500, 6000) * 0.4, metal(1046, 0.3, 0.05, 0.4) * 0.3,
                   at(bell(1046, 0.45, 0.2), 0.02) * 0.35), 0.18, 0.6)


@sfx('ui_buy', glue=0)
def _():
    d = 0.6
    coins = mix(*[at(modal(j(f, .02), [1, 1.71, 2.63, 3.9], [0.12, 0.08, 0.05, 0.03], [1, .6, .4, .2], 0.3) * a, t)
                  for f, t, a in ((2350, 0.0, 1), (2780, 0.05, 0.8), (2600, 0.09, 0.7), (3150, 0.14, 0.6))])
    pouch = mix(thump(180, 90, 0.1, 0.03, 1.5), rustle(0.08, 600, 600, 3000, perc(0.08, 0.002, 0.02)) * 0.4)
    return rev(mix(pouch * 0.5, coins * 0.6, at(fmbell(1568, 0.35, 2.0, 1.0, 0.12), 0.18) * 0.3,
                   at(fmbell(2093, 0.35, 2.0, 1.0, 0.12), 0.24) * 0.3), 0.2, 0.6)


@sfx('level_up', glue=1.0)
def _():
    notes = mix(*[at(mix(marimba(f, 0.6, 0.2), fmbell(f * 2, 0.5, 2.0, 0.8, 0.2) * 0.3), i * 0.065)
                  for i, f in enumerate([784, 988, 1175, 1568, 2093])])
    return rev(mix(riser(0.32, 500, 4000, 1.5) * 0.25, notes * 0.7,
                   at(tinkles(0.6, 8, 2500, 5000, (0.05, 0.12)), 0.3) * 0.2), 0.3, 1.0)


@sfx('kill')
def _():
    chord = mix(fmbell(1046, 0.9, 2.0, 1.8, 0.4), fmbell(1318, 0.9, 2.0, 1.6, 0.38) * 0.8, fmbell(1568, 0.9, 2.0, 1.6, 0.35) * 0.7)
    shing = blade(0.18, 2500, 5000, 3200, 6, 0.2)
    return rev(mix(thump(160, 50, 0.3, 0.08, 3) * 0.8, click(0.004, 1500, 6000) * 0.4, shing * 0.35, at(chord, 0.03) * 0.5), 0.3, 1.1)


@sfx('death')
def _():
    d = 1.3
    fall = lp(saw(ramp(d, 220, 55, 0.7), d) + saw(ramp(d, 222.5, 55.5, 0.7), d), ramp(d, 1500, 250)) * adsr(d, 0.02, 0.4, 0.5, 0.7)
    return rev(mix(boom(0.7, 0.2, 800, 50, 2.5) * 0.8, fall * 0.4, swoosh(0.8, 2000, 900, 200, 1, 0.1) * 0.3), 0.4, 1.4)


@sfx('respawn')
def _():
    chord = mix(*[at(fmbell(f, 0.9, 2.0, 1.0, 0.4), 0.42 + i * 0.035) for i, f in enumerate([523, 784, 1046, 1568])])
    return rev(mix(riser(0.45, 200, 3500, 1.5) * 0.5, swoosh(0.5, 300, 2500, 1200, 1, 0.85) * 0.3,
                   at(thump(220, 90, 0.2, 0.05, 2), 0.42) * 0.4, chord * 0.5,
                   at(tinkles(0.5, 6, 2500, 5000, (0.05, 0.1)), 0.45) * 0.15), 0.35, 1.2)


@sfx('zone_warning', glue=0)
def _():
    def pulse(f):
        d = 0.18
        x = lp(square(f, d, 0.5) + 0.5 * square(f * 1.5, d, 0.5), 1600) * adsr(d, 0.01, 0.05, 0.7, 0.06)
        return x
    seq = mix(pulse(880), at(pulse(660), 0.22), at(pulse(880), 0.44), at(pulse(660), 0.66))
    low = sine(110, 0.85) * swell(0.85, 0.4, 1, 1)
    return rev(mix(seq * 0.5, low * 0.25), 0.25, 0.6)


@sfx('dash')
def _():
    return mix(swoosh(0.3, 300, 1800, 500, 0.8, 0.4, -0.8), swoosh(0.3, 900, 3000, 1400, 2.5, 0.45) * 0.3)


@sfx('blink')
def _():
    return mix(riser(0.15, 1200, 5000, 2.5) * 0.5, at(fmbell(1760, 0.25, 1.41, 3, 0.06), 0.13) * 0.4,
               at(thump(300, 120, 0.1, 0.03, 1.5), 0.14) * 0.4)


@sfx('stun')
def _():
    d = 0.6
    birds = mix(*[at(sine(ramp(0.09, 1800, 2400), 0.09) * swell(0.09, 0.3, 1, 1.5), 0.08 + i * 0.13) for i in range(4)])
    return mix(thump(200, 80, 0.2, 0.05, 2) * 0.7, metal(900, 0.3, 0.1, 0.4) * 0.3, birds * 0.2)


@sfx('explosion')
def _():
    d = 1.0
    return rev(mix(boom(d, 0.3, 2600, 55, 3), crackle(0.8, 160, 1000, 4000, perc(0.8, 0.01, 0.3)) * 0.3,
                   gravel(0.7, 200, 300, 2000, perc(0.7, 0.01, 0.25)) * 0.3), 0.25, 1.0)


@sfx('meteor')  # one rock of Pyra's rain (plays in bursts): short whistle + punchy hit
def _():
    fall = bp(noise(0.16, 200, 6000), ramp(0.16, 2600, 700), 2.5) * swell(0.16, 0.85, 2, 0.5)
    hit = mix(boom(0.4, 0.09, 2600, 70, 3), crackle(0.3, 200, 1500, 4500, perc(0.3, 0.002, 0.08)) * 0.35,
              gravel(0.25, 300, 300, 2000, perc(0.25, 0.002, 0.06)) * 0.3)
    return mix(fall * 0.4, at(hit, 0.14))


@sfx('countdown', glue=0)
def _():
    return mix(marimba(988, 0.3, 0.1), wood(1976, 0.08, 0.01) * 0.25)


@sfx('fight_start')
def _():
    horn_ = horn(0.5, 294, 0.06) * 0.5
    return rev(mix(thump(140, 50, 0.4, 0.12, 3) * 0.8, click(0.004, 1500, 6000) * 0.4, metal(587, 0.7, 0.3, 0.6) * 0.3,
                   blade(0.25, 1500, 4500, 2500, 5, 0.2) * 0.3, at(horn_, 0.02)), 0.3, 1.0)


@sfx('pickup_item', glue=0)
def _():
    return mix(rustle(0.08, 500, 800, 3500, perc(0.08, 0.002, 0.02)) * 0.4, at(marimba(1175, 0.25, 0.08), 0.02) * 0.7,
               at(fmbell(2349, 0.2, 2.0, 0.8, 0.06), 0.06) * 0.25)


@sfx('pickup_orb', glue=0)
def _():
    return mix(fmbell(1568, 0.3, 1.5, 1.0, 0.09), at(fmbell(2093, 0.3, 1.5, 1.0, 0.09), 0.045) * 0.8,
               sine(ramp(0.08, 600, 1200), 0.08) * perc(0.08, 0.003, 0.03) * 0.3)


@sfx('heal', glue=0)
def _():
    d = 0.8
    notes = mix(*[at(fmbell(f, 0.6, 2.0, 0.6, 0.25), i * 0.06) for i, f in enumerate([784, 988, 1175, 1568])])
    air = noise(d, 800, 3500) * swell(d, 0.3, 1.5, 2) * 0.12
    return rev(mix(notes * 0.6, air, (sine(392, d) + 0.5 * sine(587, d)) * swell(d, 0.3, 1.5, 1.5) * 0.15), 0.3, 1.0)


@sfx('shield')
def _():
    d = 0.5
    t = tt(d)
    hum = fm(ramp(d, 180, 240), 2.0, 1.2, d) * (0.75 + 0.25 * np.sin(2 * np.pi * 14 * t)) * swell(d, 0.15, 1, 1.5)
    return rev(mix(hum * 0.5, metal(660, 0.4, 0.15, 0.5) * 0.35, riser(0.12, 800, 3000, 2) * 0.3,
                   thump(240, 120, 0.12, 0.03, 2) * 0.35), 0.2, 0.6)


@sfx('mon_hit')
def _():
    d = 0.18
    return mix(thump(170, 80, d, 0.045, 3), knock(d, 700, 0.025) * 0.6, click(0.003, 1000, 4000) * 0.3)


# Legacy element names (event sounds and fallbacks) now reuse the hero sounds.
ALIASES = {
    'fire_cast': 'h0_basic', 'fire_hit': 'h0_hit2', 'ult_fire': 'h0_ult',
    'ice_cast': 'h1_basic', 'ice_hit': 'h1_hit2', 'ult_ice': 'h1_ult',
    'nature_cast': 'h2_basic', 'nature_hit': 'h2_hit2', 'ult_nature': 'h2_ult',
    'shadow_cast': 'h3_s1', 'shadow_hit': 'h3_hit2', 'ult_shadow': 'h3_ult',
    'earth_cast': 'h4_basic', 'earth_hit': 'h4_hit2', 'ult_earth': 'h4_ult',
    'astral_cast': 'h5_basic', 'astral_hit': 'h5_hit2', 'ult_astral': 'h5_ult',
    'glass_cast': 'h6_basic', 'glass_hit': 'h6_hit2', 'ult_glass': 'h6_ult',
}

#: Every file this script owns (gen_sounds.py skips them).
OWNED = set(SOUNDS) | set(ALIASES)


def render(name):
    global R
    R = np.random.default_rng(zlib.crc32(name.encode()))
    fn, glue, lpf = SOUNDS[name]
    if name.endswith('_ult'):
        glue = max(glue, 1.8)
    return finish(fn(), lpf=lpf, glue=glue, maxd=max_len(name))


def save(name, x):
    path = os.path.join(OUT, name + '.wav')
    os.makedirs(OUT, exist_ok=True)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(np.round(np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())


if __name__ == '__main__':
    args = sys.argv[1:]
    if args == ['--list']:
        print('\n'.join(sorted(OWNED)))
        sys.exit(0)
    cache = {}
    for name in SOUNDS:
        if args and name not in args and not any(ALIASES.get(a) == name for a in args):
            continue
        cache[name] = render(name)
        if not args or name in args:
            save(name, cache[name])
            print('sfx', name, f'{len(cache[name]) / SR:.2f}s')
    for alias, src in ALIASES.items():
        if args and alias not in args:
            continue
        save(alias, cache[src] if src in cache else render(src))
        print('sfx', alias, '<-', src)
