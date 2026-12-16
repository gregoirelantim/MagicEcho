#!/usr/bin/env python3
"""Synthesises every Magic Echo sound effect and music loop (original, CC0).

Usage: python3 tools/gen_sounds.py  ->  apps/client/assets/sfx/*.wav,
                                        apps/client/assets/music/*.wav
Only numpy is needed. Deterministic (fixed seeds).
Hero ability sounds and the core effects listed by `gen_sounds2.py --list`
now come from tools/gen_sounds2.py: this script skips them (pass a name
explicitly to force the old version).
"""
import os
import wave

import numpy as np

SR = 22050
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'apps', 'client', 'assets')
rng = np.random.default_rng(7)


# ----------------------------------------------------------------- basics

def t_(d):
    return np.arange(int(SR * d)) / SR


def env(n, a=0.005, d=0.1, s=0.0, r=0.1, sus_t=0.0):
    """ADSR envelope of n samples (times in seconds)."""
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    s_n = max(0, n - a_n - d_n - r_n) if sus_t <= 0 else int(sus_t * SR)
    e = np.concatenate([
        np.linspace(0, 1, max(1, a_n)),
        np.linspace(1, s, max(1, d_n)),
        np.full(s_n, s),
        np.linspace(s, 0, max(1, r_n)),
    ])
    if len(e) < n:
        e = np.concatenate([e, np.zeros(n - len(e))])
    return e[:n]


def expdecay(n, tau):
    return np.exp(-np.arange(n) / SR / tau)


def noise(d):
    return rng.uniform(-1, 1, int(SR * d))


def lowpass(x, fc):
    """One-pole low-pass; fc can be an array (sweep)."""
    fc = np.broadcast_to(np.asarray(fc, dtype=float), x.shape)
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a[i]) * x[i] + a[i] * acc
        y[i] = acc
    return y


def highpass(x, fc):
    return x - lowpass(x, fc)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def osc(freq, d, kind='sine', phase=0.0):
    """Oscillator; freq may be an array (glide)."""
    n = int(SR * d)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    ph = 2 * np.pi * np.cumsum(f) / SR + phase
    if kind == 'sine':
        return np.sin(ph)
    if kind == 'saw':
        return 2 * ((ph / (2 * np.pi)) % 1) - 1
    if kind == 'square':
        return np.sign(np.sin(ph))
    if kind == 'tri':
        return 2 * np.abs(2 * ((ph / (2 * np.pi)) % 1) - 1) - 1
    raise ValueError(kind)


def glide(f0, f1, d, curve=1.0):
    k = np.linspace(0, 1, int(SR * d)) ** curve
    return f0 * (f1 / f0) ** k


def fm_bell(f, d, ratio=3.5, index=4.0, tau=0.6):
    t = t_(d)
    e = np.exp(-t / tau)
    mod = np.sin(2 * np.pi * f * ratio * t) * index * e
    return np.sin(2 * np.pi * f * t + mod) * e


def reverb(x, mix=0.25, room=0.5):
    """Small Schroeder reverb (4 combs + 2 allpasses)."""
    out = np.zeros(len(x) + int(SR * 0.6 * (0.5 + room)))
    xx = np.concatenate([x, np.zeros(len(out) - len(x))])
    wet = np.zeros_like(out)
    for dly, g in ((0.0297, 0.77), (0.0371, 0.74), (0.0411, 0.72), (0.0437, 0.70)):
        dn = int(dly * SR * (0.7 + room))
        gg = g * (0.85 + 0.1 * room)
        buf = xx.copy()
        for k in range(dn, len(out), dn):  # block-wise: each block only needs the previous one
            e = min(k + dn, len(out))
            buf[k:e] += gg * buf[k - dn:e - dn]
        wet += buf
    for dly, g in ((0.005, 0.7), (0.0017, 0.7)):
        dn = int(dly * SR)
        y = -g * wet
        y[dn:] += wet[:-dn]
        for k in range(dn, len(wet), dn):
            e = min(k + dn, len(wet))
            y[k:e] += g * y[k - dn:e - dn]
        wet = y
    out = xx * (1 - mix) + wet / 4 * mix
    return out


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, offset, total=None):
    pad = np.zeros(int(offset * SR))
    y = np.concatenate([pad, x])
    if total:
        n = int(total * SR)
        y = np.concatenate([y, np.zeros(max(0, n - len(y)))])[:n]
    return y


