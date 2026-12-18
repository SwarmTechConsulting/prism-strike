#!/usr/bin/env python3
"""Generates PrismStrike's sound effects and music from code.

Everything here is synthesised (oscillators, filtered noise, envelopes, a
convolution reverb), so the audio is original and needs no licence. Run from
the repository root:

    pip install numpy scipy
    python3 godot/tools/audio/generate.py

Writes 16-bit WAV effects to godot/art/audio/sfx/ and Ogg Vorbis music loops to
godot/art/audio/music/ (music needs ffmpeg with libvorbis on PATH).
Output is deterministic: the same script always gives the same files.
"""

import os
import subprocess
import tempfile
import wave

import numpy as np
from scipy import signal

SFX_RATE = 32000
MUSIC_RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "art", "audio"))

rng = np.random.default_rng(7)
R = SFX_RATE


# ------------------------------------------------------------------ building blocks
def t_axis(seconds, rate=None):
    return np.arange(int(seconds * (rate or R))) / (rate or R)


def noise(seconds, rate=None):
    return rng.uniform(-1, 1, int(seconds * (rate or R)))


def env(n, attack, decay, rate=None, curve=1.0):
    """Attack then exponential-ish decay, `n` samples long."""
    rate = rate or R
    t = np.arange(n) / rate
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    d = np.exp(-np.maximum(t - attack, 0) / max(decay, 1e-4)) ** curve
    return a * d


def adsr(n, a, d, s, r, rate=None):
    rate = rate or R
    out = np.full(n, s, dtype=float)
    na, nd, nr = int(a * rate), int(d * rate), int(r * rate)
    na = min(na, n)
    out[:na] = np.linspace(0, 1, na, endpoint=False)
    nd = min(nd, n - na)
    out[na:na + nd] = np.linspace(1, s, nd, endpoint=False)
    nr = min(nr, n)
    if nr > 0:
        out[n - nr:] *= np.linspace(1, 0, nr)
    return out


def sweep(f0, f1, seconds, rate=None, shape="sine", exp=True):
    rate = rate or R
    n = int(seconds * rate)
    f = np.geomspace(f0, f1, n) if exp else np.linspace(f0, f1, n)
    ph = 2 * np.pi * np.cumsum(f) / rate
    return wave_shape(ph, shape)


def osc(freq, seconds, rate=None, shape="sine", detune=0.0, phase=0.0):
    rate = rate or R
    t = t_axis(seconds, rate)
    ph = 2 * np.pi * freq * (1 + detune) * t + phase
    return wave_shape(ph, shape)


def wave_shape(ph, shape):
    if shape == "sine":
        return np.sin(ph)
    if shape == "saw":
        return 2 * ((ph / (2 * np.pi)) % 1.0) - 1
    if shape == "square":
        return np.sign(np.sin(ph))
    if shape == "tri":
        return 2 * np.abs(2 * ((ph / (2 * np.pi)) % 1.0) - 1) - 1
    raise ValueError(shape)


def lp(x, cutoff, rate=None, order=2):
    rate = rate or R
    b, a = signal.butter(order, min(cutoff, rate * 0.45) / (rate / 2), "low")
    return signal.lfilter(b, a, x)


def hp(x, cutoff, rate=None, order=2):
    rate = rate or R
    b, a = signal.butter(order, cutoff / (rate / 2), "high")
    return signal.lfilter(b, a, x)


def bp(x, lo, hi, rate=None, order=2):
    rate = rate or R
    b, a = signal.butter(order, [lo / (rate / 2), min(hi, rate * 0.45) / (rate / 2)], "band")
    return signal.lfilter(b, a, x)