def fade(x, fin=0.003, fout=0.02):
    x = x.copy()
    a, b = int(fin * SR), int(fout * SR)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def save(name, x, peak=0.85, folder='sfx'):
    x = np.asarray(x, dtype=float)
    # trim trailing silence
    nz = np.nonzero(np.abs(x) > 1e-4 * np.max(np.abs(x) + 1e-9))[0]
    if len(nz):
        x = x[: nz[-1] + 1]
    x = fade(x, 0.002, min(0.03, len(x) / SR / 4))
    m = np.max(np.abs(x)) + 1e-9
    x = x / m * peak
    path = os.path.join(ROOT, folder, name + '.wav')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())


# ------------------------------------------------------------ building blocks

def whoosh(d=0.35, lo=300, hi=2500, up=True):
    n = noise(d)
    fc = glide(lo, hi, d) if up else glide(hi, lo, d)
    return bandpass(n, 150, fc) * env(len(n), a=d * 0.35, d=d * 0.65, s=0, r=0.01)


def thump(f0=120, f1=45, d=0.35, tau=0.12):
    return osc(glide(f0, f1, d, 0.5), d) * expdecay(int(SR * d), tau)


def crackle(d=0.4, density=180, tau=0.2):
    n = int(SR * d)
    x = np.zeros(n)
    k = rng.integers(0, n, int(density * d))
    x[k] = rng.uniform(-1, 1, len(k))
    x = highpass(lowpass(x, 6000), 900)
    return x * expdecay(n, tau) * 4


def shimmer(freqs, d=0.6, tau=0.35, spread=0.03):
    out = np.zeros(int(SR * d))
    for i, f in enumerate(freqs):
        out += at(fm_bell(f, d - i * spread, ratio=2.01 + i * 0.5, index=1.5, tau=tau), i * spread, d)
    return out


def boom(d=0.9, tau=0.35, bright=1800):
    n = noise(d)
    body = lowpass(n, glide(bright, 120, d, 0.4)) * expdecay(len(n), tau)
    sub = thump(90, 35, d, tau * 0.8)
    return body * 1.4 + sub


# ------------------------------------------------------------------- elements

def fire_cast():
    return mix(whoosh(0.32, 400, 3000) * 0.8, crackle(0.4, 220, 0.18) * 0.5, thump(220, 90, 0.2, 0.06) * 0.4)


def fire_hit():
    return mix(boom(0.45, 0.12, 2600) * 0.7, crackle(0.5, 300, 0.2) * 0.6)


def ice_cast():
    return mix(shimmer([1568, 2093, 2637, 3136], 0.5, 0.25, 0.025) * 0.5,
               bandpass(noise(0.3), 3000, 9000) * env(int(SR * 0.3), 0.01, 0.29) * 0.4)


def ice_hit():
    n = int(SR * 0.35)
    shatter = np.zeros(n)
    for _ in range(12):
        f = rng.uniform(2500, 6500)
        shatter += at(fm_bell(f, 0.2, 1.41, 1.2, 0.05), rng.uniform(0, 0.08), 0.35)
    return mix(shatter * 0.5, highpass(noise(0.25), 3000) * expdecay(int(SR * 0.25), 0.05) * 0.6, thump(300, 120, 0.15, 0.04) * 0.3)


def nature_cast():
    rustle = bandpass(noise(0.4), 800, 4000) * (0.6 + 0.4 * np.sin(2 * np.pi * 18 * t_(0.4))) * env(int(SR * 0.4), 0.05, 0.35)
    pluck = osc(glide(420, 380, 0.3), 0.3, 'tri') * expdecay(int(SR * 0.3), 0.09)
    return mix(rustle * 0.7, at(pluck, 0.02) * 0.5, at(fm_bell(880, 0.4, 2, 1, 0.15), 0.05) * 0.25)


def nature_hit():
    thwack = lowpass(noise(0.2), 2500) * expdecay(int(SR * 0.2), 0.04)
    return mix(thwack * 0.9, thump(180, 80, 0.2, 0.05) * 0.6, bandpass(noise(0.3), 1500, 5000) * expdecay(int(SR * 0.3), 0.08) * 0.4)


def shadow_cast():
    d = 0.5
    low = osc(glide(110, 55, d), d, 'saw')
    low = lowpass(low, 600) * env(int(SR * d), 0.08, 0.4)
    return mix(whoosh(0.45, 200, 1200, up=False) * 0.7, low * 0.5, at(fm_bell(233, 0.4, 1.5, 3, 0.15), 0.03) * 0.3)


def shadow_hit():
    slash = bandpass(noise(0.18), 1500, 7000) * env(int(SR * 0.18), 0.002, 0.17)
    return mix(slash * 0.8, thump(140, 50, 0.3, 0.08) * 0.6, lowpass(osc(70, 0.3, 'saw'), 400) * expdecay(int(SR * 0.3), 0.1) * 0.3)


def earth_cast():
    swing = bandpass(noise(0.3), 150, glide(300, 900, 0.3)) * env(int(SR * 0.3), 0.15, 0.15)
    return mix(swing * 0.9, at(thump(90, 40, 0.3, 0.1), 0.18) * 0.5)


def earth_hit():
    rocks = crackle(0.4, 120, 0.15) * 0.4
    return mix(boom(0.55, 0.16, 900) * 0.9, thump(70, 30, 0.4, 0.15) * 0.8, rocks)


def astral_cast():
    twang = osc(glide(196, 190, 0.35), 0.35, 'tri') * expdecay(int(SR * 0.35), 0.12)
    sparkle = shimmer([2349, 2960, 3520], 0.45, 0.2, 0.03)
    return mix(twang * 0.6, at(whoosh(0.2, 1000, 5000), 0.03) * 0.4, at(sparkle, 0.04) * 0.35)


def astral_hit():
    thunk = lowpass(noise(0.12), 3000) * expdecay(int(SR * 0.12), 0.03)
    return mix(thunk * 0.8, thump(260, 110, 0.15, 0.04) * 0.5, shimmer([3136, 3951], 0.3, 0.12, 0.02) * 0.3)


def glass_cast():
    tings = mix(fm_bell(3520, 0.35, 1.37, 2, 0.12), at(fm_bell(4186, 0.3, 1.37, 2, 0.1), 0.05))
    return mix(tings * 0.45, whoosh(0.22, 2000, 7000) * 0.45)


def glass_hit():
    n = int(SR * 0.3)
    s = np.zeros(n)
    for _ in range(8):
        s += at(fm_bell(rng.uniform(3000, 7000), 0.15, 1.73, 2, 0.04), rng.uniform(0, 0.06), 0.3)
    return mix(s * 0.5, highpass(noise(0.12), 2500) * expdecay(int(SR * 0.12), 0.03) * 0.6)


def ult(kind):
    base = {
        'fire': lambda: mix(boom(1.2, 0.5, 3000) * 0.8, crackle(1.2, 260, 0.6) * 0.6, whoosh(0.6, 200, 3000)),
        'ice': lambda: mix(shimmer([1046, 1318, 1568, 2093, 2637], 1.2, 0.6, 0.05) * 0.6, ice_hit() * 0.7, at(boom(0.8, 0.3, 1200), 0.1) * 0.4),
        'nature': lambda: mix(nature_cast() * 0.8, at(earth_hit(), 0.15) * 0.6, at(shimmer([659, 880, 1318], 1.0, 0.5, 0.06), 0.05) * 0.4),
        'shadow': lambda: mix(shadow_cast() * 1.0, at(lowpass(osc(glide(80, 30, 1.2), 1.2, 'saw'), 500) * env(int(SR * 1.2), 0.2, 1.0), 0.0) * 0.6, at(shadow_hit(), 0.3) * 0.6),
        'earth': lambda: mix(earth_cast(), at(boom(1.3, 0.55, 700), 0.2) * 1.2, at(crackle(1.0, 160, 0.4), 0.25) * 0.5),
        'astral': lambda: mix(shimmer([1568, 1976, 2349, 2960, 3520], 1.3, 0.7, 0.07) * 0.6, whoosh(1.0, 300, 6000) * 0.6, at(astral_hit(), 0.6) * 0.5),
        'glass': lambda: mix(glass_hit(), at(glass_hit(), 0.12), at(glass_hit(), 0.25), shimmer([2637, 3520, 4186], 1.0, 0.5, 0.04) * 0.4),
    }[kind]()
    return reverb(base, 0.3, 0.7)


# ---------------------------------------------------------------- the list

def ui_click():
    return mix(osc(1800, 0.05) * expdecay(int(SR * 0.05), 0.012), highpass(noise(0.02), 3000) * expdecay(int(SR * 0.02), 0.004) * 0.4)