def sweep_lp(x, f0, f1, rate=None):
    """Low-pass whose cutoff glides from f0 to f1, processed in short blocks."""
    rate = rate or R
    out = np.zeros_like(x)
    block = 256
    cuts = np.geomspace(f0, f1, max(1, len(x) // block + 1))
    zi = None
    for i, c in enumerate(cuts):
        seg = x[i * block:(i + 1) * block]
        if len(seg) == 0:
            break
        b, a = signal.butter(2, min(c, rate * 0.45) / (rate / 2), "low")
        if zi is None:
            zi = signal.lfilter_zi(b, a) * 0
        y, zi = signal.lfilter(b, a, seg, zi=zi)
        out[i * block:i * block + len(seg)] = y
    return out


def reverb(x, seconds=1.2, mix=0.25, rate=None, bright=6000, loop=False):
    """Convolution with decaying filtered noise. With loop=True the tail wraps
    around to the start, so a music loop stays seamless."""
    rate = rate or R
    n = int(seconds * rate)
    ir = rng.uniform(-1, 1, n) * np.exp(-np.arange(n) / (rate * seconds / 5.0))
    ir = lp(ir, bright, rate)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    if loop:
        size = len(x)
        wet = np.real(np.fft.ifft(np.fft.fft(x, size) * np.fft.fft(ir[:size], size)))
        return x * (1 - mix) + wet * mix * 1.6
    wet = pad_to(signal.fftconvolve(x, ir), len(x) + n)
    dry = np.concatenate([x, np.zeros(n)])
    return dry * (1 - mix) + wet * mix * 1.6


def pad_to(x, n):
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n]


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def mixg(gen):
    return mix(*list(gen))


def at(x, seconds, total=None):
    """Delay x by `seconds` (with leading silence)."""
    z = np.concatenate([np.zeros(int(seconds * R)), x])
    return pad_to(z, total) if total else z


def soft_clip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def normalise(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def trim_tail(x, floor=0.003):
    """Drop the near-silent end of a reverb tail."""
    loud = np.nonzero(np.abs(x) > floor)[0]
    return x[: loud[-1] + 1] if len(loud) else x


def fade_tail(x, seconds=0.01, rate=None):
    n = min(len(x), int(seconds * (rate or R)))
    if n > 0:
        x = x.copy()
        x[-n:] *= np.linspace(1, 0, n)
    return x


def write_wav(path, x, rate, stereo=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = np.clip(x, -1, 1)
    pcm = (data * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2 if stereo else 1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())


SFX = {}


def sfx(name):
    def deco(fn):
        SFX[name] = fn
        return fn
    return deco


# ------------------------------------------------------------------ weapons
@sfx("shotgun")
def _shotgun():
    n = noise(0.55)
    crack = hp(n, 1800) * env(len(n), 0.001, 0.025)
    body = lp(n, 1400) * env(len(n), 0.002, 0.11) * 1.6
    thump = sweep(140, 45, 0.55) * env(len(n), 0.001, 0.09) * 1.3
    tail = lp(n, 600) * env(len(n), 0.01, 0.25) * 0.4
    return reverb(soft_clip(crack + body + thump + tail, 2.2), 0.6, 0.18)


@sfx("sniper")
def _sniper():
    d = 0.9
    n = noise(d)
    crack = hp(n, 2500) * env(len(n), 0.0005, 0.012) * 1.4
    zap = sweep(3800, 220, d) * env(len(n), 0.001, 0.09) * 0.7
    ring = (osc(1320, d) + 0.5 * osc(1980, d)) * env(len(n), 0.002, 0.35) * 0.18
    boom = sweep(110, 38, d) * env(len(n), 0.001, 0.14) * 1.2
    body = lp(n, 900) * env(len(n), 0.002, 0.08)
    return reverb(soft_clip(crack + zap + ring + boom + body, 1.8), 1.4, 0.28)


@sfx("auto")
def _auto():
    d = 0.22
    n = noise(d)
    crack = bp(n, 1500, 7000) * env(len(n), 0.0005, 0.018)
    body = lp(n, 1800) * env(len(n), 0.001, 0.03)
    thump = sweep(220, 70, d) * env(len(n), 0.001, 0.025) * 0.9
    zip_ = sweep(1600, 600, d, shape="tri") * env(len(n), 0.001, 0.02) * 0.25
    return reverb(soft_clip(crack + body + thump + zip_, 2.0), 0.35, 0.14)


@sfx("burst")
def _burst():
    d = 0.24
    n = noise(d)
    laser = sweep(2400, 500, d, shape="square") * env(len(n), 0.0005, 0.03) * 0.3
    laser = lp(laser, 6000)
    crack = hp(n, 3000) * env(len(n), 0.0005, 0.01)
    body = sweep(300, 90, d) * env(len(n), 0.001, 0.03) * 0.8
    return reverb(soft_clip(laser + crack + body, 1.6), 0.4, 0.16)


@sfx("drone")
def _drone():
    d = 0.18
    z = sweep(2600, 900, d, shape="square") * env(int(d * R), 0.001, 0.03) * 0.35
    return lp(z, 7000) + hp(noise(d), 4000) * env(int(d * R), 0.0005, 0.006) * 0.4


@sfx("dry_fire")
def _dry():
    d = 0.08
    return bp(noise(d), 2000, 6000) * env(int(d * R), 0.0005, 0.008)


@sfx("reload_start")
def _reload_start():
    total = 0.35
    c1 = bp(noise(0.05), 1500, 6000) * env(int(0.05 * R), 0.0005, 0.01)
    c2 = bp(noise(0.08), 600, 3000) * env(int(0.08 * R), 0.001, 0.02) * 0.8
    slide = bp(noise(0.12), 2500, 9000) * adsr(int(0.12 * R), 0.02, 0.05, 0.6, 0.04) * 0.25
    return mix(c1, at(slide, 0.05), at(c2, 0.2))[: int(total * R)]


@sfx("reload_end")
def _reload_end():
    c = bp(noise(0.06), 900, 5000) * env(int(0.06 * R), 0.0005, 0.012)
    k = bp(noise(0.08), 1800, 8000) * env(int(0.08 * R), 0.0005, 0.008) * 0.9
    tone = osc(1650, 0.15) * env(int(0.15 * R), 0.001, 0.04) * 0.1
    return mix(c, at(k, 0.07), at(tone, 0.07))


@sfx("impact")
def _impact():
    d = 0.12
    return bp(noise(d), 1200, 8000) * env(int(d * R), 0.0005, 0.012) * 0.8 + sweep(900, 300, d) * env(int(d * R), 0.0005, 0.015) * 0.2


# ------------------------------------------------------------------ movement
@sfx("footstep")
def _footstep():
    d = 0.14
    n = noise(d)
    return lp(n, 1100) * env(len(n), 0.002, 0.02) * 0.9 + bp(n, 2500, 7000) * env(len(n), 0.001, 0.006) * 0.25


@sfx("jump")
def _jump():
    d = 0.22
    return bp(noise(d), 500, 3000) * adsr(int(d * R), 0.02, 0.1, 0.3, 0.08) * 0.5 + sweep(180, 320, d) * env(int(d * R), 0.01, 0.05) * 0.15


@sfx("land")
def _land():
    d = 0.25
    n = noise(d)
    return lp(n, 700) * env(len(n), 0.002, 0.045) * 1.2 + sweep(120, 50, d) * env(len(n), 0.001, 0.05) * 0.6


@sfx("slide")
def _slide():
    d = 0.6
    n = noise(d)
    return bp(n, 900, 5000) * adsr(len(n), 0.03, 0.2, 0.4, 0.25) * 0.5


# ------------------------------------------------------------------ abilities
@sfx("dash")
def _dash():
    d = 0.5
    n = noise(d)
    whoosh = sweep_lp(n, 400, 5000) * adsr(len(n), 0.05, 0.15, 0.4, 0.3)
    thrust = sweep(90, 160, d, shape="saw") * env(len(n), 0.01, 0.15) * 0.3
    return reverb(soft_clip(whoosh + lp(thrust, 900), 1.5), 0.6, 0.2)


@sfx("slam")
def _slam():
    d = 0.9
    n = noise(d)
    boom = sweep(160, 35, d) * env(len(n), 0.001, 0.2) * 1.4
    crack = hp(n, 1500) * env(len(n), 0.0005, 0.03)
    air = sweep_lp(n, 3000, 300) * env(len(n), 0.005, 0.25) * 0.6
    return reverb(soft_clip(boom + crack + air, 2.0), 1.0, 0.25)


@sfx("drone_deploy")
def _drone_deploy():
    notes = [1046, 1318, 1568, 2093]
    parts = [at(osc(f, 0.18, shape="tri") * env(int(0.18 * R), 0.003, 0.05) * 0.4, i * 0.06) for i, f in enumerate(notes)]
    hum = osc(220, 0.5, shape="saw") * adsr(int(0.5 * R), 0.05, 0.1, 0.5, 0.2) * 0.12
    return reverb(mix(*parts, lp(hum, 1200)), 0.8, 0.3)


@sfx("orb_launch")
def _orb():
    d = 0.8
    n = noise(d)
    roar = sweep_lp(n, 300, 3500) * adsr(len(n), 0.04, 0.2, 0.5, 0.4) * 0.7
    whoosh = sweep(200, 700, d, shape="saw") * env(len(n), 0.02, 0.2) * 0.2
    return reverb(soft_clip(roar + lp(whoosh, 2000), 1.4), 0.9, 0.25)


@sfx("heal_field")
def _heal_field():
    d = 1.4
    chord = sum(osc(f, d, shape="sine") * 0.25 for f in (523.25, 659.25, 783.99, 1046.5))
    sparkle = mixg(at(osc(f, 0.3) * env(int(0.3 * R), 0.002, 0.08) * 0.15, 0.08 * i) for i, f in enumerate((1568, 2093, 2637, 3136)))
    return reverb(mix(chord * adsr(len(chord), 0.08, 0.3, 0.6, 0.8), sparkle), 1.6, 0.4)


@sfx("mine_place")
def _mine_place():
    clunk = lp(noise(0.12), 1500) * env(int(0.12 * R), 0.001, 0.02)
    beep = osc(1760, 0.09, shape="square") * env(int(0.09 * R), 0.001, 0.03) * 0.15
    return mix(clunk, at(lp(beep, 5000), 0.12), at(lp(beep, 5000), 0.24))


@sfx("ability")
def _ability_generic():
    d = 0.35
    return sweep(300, 900, d) * adsr(int(d * R), 0.01, 0.1, 0.5, 0.15) * 0.5


# ------------------------------------------------------------------ ultimates
def _riser(d, f0, f1):
    n = noise(d)
    return sweep_lp(n, f0, f1) * np.linspace(0.1, 1, len(n)) * 0.5


@sfx("ult_overdrive")
def _ult_overdrive():
    d = 1.6
    riser = _riser(0.5, 300, 6000)
    roar = sum(osc(f, d, shape="saw", detune=dt) for f, dt in ((55, 0), (55, 0.01), (82.4, -0.006))) * 0.3
    roar = lp(roar, 900) * adsr(int(d * R), 0.05, 0.4, 0.6, 0.8)
    boom = sweep(120, 30, d) * env(int(d * R), 0.001, 0.3)
    return reverb(soft_clip(mix(riser, at(roar + boom, 0.45)), 1.8), 1.6, 0.3)


@sfx("ult_beam")
def _ult_beam():
    charge = sweep(200, 2400, 0.6, shape="saw") * np.linspace(0.05, 0.6, int(0.6 * R)) * 0.4
    charge = lp(charge, 5000)
    d = 1.3
    n = noise(d)
    blast = (lp(n, 2500) * 0.8 + sweep(1400, 120, d, shape="saw") * 0.35) * env(len(n), 0.002, 0.35)
    shimmer = sum(osc(f, d) for f in (880, 1320, 1760)) * env(len(n), 0.01, 0.5) * 0.12
    return reverb(soft_clip(mix(charge, at(lp(blast, 7000) + shimmer, 0.55)), 1.6), 2.0, 0.35)


@sfx("ult_aura")
def _ult_aura():
    d = 1.6
    n = noise(d)
    lfo = 0.5 + 0.5 * np.sin(2 * np.pi * 7 * t_axis(d))
    whirl = bp(n, 300, 3000) * lfo * adsr(len(n), 0.1, 0.3, 0.7, 0.6)
    hum = lp(osc(70, d, shape="saw") + osc(70, d, shape="saw", detune=0.02), 500) * 0.4 * adsr(len(n), 0.1, 0.3, 0.7, 0.6)
    return reverb(soft_clip(whirl + hum, 1.5), 1.2, 0.25)


@sfx("ult_barrage")
def _ult_barrage():
    d = 1.8
    whistle = mixg(at(sweep(2200 - 200 * i, 500, 0.9) * env(int(0.9 * R), 0.2, 0.5) * 0.12, 0.12 * i) for i in range(4))
    rumble = lp(noise(d), 200) * adsr(int(d * R), 0.3, 0.5, 0.7, 0.6) * 1.5
    return reverb(soft_clip(mix(whistle, rumble), 1.4), 1.6, 0.3)


@sfx("ult_turret")
def _ult_turret():
    clanks = mix(*[at(bp(noise(0.1), 800 + 300 * i, 5000) * env(int(0.1 * R), 0.001, 0.02), 0.11 * i) for i in range(5)])
    servo = sweep(300, 900, 0.6, shape="square") * adsr(int(0.6 * R), 0.02, 0.1, 0.6, 0.2) * 0.1
    lock = osc(1318, 0.25, shape="tri") * env(int(0.25 * R), 0.002, 0.08) * 0.35
    return reverb(mix(clanks, lp(servo, 2500), at(lock, 0.6), at(osc(1760, 0.25, shape="tri") * env(int(0.25 * R), 0.002, 0.08) * 0.3, 0.7)), 0.9, 0.25)


@sfx("ult_team_heal")
def _ult_team_heal():
    d = 2.2
    chord = sum(osc(f, d, shape="saw", detune=dt) for f in (261.6, 329.6, 392.0, 523.3) for dt in (-0.004, 0.004)) * 0.08
    chord = sweep_lp(chord, 400, 4000) * adsr(int(d * R), 0.3, 0.6, 0.6, 1.0)
    bell = mixg(at(osc(f, 0.8) * env(int(0.8 * R), 0.002, 0.25) * 0.2, 0.15 * i) for i, f in enumerate((1046, 1318, 1568, 2093)))
    return reverb(mix(chord, bell), 2.2, 0.45)


@sfx("ultimate")
def _ult_generic():
    return _ult_overdrive()


@sfx("ult_ready")
def _ult_ready():
    parts = [at(osc(f, 0.5, shape="tri") * env(int(0.5 * R), 0.003, 0.18) * 0.3, 0.07 * i) for i, f in enumerate((784, 1046.5, 1318.5, 1568))]
    return reverb(mix(*parts), 1.0, 0.3)


# ------------------------------------------------------------------ combat feedback
@sfx("explosion")
def _explosion():
    d = 1.4
    n = noise(d)
    crack = hp(n, 1200) * env(len(n), 0.0005, 0.03) * 1.2
    body = sweep_lp(n, 4000, 250) * env(len(n), 0.002, 0.3) * 1.4
    boom = sweep(90, 28, d) * env(len(n), 0.001, 0.35) * 1.6
    debris = bp(n, 2000, 8000) * env(len(n), 0.05, 0.25) * 0.2
    return reverb(soft_clip(crack + body + boom + debris, 2.4), 1.5, 0.3)


@sfx("hit")
def _hit():
    d = 0.08
    return (osc(2350, d, shape="tri") * 0.5 + osc(3520, d) * 0.2) * env(int(d * R), 0.0005, 0.018) * 0.8


@sfx("headshot")
def _headshot():
    d = 0.22
    ding = (osc(2637, d) + 0.6 * osc(3951, d) + 0.3 * osc(5274, d)) * env(int(d * R), 0.0005, 0.06) * 0.35
    tick = hp(noise(d), 5000) * env(int(d * R), 0.0005, 0.004) * 0.6
    return ding + tick


@sfx("kill")
def _kill():
    a = osc(1568, 0.12, shape="tri") * env(int(0.12 * R), 0.001, 0.05) * 0.45
    b = (osc(2349, 0.35, shape="tri") + osc(3136, 0.35) * 0.3) * env(int(0.35 * R), 0.001, 0.12) * 0.45
    thump = sweep(160, 60, 0.15) * env(int(0.15 * R), 0.001, 0.04) * 0.6
    return reverb(mix(a, thump, at(b, 0.07)), 0.6, 0.2)


@sfx("hurt")
def _hurt():
    d = 0.22
    n = noise(d)
    return lp(n, 1500) * env(len(n), 0.001, 0.04) + sweep(220, 90, d) * env(len(n), 0.001, 0.05) * 0.5


@sfx("death")
def _death():
    d = 1.2
    n = noise(d)
    shatter = mix(*[at(bp(noise(0.2), 2000 + 700 * i, 12000) * env(int(0.2 * R), 0.0005, 0.04) * 0.4, 0.04 * i) for i in range(6)])
    drop = sweep(500, 60, d) * env(len(n), 0.002, 0.3) * 0.5
    return reverb(mix(shatter, drop, lp(n, 500) * env(len(n), 0.001, 0.15) * 0.6), 1.4, 0.35)


@sfx("respawn")
def _respawn():
    d = 0.9
    rise = sweep(300, 1500, d, shape="tri") * adsr(int(d * R), 0.05, 0.3, 0.5, 0.3) * 0.25
    sparkle = mixg(at(osc(f, 0.3) * env(int(0.3 * R), 0.002, 0.09) * 0.18, 0.5 + 0.06 * i) for i, f in enumerate((1318, 1568, 2093)))
    return reverb(mix(rise, sparkle), 1.2, 0.35)


@sfx("heal")
def _heal():
    parts = [at(osc(f, 0.4) * env(int(0.4 * R), 0.004, 0.12) * 0.25, 0.05 * i) for i, f in enumerate((880, 1108.7, 1318.5))]
    return reverb(mix(*parts), 0.8, 0.35)


@sfx("pickup")
def _pickup():
    return reverb(mix(osc(988, 0.15, shape="tri") * env(int(0.15 * R), 0.002, 0.05) * 0.35, at(osc(1318.5, 0.3, shape="tri") * env(int(0.3 * R), 0.002, 0.1) * 0.35, 0.08)), 0.7, 0.3)


@sfx("streak")
def _streak():
    parts = [at(osc(f, 0.35, shape="saw") * env(int(0.35 * R), 0.003, 0.1) * 0.2, 0.08 * i) for i, f in enumerate((523, 659, 784, 1046))]
    return reverb(lp(mix(*parts), 5000), 1.0, 0.3)


# ------------------------------------------------------------------ interface
@sfx("ui_hover")
def _ui_hover():
    d = 0.05
    return osc(2800, d) * env(int(d * R), 0.001, 0.012) * 0.25


@sfx("ui_click")
def _ui_click():
    d = 0.1
    return (osc(1600, d, shape="tri") * 0.5 + bp(noise(d), 3000, 9000) * 0.3) * env(int(d * R), 0.0005, 0.02)


@sfx("ui_confirm")
def _ui_confirm():
    a = osc(1046.5, 0.2, shape="tri") * env(int(0.2 * R), 0.002, 0.06) * 0.35
    b = osc(1568, 0.35, shape="tri") * env(int(0.35 * R), 0.002, 0.1) * 0.35
    whoosh = sweep_lp(noise(0.4), 500, 6000) * adsr(int(0.4 * R), 0.05, 0.1, 0.3, 0.2) * 0.15
    return reverb(mix(a, at(b, 0.08), whoosh), 0.8, 0.3)


@sfx("ui_back")
def _ui_back():
    return osc(900, 0.12, shape="tri") * env(int(0.12 * R), 0.001, 0.04) * 0.3 + at(osc(600, 0.12, shape="tri") * env(int(0.12 * R), 0.001, 0.04) * 0.3, 0.05)[: int(0.12 * R)]


@sfx("ui_select_hero")
def _ui_select_hero():
    d = 0.7
    n = noise(d)
    swell = sweep_lp(n, 200, 4000) * adsr(len(n), 0.02, 0.1, 0.3, 0.4) * 0.3
    hit = sweep(150, 50, d) * env(len(n), 0.001, 0.1) * 0.8
    chord = sum(osc(f, d, shape="tri") for f in (392, 587.3, 784)) * env(len(n), 0.005, 0.25) * 0.12
    return reverb(soft_clip(swell + hit + chord, 1.5), 1.2, 0.3)


@sfx("countdown")
def _countdown():
    d = 0.3
    return reverb((osc(880, d, shape="tri") * 0.5 + osc(1760, d) * 0.15) * env(int(d * R), 0.002, 0.08), 0.6, 0.25)


@sfx("countdown_go")
def _countdown_go():
    d = 0.9
    chord = sum(osc(f, d, shape="saw", detune=dt) for f in (440, 554.4, 659.3, 880) for dt in (-0.003, 0.003)) * 0.07
    hit = sweep(160, 40, d) * env(int(d * R), 0.001, 0.12)
    return reverb(soft_clip(lp(chord, 5000) * env(int(d * R), 0.005, 0.3) + hit, 1.5), 1.4, 0.3)


@sfx("victory")
def _victory():
    notes = [(523.3, 0.0), (659.3, 0.15), (784.0, 0.3), (1046.5, 0.45)]
    parts = [at(sum(osc(f, 1.6, shape="saw", detune=dt) for dt in (-0.004, 0.004)) * env(int(1.6 * R), 0.005, 0.5) * 0.12, s) for f, s in notes]
    final = sum(osc(f, 2.4, shape="saw", detune=dt) for f in (523.3, 659.3, 784.0, 1046.5) for dt in (-0.004, 0.004)) * 0.05
    final = lp(final, 4000) * adsr(int(2.4 * R), 0.02, 0.6, 0.5, 1.2)
    hit = sweep(150, 40, 0.8) * env(int(0.8 * R), 0.001, 0.15)
    return reverb(soft_clip(mix(lp(mix(*parts), 6000), at(mix(final, hit), 0.6)), 1.3), 2.4, 0.35)


@sfx("defeat")
def _defeat():
    notes = [(392.0, 0.0), (349.2, 0.25), (311.1, 0.5)]
    parts = [at(sum(osc(f, 1.4, shape="saw", detune=dt) for dt in (-0.004, 0.004)) * env(int(1.4 * R), 0.01, 0.5) * 0.12, s) for f, s in notes]
    final = sum(osc(f, 2.6, shape="saw", detune=dt) for f in (196.0, 233.1, 293.7) for dt in (-0.004, 0.004)) * 0.07
    final = lp(final, 1500) * adsr(int(2.6 * R), 0.05, 0.8, 0.5, 1.4)
    return reverb(mix(lp(mix(*parts), 3500), at(final, 0.8)), 2.6, 0.4)


# ------------------------------------------------------------------ music
# ------------------------------------------------------------------ weapon feel pass (one sound set per hero weapon)
# Defined after every older effect, so the shared noise generator gives the older
# files exactly the same samples as before.
def _crack(n, lo, d):
    return hp(n, lo) * env(len(n), 0.0003, d)


@sfx("smg")
def _smg():
    d = 0.2
    n = noise(d)
    crack = _crack(n, 2400, 0.01) * 1.2
    body = bp(n, 300, 2600) * env(len(n), 0.0008, 0.028) * 1.4
    thump = sweep(190, 60, d) * env(len(n), 0.0008, 0.022) * 1.2
    mech = bp(noise(d), 3000, 9000) * env(len(n), 0.0005, 0.004) * 0.5
    return reverb(soft_clip(crack + body + thump + at(mech, 0.012, len(n)), 2.6), 0.3, 0.1)


@sfx("rail")
def _rail():
    d = 1.1
    n = noise(d)
    crack = _crack(n, 2200, 0.014) * 1.6
    zap = sweep(5200, 180, d) * env(len(n), 0.0008, 0.12) * 0.8
    coil = (osc(880, d, shape="saw") * 0.3 + osc(1320, d) * 0.3) * env(len(n), 0.002, 0.25) * 0.25
    coil = lp(coil, 5000)
    boom = sweep(95, 32, d) * env(len(n), 0.0008, 0.2) * 1.5
    body = lp(n, 1100) * env(len(n), 0.001, 0.09) * 1.2
    return reverb(soft_clip(crack + zap + coil + boom + body, 2.4), 1.6, 0.25)


@sfx("ember")
def _ember():
    d = 0.4
    n = noise(d)
    whoosh = bp(n, 500, 3500) * env(len(n), 0.004, 0.07) * 1.0
    pop = sweep(420, 90, d) * env(len(n), 0.0008, 0.035) * 1.1
    crackle = mix(*[at(hp(noise(0.03), 3000) * env(int(0.03 * R), 0.0003, 0.004) * 0.5, 0.03 + 0.027 * i) for i in range(6)])
    sizzle = bp(n, 4000, 11000) * env(len(n), 0.01, 0.12) * 0.25
    return reverb(soft_clip(mix(whoosh + pop + sizzle, crackle), 2.0), 0.5, 0.18)


@sfx("pistol")
def _pistol():
    d = 0.3
    n = noise(d)
    crack = _crack(n, 2600, 0.012) * 1.3
    body = bp(n, 400, 3200) * env(len(n), 0.0008, 0.035) * 1.2
    thump = sweep(240, 70, d) * env(len(n), 0.0008, 0.03) * 1.1
    chime = (osc(1760, d) + 0.5 * osc(2640, d)) * env(len(n), 0.001, 0.07) * 0.12
    return reverb(soft_clip(crack + body + thump + chime, 2.2), 0.45, 0.14)


@sfx("rivet")
def _rivet():
    d = 0.24
    n = noise(d)
    crack = _crack(n, 1800, 0.012)
    clank = (osc(620, d, shape="square") * 0.2 + osc(1730, d) * 0.25) * env(len(n), 0.0005, 0.03)
    clank = lp(clank, 6000)
    body = lp(n, 1500) * env(len(n), 0.0008, 0.03) * 1.3
    thump = sweep(160, 55, d) * env(len(n), 0.0008, 0.03) * 1.2
    hiss = bp(noise(d), 3000, 9000) * env(len(n), 0.01, 0.05) * 0.25
    return reverb(soft_clip(crack + clank + body + thump + hiss, 2.4), 0.35, 0.12)


@sfx("shotgun_close")
def _shotgun_close():
    d = 0.6
    n = noise(d)
    crack = _crack(n, 1500, 0.02) * 1.6
    body = lp(n, 1600) * env(len(n), 0.001, 0.1) * 1.9
    thump = sweep(120, 35, d) * env(len(n), 0.0008, 0.12) * 1.8
    return reverb(soft_clip(crack + body + thump, 3.0), 0.55, 0.15)


@sfx("tail_light")
def _tail_light():
    d = 0.9
    n = noise(d)
    return reverb(lp(n, 900) * env(len(n), 0.01, 0.12) * 0.6, 1.1, 0.7)


@sfx("tail_heavy")
def _tail_heavy():
    d = 1.4
    n = noise(d)
    rumble = lp(n, 500) * env(len(n), 0.01, 0.3) * 0.9 + sweep(70, 30, d) * env(len(n), 0.005, 0.25) * 0.6
    return reverb(rumble, 1.6, 0.6)


@sfx("tail_rail")
def _tail_rail():
    d = 1.8
    n = noise(d)
    roll = lp(n, 700) * env(len(n), 0.02, 0.45) * 0.8
    shimmer = (osc(1318, d) + osc(1975, d) * 0.6) * env(len(n), 0.05, 0.5) * 0.08
    return reverb(roll + shimmer, 2.2, 0.6)


@sfx("pump")
def _pump():
    a = bp(noise(0.09), 700, 4000) * env(int(0.09 * R), 0.002, 0.02)
    b = bp(noise(0.1), 1200, 6000) * env(int(0.1 * R), 0.001, 0.015) * 1.1
    clunk = sweep(260, 120, 0.1) * env(int(0.1 * R), 0.001, 0.02) * 0.6
    return mix(a, at(b + clunk, 0.13))


@sfx("rail_charge")
def _rail_charge():
    d = 0.8
    whine = sweep(300, 2600, d, exp=False) * adsr(int(d * R), 0.05, 0.1, 0.8, 0.25) * 0.25
    ping = osc(2637, 0.2) * env(int(0.2 * R), 0.001, 0.05) * 0.25
    return mix(lp(whine, 7000), at(ping, 0.6))


@sfx("mag_out")
def _mag_out():
    a = bp(noise(0.06), 1500, 7000) * env(int(0.06 * R), 0.0005, 0.01)
    slide = bp(noise(0.1), 2500, 9000) * adsr(int(0.1 * R), 0.01, 0.04, 0.5, 0.03) * 0.3
    return mix(a, at(slide, 0.03))


@sfx("mag_in")
def _mag_in():
    a = bp(noise(0.05), 900, 5000) * env(int(0.05 * R), 0.0005, 0.012) * 1.1
    b = bp(noise(0.05), 2000, 8000) * env(int(0.05 * R), 0.0005, 0.006) * 0.9
    return mix(a, at(b, 0.05))


@sfx("shell_in")
def _shell_in():
    a = bp(noise(0.07), 1200, 6000) * env(int(0.07 * R), 0.0005, 0.012)
    tink = osc(3100, 0.07) * env(int(0.07 * R), 0.0005, 0.015) * 0.15
    return a + tink


@sfx("low_ammo")
def _low_ammo():
    d = 0.09
    return (osc(1900, d, shape="tri") * 0.5) * env(int(d * R), 0.001, 0.02)


@sfx("hit_body")
def _hit_body():
    d = 0.09
    tick = (osc(1900, d, shape="tri") * 0.6 + osc(2850, d) * 0.25) * env(int(d * R), 0.0004, 0.016)
    thud = lp(noise(d), 1500) * env(int(d * R), 0.0004, 0.01) * 0.5
    return tick + thud


@sfx("hit_head")
def _hit_head():
    d = 0.32
    ding = (osc(2793, d) + 0.6 * osc(4186, d) + 0.25 * osc(5587, d)) * env(int(d * R), 0.0004, 0.08) * 0.45
    tick = hp(noise(d), 5000) * env(int(d * R), 0.0004, 0.004) * 0.7
    return ding + tick


@sfx("hit_kill")
def _hit_kill():
    a = (osc(1046, 0.4, shape="tri") + 0.5 * osc(2093, 0.4)) * env(int(0.4 * R), 0.0005, 0.1) * 0.4
    b = (osc(1568, 0.5, shape="tri") + 0.4 * osc(3136, 0.5)) * env(int(0.5 * R), 0.0005, 0.14) * 0.45
    thump = sweep(150, 45, 0.2) * env(int(0.2 * R), 0.0005, 0.05) * 0.9
    return reverb(mix(a, thump, at(b, 0.06)), 0.7, 0.22)


@sfx("bullet_whiz")
def _whiz():
    d = 0.22
    n = bp(noise(d), 1500, 7000)
    return n * adsr(int(d * R), 0.06, 0.04, 0.5, 0.1) * 0.6



@sfx("rain_loop")
def _rain_loop():
    d = 4.0
    n = noise(d)
    hiss = bp(n, 1800, 9000) * 0.35 + lp(n, 700) * 0.25
    drops = mix(*[at(bp(noise(0.02), 2500, 8000) * env(int(0.02 * R), 0.0003, 0.004) * 0.6, float(t)) for t in np.sort(rng.uniform(0, d - 0.05, 90))])
    x = pad_to(hiss + pad_to(drops, len(hiss))[: len(hiss)], len(hiss))
    # crossfade the ends so the loop has no seam
    k = int(0.4 * R)
    fade = np.linspace(0, 1, k)
    x[:k] = x[:k] * fade + x[-k:] * (1 - fade)
    return x[: len(x) - k]



@sfx("launch_pad")
def _launch_pad():
    # Its own random source, so adding it leaves every other sound and the music unchanged.
    d = 0.75
    k = int(d * R)
    n = np.random.default_rng(7101).uniform(-1, 1, k)
    whoosh = sweep_lp(n, 300, 6000) * adsr(k, 0.02, 0.25, 0.35, 0.35) * 0.55
    thump = sweep(140, 45, d) * env(k, 0.001, 0.08) * 1.1
    zing = sweep(380, 1500, d, shape="saw") * adsr(k, 0.01, 0.2, 0.3, 0.3) * 0.12
    return reverb(soft_clip(whoosh + thump + lp(zing, 3500), 1.3), 0.8, 0.22)


def note_hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def render_music(bpm, bars, progression, style):
    """A seamless loop: chord pads, bass, arpeggio and drums, in stereo."""
    rate = MUSIC_RATE
    beat = 60.0 / bpm
    total = int(bars * 4 * beat * rate)
    L = np.zeros(total)
    Rch = np.zeros(total)

    def add(x, start_s, pan=0.0, gain=1.0):
        s = int(start_s * rate) % total
        x = x * gain
        lg, rg = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        end = s + len(x)
        if end <= total:
            L[s:end] += x * lg
            Rch[s:end] += x * rg
        else:  # wrap around so the loop is seamless
            k = total - s
            L[s:] += x[:k] * lg
            Rch[s:] += x[:k] * rg
            L[: end - total] += x[k:] * lg
            Rch[: end - total] += x[k:] * rg

    def tone(freq, seconds, shape="saw", detune=0.0):
        t = np.arange(int(seconds * rate)) / rate
        return wave_shape(2 * np.pi * freq * (1 + detune) * t, shape)

    def envr(n, a, d, s, r):
        return adsr(n, a, d, s, r, rate)

    bar_s = 4 * beat
    for bar in range(bars):
        chord = progression[bar % len(progression)]
        t0 = bar * bar_s
        # pad: detuned saws, gently filtered, both channels
        n = int(bar_s * rate) + int(0.6 * rate)
        for i, m in enumerate(chord):
            for dt, pan in ((-0.006, -0.6), (0.006, 0.6)):
                p = tone(note_hz(m), n / rate, "saw", dt)
                p = lp(p, 1400 if style == "menu" else 1800, rate) * envr(n, 0.25, 0.4, 0.7, 0.6)
                add(p, t0, pan, 0.045)
        # bass
        root = chord[0] - 12
        if style == "menu":
            for b in (0, 2.5):
                n = int(beat * 1.5 * rate)
                x = lp(tone(note_hz(root), n / rate, "saw") + 0.6 * tone(note_hz(root - 12), n / rate, "sine"), 500, rate) * envr(n, 0.01, 0.2, 0.6, 0.2)
                add(x, t0 + b * beat, 0.0, 0.22)
        else:
            for k in range(8):
                n = int(beat * 0.45 * rate)
                m = root + (12 if k % 4 == 3 else 0)
                x = lp(tone(note_hz(m), n / rate, "saw") + 0.5 * tone(note_hz(m - 12), n / rate, "square"), 700, rate) * envr(n, 0.004, 0.1, 0.5, 0.05)
                add(x, t0 + k * beat / 2, 0.0, 0.2)
        # arpeggio
        steps = 8 if style == "menu" else 16
        arp_notes = [chord[i % len(chord)] + 12 * (1 + (i // len(chord)) % 2) for i in range(steps)]
        for k, m in enumerate(arp_notes):
            st = t0 + k * bar_s / steps
            n = int(bar_s / steps * rate * 1.6)
            x = tone(note_hz(m), n / rate, "square" if style == "match" else "tri") * envr(n, 0.003, 0.08, 0.25, 0.05)
            x = lp(x, 3200, rate)
            add(x, st, -0.4 if k % 2 else 0.4, 0.05 if style == "menu" else 0.035)
            add(x * 0.5, st + beat * 0.75, 0.4 if k % 2 else -0.4, 0.03 if style == "menu" else 0.02)  # echo
        # drums
        def kick():
            n = int(0.35 * rate)
            t = np.arange(n) / rate
            f = 45 + 110 * np.exp(-t * 30)
            return np.sin(2 * np.pi * np.cumsum(f) / rate) * np.exp(-t * 9)

        def snare():
            n = int(0.25 * rate)
            t = np.arange(n) / rate
            return (bp(rng.uniform(-1, 1, n), 1500, 9000, rate) * np.exp(-t * 18) + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25) * 0.5)

        def hat(open_=False):
            n = int((0.25 if open_ else 0.06) * rate)
            t = np.arange(n) / rate
            return hp(rng.uniform(-1, 1, n), 7000, rate) * np.exp(-t * (12 if open_ else 70))

        if style == "menu":
            if bar % 4 != 3:
                add(kick(), t0, 0, 0.35)
                add(kick(), t0 + 2.5 * beat, 0, 0.25)
            add(snare(), t0 + 1 * beat, 0.1, 0.12)
            add(snare(), t0 + 3 * beat, 0.1, 0.12)
            for k in range(8):
                add(hat(), t0 + k * beat / 2, 0.3, 0.05)
        else:
            for k in range(4):
                add(kick(), t0 + k * beat, 0, 0.42)
            add(snare(), t0 + beat, 0.1, 0.22)
            add(snare(), t0 + 3 * beat, 0.1, 0.22)
            for k in range(8):
                add(hat(k % 2 == 1), t0 + k * beat / 2, 0.35, 0.05 if k % 2 == 0 else 0.07)
            if bar % 4 == 3:
                for k in range(4):
                    add(snare(), t0 + 3 * beat + k * beat / 4, -0.1, 0.08 + 0.03 * k)

    L = reverb(L, 2.0, 0.22, rate, 5000, loop=True)
    Rch = reverb(Rch, 2.1, 0.22, rate, 5000, loop=True)
    stereo = np.stack([L, Rch], axis=1)
    stereo = np.tanh(stereo * 1.4) / np.tanh(1.4)
    stereo = stereo / (np.max(np.abs(stereo)) + 1e-9) * 0.8
    return stereo


def write_ogg(path, stereo, rate):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp_path = tmp.name
    write_wav(tmp_path, stereo.reshape(-1), rate, stereo=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp_path, "-c:a", "libvorbis", "-q:a", "4", path], check=True)
    os.unlink(tmp_path)


# Chords as MIDI notes. Menu: a slow, hopeful twilight loop in A minor / C major.
MENU_PROGRESSION = [
    [57, 60, 64, 71],  # Am(add9-ish)
    [53, 57, 60, 67],  # Fmaj7
    [48, 55, 60, 64],  # C
    [55, 59, 62, 69],  # G6
]
MATCH_PROGRESSION = [
    [50, 53, 57, 62],  # Dm
    [46, 50, 53, 58],  # Bb
    [48, 52, 55, 60],  # C
    [45, 49, 52, 57],  # A
]


def main():
    import sys
    only = set(sys.argv[1:])  # optional: names of the effects to write (the rest are still rendered, in order)
    for name, fn in SFX.items():
        if only and name not in only:
            fn()
            continue
        x = fade_tail(trim_tail(normalise(np.asarray(fn(), dtype=float), 0.9 if not name.startswith("ui_") else 0.7)), 0.03)
        write_wav(os.path.join(OUT, "sfx", name + ".wav"), x, SFX_RATE)
    print("wrote %d effects" % (len(only) if only else len(SFX)))
    if only:
        return
    write_ogg(os.path.join(OUT, "music", "menu.ogg"), render_music(96, 16, MENU_PROGRESSION, "menu"), MUSIC_RATE)
    write_ogg(os.path.join(OUT, "music", "match.ogg"), render_music(128, 16, MATCH_PROGRESSION, "match"), MUSIC_RATE)
    print("wrote 2 music loops")


if __name__ == "__main__":
    main()