def ui_select():
    return fm_bell(1318, 0.18, 2, 0.8, 0.06)


def ui_confirm():
    return reverb(mix(fm_bell(659, 0.5, 2, 1.2, 0.2), at(fm_bell(988, 0.5, 2, 1.2, 0.2), 0.07)), 0.25, 0.4)


def ui_error():
    return mix(osc(220, 0.12, 'square') * env(int(SR * 0.12), 0.005, 0.1), at(osc(165, 0.16, 'square') * env(int(SR * 0.16), 0.005, 0.15), 0.1)) * 0.3


def ui_match_found():
    horn = lambda f, d: lowpass(osc(f, d, 'saw'), 1400) * env(int(SR * d), 0.06, 0.1, 0.8, 0.25)
    x = mix(horn(220, 0.5), horn(277, 0.5) * 0.7, at(horn(330, 0.9), 0.35), at(horn(440, 0.9) * 0.6, 0.35))
    return reverb(x, 0.35, 0.8)


def ui_lock():
    return mix(thump(300, 120, 0.15, 0.04), at(fm_bell(1046, 0.4, 2, 1.5, 0.15), 0.02) * 0.6)


def ui_buy():
    coins = np.zeros(int(SR * 0.6))
    for i in range(6):
        coins += at(fm_bell(rng.uniform(2200, 3400), 0.2, 2.76, 1.4, 0.05), i * 0.06 + rng.uniform(0, 0.02), 0.6)
    return mix(coins * 0.6, at(ui_confirm(), 0.2) * 0.5)


def ui_invite():
    return mix(fm_bell(880, 0.4, 2, 1, 0.15), at(fm_bell(1174, 0.4, 2, 1, 0.15), 0.1), at(fm_bell(1568, 0.5, 2, 1, 0.2), 0.2)) * 0.5


def ui_rankup():
    notes = [523, 659, 784, 1046]
    x = mix(*[at(fm_bell(f, 0.9, 2, 1.6, 0.4), i * 0.09) for i, f in enumerate(notes)])
    return reverb(x, 0.35, 0.8)


def countdown_tick():
    return fm_bell(784, 0.25, 2, 1, 0.08)


def fight_start():
    return reverb(mix(fm_bell(1046, 0.6, 2, 2, 0.25), boom(0.5, 0.15, 1500) * 0.5, whoosh(0.3, 400, 4000) * 0.4), 0.3, 0.6)


def zone_warning():
    d = 0.9
    tone = osc(440 + 60 * np.sin(2 * np.pi * 3 * t_(d)), d, 'tri') * env(int(SR * d), 0.05, 0.1, 0.7, 0.3)
    return reverb(tone * 0.6, 0.3, 0.5)


def zone_shrink():
    d = 1.6
    rumble = lowpass(noise(d), 180) * env(int(SR * d), 0.4, 0.3, 0.6, 0.6)
    hum = lowpass(osc(glide(60, 45, d), d, 'saw'), 300) * env(int(SR * d), 0.3, 0.4, 0.5, 0.6)
    return mix(rumble * 1.2, hum * 0.4, shimmer([1318, 1760], d, 0.8, 0.2) * 0.15)


def level_up():
    x = mix(*[at(fm_bell(f, 0.7, 2, 1.4, 0.3), i * 0.07) for i, f in enumerate([784, 988, 1175, 1568])])
    return reverb(mix(x, whoosh(0.4, 600, 5000) * 0.3), 0.3, 0.6)


def aug_offer():
    return reverb(shimmer([1175, 1480, 1760], 0.8, 0.4, 0.08), 0.35, 0.6)


def aug_pick():
    return reverb(mix(fm_bell(587, 0.6, 2, 2, 0.25), at(fm_bell(880, 0.6, 2, 2, 0.25), 0.06), thump(200, 80, 0.2, 0.05) * 0.4), 0.3, 0.5)


def pickup_item():
    return mix(bandpass(noise(0.08), 1000, 5000) * expdecay(int(SR * 0.08), 0.02) * 0.6, at(fm_bell(1318, 0.25, 2, 1, 0.08), 0.02) * 0.6)


def pickup_orb():
    return mix(fm_bell(1760, 0.3, 1.5, 1.2, 0.1), at(fm_bell(2349, 0.3, 1.5, 1.2, 0.1), 0.05)) * 0.6


def pickup_echo():
    return reverb(mix(shadow_cast() * 0.4, shimmer([987, 1318, 1975], 0.8, 0.4, 0.06) * 0.6), 0.35, 0.7)


def chest_open():
    creak = bandpass(osc(glide(140, 220, 0.4), 0.4, 'saw'), 300, 1500) * env(int(SR * 0.4), 0.05, 0.35) * 0.4
    return mix(creak, at(thump(160, 70, 0.2, 0.05), 0.35) * 0.6, at(shimmer([1568, 2093, 2637], 0.6, 0.3, 0.04), 0.38) * 0.5)


def potion():
    d = 0.5
    gl = np.zeros(int(SR * d))
    for i in range(5):
        gl += at(osc(glide(300 + i * 40, 600 + i * 60, 0.07), 0.07) * env(int(SR * 0.07), 0.005, 0.06), i * 0.08, d)
    return mix(gl * 0.5, at(shimmer([1046, 1318], 0.4, 0.2, 0.05), 0.35) * 0.4)


def heal():
    return reverb(shimmer([784, 1046, 1318, 1568], 0.7, 0.35, 0.05), 0.3, 0.5) * 0.7


def shield():
    d = 0.5
    hum = osc(220 + 30 * np.sin(2 * np.pi * 12 * t_(d)), d) * env(int(SR * d), 0.02, 0.45)
    return mix(hum * 0.5, fm_bell(659, 0.5, 3, 2, 0.2) * 0.4)


def kill():
    x = mix(boom(0.5, 0.15, 2000) * 0.5, at(fm_bell(523, 0.9, 2, 2.5, 0.4), 0.02), at(fm_bell(784, 0.9, 2, 2.5, 0.4), 0.08))
    return reverb(x, 0.35, 0.7)


def death():
    d = 1.4
    fall = lowpass(osc(glide(220, 55, d, 0.7), d, 'saw'), 800) * env(int(SR * d), 0.02, 0.5, 0.4, 0.8)
    return reverb(mix(fall * 0.5, boom(0.8, 0.3, 600) * 0.6), 0.4, 0.8)


def respawn():
    return reverb(mix(whoosh(0.6, 200, 4000) * 0.6, at(shimmer([523, 784, 1046, 1568], 0.9, 0.45, 0.07), 0.25) * 0.6), 0.35, 0.7)


def victory():
    notes = [(523, 0), (659, 0.15), (784, 0.3), (1046, 0.45), (784, 0.75), (1046, 0.9)]
    x = mix(*[at(fm_bell(f, 1.4, 2, 2, 0.6) + lowpass(osc(f / 2, 1.4, 'saw'), 900) * env(int(SR * 1.4), 0.05, 0.4, 0.4, 0.6) * 0.3, t0) for f, t0 in notes])
    return reverb(x, 0.4, 0.9)


def defeat():
    notes = [(392, 0), (349, 0.35), (311, 0.7), (196, 1.05)]
    x = mix(*[at(lowpass(osc(f, 1.2, 'saw'), 700) * env(int(SR * 1.2), 0.08, 0.4, 0.5, 0.6), t0) for f, t0 in notes])
    return reverb(x * 0.6, 0.45, 0.9)


def stun():
    d = 0.5
    birds = np.zeros(int(SR * d))
    for i in range(3):
        birds += at(osc(glide(1800, 2400, 0.1), 0.1) * env(int(SR * 0.1), 0.01, 0.09), i * 0.12, d)
    return mix(thump(200, 80, 0.2, 0.05) * 0.6, birds * 0.3)


def blink():
    return mix(whoosh(0.18, 1500, 7000) * 0.6, at(fm_bell(1760, 0.3, 1.41, 3, 0.08), 0.12) * 0.4, at(thump(400, 150, 0.1, 0.03), 0.15) * 0.3)


def dash():
    return whoosh(0.3, 300, 2500)


def explosion():
    return reverb(boom(1.1, 0.4, 2400), 0.25, 0.6)


def meteor():
    return mix(whoosh(0.4, 3000, 300, up=False) * 0.5, at(boom(0.7, 0.25, 1800), 0.3))


def revive():
    return reverb(shimmer([659, 880, 1175], 0.9, 0.45, 0.1), 0.3, 0.6)


def mon_hit():
    return mix(lowpass(noise(0.15), 1800) * expdecay(int(SR * 0.15), 0.04), thump(150, 70, 0.18, 0.05) * 0.5)


def mon_attack():
    growl = lowpass(osc(glide(110, 80, 0.4) + 15 * np.sin(2 * np.pi * 30 * t_(0.4)), 0.4, 'saw'), 700) * env(int(SR * 0.4), 0.05, 0.3, 0.3, 0.1)
    return mix(growl * 0.6, at(bandpass(noise(0.15), 800, 3000) * env(int(SR * 0.15), 0.01, 0.14), 0.25) * 0.5)


def mon_roar():
    d = 1.8
    f = glide(90, 60, d) + 12 * np.sin(2 * np.pi * 22 * t_(d))
    roar = lowpass(osc(f, d, 'saw') + 0.6 * bandpass(noise(d), 200, 1500), 1200) * env(int(SR * d), 0.15, 0.4, 0.6, 0.8)
    return reverb(roar, 0.45, 1.0)


def mon_die():
    d = 0.6
    yelp = lowpass(osc(glide(300, 90, d), d, 'saw'), 1200) * env(int(SR * d), 0.01, 0.5)
    return mix(yelp * 0.5, thump(120, 40, 0.4, 0.12) * 0.5)


def epic_die():
    return reverb(mix(mon_roar() * 0.6, at(boom(1.4, 0.6, 1500), 0.3) * 0.9, at(shimmer([523, 659, 784, 1046], 1.5, 0.8, 0.1), 0.6) * 0.5), 0.35, 0.9)


def bulb_burst():
    pop = lowpass(noise(0.12), 3000) * expdecay(int(SR * 0.12), 0.025)
    puff = bandpass(noise(0.6), 300, 2000) * env(int(SR * 0.6), 0.01, 0.55)
    return mix(pop * 1.0, puff * 0.6, thump(160, 60, 0.3, 0.08) * 0.7, at(whoosh(0.4, 500, 3500), 0.05) * 0.5)


def fruit_pop():
    return mix(osc(glide(500, 900, 0.06), 0.06) * expdecay(int(SR * 0.06), 0.02) * 0.6, at(fm_bell(1046, 0.3, 2, 1, 0.1), 0.03) * 0.4,
               at(fm_bell(1318, 0.3, 2, 1, 0.1), 0.08) * 0.4)


def bloom_reveal():
    d = 1.0
    sweep = shimmer([880, 1318, 1760, 2637], d, 0.5, 0.08)
    hum = osc(glide(330, 660, d), d) * env(int(SR * d), 0.2, 0.8) * 0.3
    return reverb(mix(sweep * 0.6, hum), 0.4, 0.8)


def crystal_fuse():
    d = 0.7
    f = glide(800, 3200, d, 2.0)
    s = osc(f, d, 'square') * env(int(SR * d), 0.01, 0.0, 1.0, 0.02, sus_t=d - 0.03)
    trem = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * glide(8, 30, d) * t_(d)))
    return mix(lowpass(s, 3000) * trem * 0.3, highpass(noise(d), 4000) * np.linspace(0.1, 0.5, int(SR * d)) * 0.3)


def crystal_boom():
    return reverb(mix(boom(0.9, 0.3, 3500) * 0.9, glass_hit() * 0.8, at(glass_hit(), 0.05) * 0.6), 0.3, 0.6)


def wind_launch():
    d = 0.7
    gust = bandpass(noise(d), 200, glide(800, 4000, d)) * env(int(SR * d), 0.08, 0.6)
    return mix(gust, thump(130, 60, 0.2, 0.05) * 0.4)


def land():
    return mix(thump(110, 45, 0.25, 0.07) * 0.8, lowpass(noise(0.2), 1500) * expdecay(int(SR * 0.2), 0.05) * 0.4)


def ult_enemy():
    """Enemy ultimate nearby: low brass-like horn swelling into a hit, with
    a dissonant tritone so it reads as a threat."""
    d = 1.1
    n = int(SR * d)
    horn = mix(osc(glide(73, 69, d), d, 'saw') * 0.6, osc(glide(104, 98, d), d, 'saw') * 0.45,
               osc(glide(146, 139, d), d, 'square') * 0.2)
    horn = lowpass(horn, 900) * env(n, 0.12, 0.5, 0.6, 0.35)
    hit = at(mix(boom(0.7, 0.28, 1400) * 0.9, thump(90, 35, 0.5, 0.18)), 0.18, d)
    rumble = lowpass(noise(d), 220) * env(n, 0.3, 0.4, 0.5, 0.3) * 0.5
    return reverb(mix(horn, hit, rumble), 0.28, 0.75)


def ult_ally():
    """Allied ultimate: short bright rising chime (reassuring, softer)."""
    return reverb(mix(shimmer([784, 988, 1175, 1568], 0.6, 0.3, 0.02) * 0.6,
                      at(fm_bell(2093, 0.4, 2.0, 1.5, 0.15) * 0.4, 0.08, 0.6)), 0.3, 0.6)


def ping(kind):
    if kind == 'danger':  # two quick descending alerts
        a = fm_bell(1320, 0.18, 1.5, 2.0, 0.06)
        return mix(a, at(fm_bell(990, 0.25, 1.5, 2.0, 0.08), 0.12, 0.4))
    if kind == 'attack':  # sharp metallic hit
        return mix(fm_bell(880, 0.3, 3.1, 3.0, 0.08), highpass(noise(0.05), 3000) * expdecay(int(SR * 0.05), 0.01) * 0.4)
    if kind == 'go':  # rising pair
        return mix(fm_bell(660, 0.2, 2.0, 1.2, 0.07), at(fm_bell(990, 0.3, 2.0, 1.2, 0.1), 0.1, 0.4))
    return mix(fm_bell(1175, 0.35, 2.4, 1.6, 0.12), at(fm_bell(1568, 0.3, 2.4, 1.6, 0.1), 0.06, 0.4))  # spotted


SFX = {
    'ult_enemy': ult_enemy, 'ult_ally': ult_ally,
    'ping_danger': lambda: ping('danger'), 'ping_attack': lambda: ping('attack'),
    'ping_go': lambda: ping('go'), 'ping_spot': lambda: ping('spot'),
    'ui_click': ui_click, 'ui_select': ui_select, 'ui_confirm': ui_confirm, 'ui_error': ui_error,
    'ui_match_found': ui_match_found, 'ui_lock': ui_lock, 'ui_buy': ui_buy, 'ui_invite': ui_invite,
    'ui_rankup': ui_rankup,
    'countdown': countdown_tick, 'fight_start': fight_start, 'zone_warning': zone_warning,
    'zone_shrink': zone_shrink, 'level_up': level_up, 'aug_offer': aug_offer, 'aug_pick': aug_pick,
    'pickup_item': pickup_item, 'pickup_orb': pickup_orb, 'pickup_echo': pickup_echo,
    'chest_open': chest_open, 'potion': potion, 'heal': heal, 'shield': shield, 'kill': kill,
    'death': death, 'respawn': respawn, 'victory': victory, 'defeat': defeat, 'stun': stun,
    'blink': blink, 'dash': dash, 'explosion': explosion, 'meteor': meteor, 'revive': revive,
    'mon_hit': mon_hit, 'mon_attack': mon_attack, 'mon_roar': mon_roar, 'mon_die': mon_die,
    'epic_die': epic_die,
    'bulb_burst': bulb_burst, 'fruit_pop': fruit_pop, 'bloom_reveal': bloom_reveal,
    'crystal_fuse': crystal_fuse, 'crystal_boom': crystal_boom, 'wind_launch': wind_launch, 'land': land,
}
for el, (c, h) in {
    'fire': (fire_cast, fire_hit), 'ice': (ice_cast, ice_hit), 'nature': (nature_cast, nature_hit),
    'shadow': (shadow_cast, shadow_hit), 'earth': (earth_cast, earth_hit),
    'astral': (astral_cast, astral_hit), 'glass': (glass_cast, glass_hit),
}.items():
    SFX[el + '_cast'] = c
    SFX[el + '_hit'] = h
    SFX['ult_' + el] = (lambda k: (lambda: ult(k)))(el)


# ------------------------------------------------------------------- music

NOTE = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}


def hz(name):
    n, o = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((NOTE[n] + 12 * (o - 4) - 9) / 12)


def pad(freqs, d, bright=900):
    x = np.zeros(int(SR * d))
    for f in freqs:
        for det in (-0.004, 0.0, 0.005):
            x += osc(f * (1 + det), d, 'saw', phase=rng.uniform(0, 6))
    x = lowpass(x, bright)
    return x * env(len(x), d * 0.3, d * 0.2, 0.8, d * 0.4)


def music(name, bpm, chords, melody, drums, bars_per_chord=2, bright=900):
    beat = 60 / bpm
    bar = beat * 4
    total = bar * bars_per_chord * len(chords)
    out = np.zeros(int(SR * total) + SR)
    # pads + bass
    for i, ch in enumerate(chords):
        t0 = i * bar * bars_per_chord
        d = bar * bars_per_chord
        p = pad([hz(n) for n in ch], d + 0.4, bright) * 0.16
        out[int(t0 * SR): int(t0 * SR) + len(p)] += p[: len(out) - int(t0 * SR)]
        root = hz(ch[0]) / 2
        for b in range(bars_per_chord * 4):
            if drums and b % 2 == 1:
                continue
            bt = t0 + b * beat
            bs = lowpass(osc(root, beat * 0.9, 'saw'), 300) * env(int(SR * beat * 0.9), 0.01, beat * 0.5, 0.3, 0.1) * 0.22
            k = int(bt * SR)
            out[k:k + len(bs)] += bs[: len(out) - k]
    # melody (bells)
    for f, t0, dur in melody:
        if f is None:
            continue
        b = fm_bell(hz(f), dur * beat + 0.8, 2.0, 1.2, dur * beat * 0.6 + 0.2) * 0.22
        k = int(t0 * beat * SR)
        out[k:k + len(b)] += b[: len(out) - k]
    # drums
    if drums:
        steps = int(total / (beat / 2))
        for s in range(steps):
            k = int(s * beat / 2 * SR)
            if s % 8 in (0, 5):
                kk = thump(110, 40, 0.3, 0.1) * 0.5
            elif s % 8 == 4:
                kk = mix(bandpass(noise(0.2), 600, 4000) * expdecay(int(SR * 0.2), 0.05) * 0.25, thump(200, 120, 0.15, 0.04) * 0.15)
            else:
                kk = highpass(noise(0.05), 6000) * expdecay(int(SR * 0.05), 0.012) * 0.06
            out[k:k + len(kk)] += kk[: len(out) - k]
    out = reverb(out, 0.25, 0.9)
    n = int(SR * total)
    loop = out[:n].copy()
    tail = out[n:n + SR]
    loop[: len(tail)] += tail  # seamless loop: fold the reverb tail
    save(name, loop, 0.7, 'music')


def build_music():
    # Menu: slow, dark-fantasy, D minor, bells over pads.
    chords = [['D3', 'F3', 'A3'], ['A#2', 'D3', 'F3'], ['G2', 'A#2', 'D3'], ['A2', 'C#3', 'E3']]
    mel = []
    seq = [('A4', 0, 2), ('F4', 2, 1), ('G4', 3, 1), ('A4', 4, 3), ('D5', 8, 2), ('C5', 10, 1), ('A#4', 11, 1),
           ('A4', 12, 4), ('G4', 16, 2), ('A#4', 18, 2), ('A4', 20, 2), ('F4', 22, 2), ('E4', 24, 3), ('C#5', 28, 2), ('D5', 30, 2)]
    for f, b, d in seq:
        mel.append((f, b, d))
    music('menu', 72, chords, mel, drums=False, bars_per_chord=2, bright=800)
    # Match: tense, driving, E minor.
    chords = [['E3', 'G3', 'B3'], ['C3', 'E3', 'G3'], ['D3', 'F#3', 'A3'], ['B2', 'D#3', 'F#3']]
    seq = [('B4', 0, 1), ('E5', 1, 1), ('D5', 2, 1), ('B4', 3, 1), ('G4', 8, 1), ('A4', 9, 1), ('B4', 10, 2),
           ('F#4', 16, 1), ('A4', 17, 1), ('D5', 18, 2), ('D#5', 24, 2), ('F#5', 26, 2), ('B4', 28, 4)]
    music('match', 104, chords, seq, drums=True, bars_per_chord=2, bright=1300)


if __name__ == '__main__':
    import sys
    only = sys.argv[1:]
    try:
        from gen_sounds2 import OWNED
    except ImportError:
        OWNED = set()
    for k, f in SFX.items():
        if only and k not in only:
            continue
        if not only and k in OWNED:
            continue
        save(k, f())
        print('sfx', k)
    if not only or 'music' in only:
        build_music()
        print('music done')
