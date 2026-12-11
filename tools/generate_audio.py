"""Synthesizes the game's ambient and character sounds into assets/audio/*.wav.

Usage: python3 tools/generate_audio.py        (or: make audio)

Python standard library only, seeded, so every run writes the same files. Loops carry a
WAV `smpl` chunk with their loop points (Godot's importer detects it) and wrap their
events around the end, so they repeat without a seam.

Sounds (22.05 kHz, mono, 16-bit):
  forest_day_loop    sparse birds (chirps, trills, whistles) over a very faint wind
  forest_night_loop  a few crickets over a very faint wind
  bird_call_a/b/c    day one-shots for the forest
  cricket_call       night one-shot for the forest
  babble_0..3        gibberish speech (0, 1 low voices; 2, 3 high voices)
  snore_0, snore_1   one breath of snoring each
  axe_chop           an axe biting into a trunk
  saci_whistle_0..2  the Saci's breathy, eerie whistle (long fall, rise-and-fall, three calls)
  stone_hit_0, _1    a thrown stone: a hard clack, a smaller bounce and a short roll
  door_creak_0, _1   a wooden door swinging open on dry hinges (stick-slip creak)
  door_close         a door shutting: a wooden thump and the latch
  door_force         a shoulder against a locked door: a heavy thud and the rattling latch
  campfire_crackle   the cave fire: a low breathy roar with pops and crackles (loop)
  campfire_light     the fire catching: a soft airy whoosh
  campfire_out       the fire put out: a hiss and a soft thud of earth
"""

from __future__ import annotations

import math
import random
import struct
from pathlib import Path

RATE = 22050
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio"
LOOP_SECONDS = 20.0
TAU = 2.0 * math.pi


# --- building blocks --------------------------------------------------------------------


def silence(seconds: float) -> list[float]:
    return [0.0] * int(seconds * RATE)


def mix(dest: list[float], src: list[float], start: int, gain: float = 1.0, wrap: bool = False) -> None:
    """Adds `src` into `dest` at sample `start` (wrapping round the end for loops)."""
    n = len(dest)
    for i, value in enumerate(src):
        j = start + i
        if wrap:
            j %= n
        elif j >= n:
            break
        dest[j] += value * gain


def biquad(samples: list[float], kind: str, freq: float, q: float = 0.707) -> list[float]:
    """RBJ biquad: lowpass, highpass or bandpass (constant peak gain)."""
    w0 = TAU * min(freq, RATE * 0.45) / RATE
    alpha = math.sin(w0) / (2.0 * q)
    cos_w0 = math.cos(w0)
    if kind == "lowpass":
        b0, b1, b2 = (1 - cos_w0) / 2, 1 - cos_w0, (1 - cos_w0) / 2
    elif kind == "highpass":
        b0, b1, b2 = (1 + cos_w0) / 2, -(1 + cos_w0), (1 + cos_w0) / 2
    else:
        b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1 + alpha, -2 * cos_w0, 1 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    out = [0.0] * len(samples)
    x1 = x2 = y1 = y2 = 0.0
    for i, x in enumerate(samples):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        out[i] = y
        x2, x1, y2, y1 = x1, x, y1, y
    return out


def noise(rng: random.Random, seconds: float) -> list[float]:
    return [rng.uniform(-1.0, 1.0) for _ in range(int(seconds * RATE))]


def envelope(n: int, attack: float, release: float) -> list[float]:
    """Linear attack and release (seconds) around a flat middle."""
    a = max(int(attack * RATE), 1)
    r = max(int(release * RATE), 1)
    env = [1.0] * n
    for i in range(min(a, n)):
        env[i] = i / a
    for i in range(min(r, n)):
        env[n - 1 - i] = min(env[n - 1 - i], i / r)
    return env


def decay(n: int, tau: float) -> list[float]:
    return [math.exp(-i / (tau * RATE)) for i in range(n)]


def apply(samples: list[float], env: list[float]) -> list[float]:
    return [s * e for s, e in zip(samples, env)]


def tone(freqs, seconds: float, harmonics=(1.0,), vibrato: float = 0.0, vibrato_rate: float = 6.0) -> list[float]:
    """Harmonic tone whose fundamental follows `freqs(t)` (t in 0..1)."""
    n = int(seconds * RATE)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / max(n - 1, 1)
        f = freqs(t) * (1.0 + vibrato * math.sin(TAU * vibrato_rate * i / RATE))
        phase += TAU * f / RATE
        value = 0.0
        for k, amp in enumerate(harmonics, start=1):
            value += amp * math.sin(phase * k)
        out[i] = value
    return out


def glide(f0: float, f1: float, curve: float = 1.0):
    return lambda t: f0 + (f1 - f0) * (t ** curve)


def bell(n: int) -> list[float]:
    """sin² window: smooth in and out."""
    return [math.sin(math.pi * i / max(n - 1, 1)) ** 2 for i in range(n)]


def normalize(samples: list[float], peak: float = 0.89) -> list[float]:
    top = max((abs(s) for s in samples), default=0.0)
    return samples if top <= 0.0 else [s * peak / top for s in samples]


def seamless_bed(rng: random.Random, seconds: float, make) -> list[float]:
    """A continuous texture made loopable: renders a little extra and crossfades the tail
    into the head."""
    n = int(seconds * RATE)
    extra = int(1.0 * RATE)
    raw = make(rng, (n + extra) / RATE)
    out = raw[:n]
    for i in range(extra):
        a = i / extra
        out[i] = raw[i] * a + raw[n + i] * (1.0 - a)
    return out


def write_wav(name: str, samples: list[float], loop: bool = False) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    data = b"".join(struct.pack("<h", max(-32767, min(32767, int(s * 32767)))) for s in samples)
    fmt = struct.pack("<HHIIHH", 1, 1, RATE, RATE * 2, 2, 16)
    chunks = [b"fmt " + struct.pack("<I", len(fmt)) + fmt, b"data" + struct.pack("<I", len(data)) + data]
    if loop:
        smpl = struct.pack("<9I", 0, 0, int(1e9 / RATE), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, len(samples), 0, 0)
        chunks.append(b"smpl" + struct.pack("<I", len(smpl)) + smpl)
    body = b"WAVE" + b"".join(chunks)
    (OUT_DIR / f"{name}.wav").write_bytes(b"RIFF" + struct.pack("<I", len(body)) + body)
    print(f"wrote assets/audio/{name}.wav ({len(samples) / RATE:.1f} s{', loop' if loop else ''})")


# --- animals --------------------------------------------------------------------------


def chirp(rng: random.Random) -> list[float]:
    f0 = rng.uniform(2400, 3600)
    s = tone(glide(f0, f0 * rng.uniform(1.15, 1.5), 0.6), rng.uniform(0.05, 0.11), (1.0, 0.2))
    return apply(s, bell(len(s)))


def trill(rng: random.Random) -> list[float]:
    out: list[float] = []
    fc = rng.uniform(3000, 4200)
    for _ in range(rng.randint(6, 14)):
        note = tone(glide(fc * 1.05, fc * 0.95), 0.03, (1.0, 0.15))
        out += apply(note, bell(len(note))) + silence(0.012)
    return out


def whistle(rng: random.Random) -> list[float]:
    """Three clear notes, the last one long (a common song-bird pattern)."""
    base = rng.uniform(2200, 2800)
    out: list[float] = []
    for ratio, dur in ((1.0, 0.11), (1.25, 0.09), (0.9, 0.32)):
        note = tone(glide(base * ratio * 0.97, base * ratio * 1.03), dur, (1.0, 0.25, 0.05), 0.01, 18.0)
        out += apply(note, envelope(len(note), 0.01, 0.04)) + silence(0.05)
    return out


def cricket_chirp(rng: random.Random, carrier: float) -> list[float]:
    out: list[float] = []
    for _ in range(rng.randint(2, 4)):
        pulse = tone(lambda t: carrier, 0.016, (1.0, 0.1))
        out += apply(pulse, bell(len(pulse))) + silence(0.01)
    return out


def cricket_call(rng: random.Random) -> list[float]:
    """A single cricket nearby: a handful of chirps at a steady pace."""
    carrier = rng.uniform(4400, 5000)
    out: list[float] = []
    for _ in range(6):
        chirp_ = cricket_chirp(rng, carrier)
        out += chirp_ + silence(max(0.0, 0.45 - len(chirp_) / RATE))
    return out


def wind(rng: random.Random, seconds: float, cutoff: float = 380.0) -> list[float]:
    raw = biquad(biquad(noise(rng, seconds), "lowpass", cutoff), "lowpass", cutoff)
    n = len(raw)
    p1, p2 = rng.uniform(0, TAU), rng.uniform(0, TAU)
    return [s * (0.6 + 0.25 * math.sin(TAU * i / (7.3 * RATE) + p1) + 0.15 * math.sin(TAU * i / (3.1 * RATE) + p2))
            for i, s in enumerate(raw[:n])]


# --- people ---------------------------------------------------------------------------

VOWELS = {  # F1, F2, F3 (Hz)
    "a": (750, 1250, 2600), "e": (480, 1900, 2600), "i": (300, 2250, 2900),
    "o": (480, 900, 2500), "u": (330, 800, 2400),
}


def babble(rng: random.Random, f0: float, syllables: int) -> list[float]:
    """Gibberish speech: noise or plosive consonants and formant-filtered voiced vowels on a
    falling pitch contour with small rises."""
    out: list[float] = []
    pitch = f0 * rng.uniform(1.05, 1.15)
    for k in range(syllables):
        kind = rng.choice(("s", "t", "m", "none", "t"))
        if kind == "s":
            fric = biquad(noise(rng, 0.06), "highpass", 3500)
            out += [x * 0.25 for x in apply(fric, bell(len(fric)))]
        elif kind == "t":
            out += silence(0.03)
            burst = biquad(noise(rng, 0.012), "bandpass", 2500, 1.0)
            out += [x * 0.4 for x in apply(burst, decay(len(burst), 0.004))]
        elif kind == "m":
            hum = tone(lambda t: pitch, 0.05, (1.0, 0.3))
            out += [x * 0.2 for x in apply(biquad(hum, "lowpass", 400), bell(len(hum)))]
        dur = rng.uniform(0.09, 0.17)
        start_p = pitch
        pitch *= rng.uniform(0.94, 1.0) if rng.random() < 0.75 else rng.uniform(1.04, 1.12)
        source = tone(glide(start_p, pitch), dur, tuple(1.0 / h for h in range(1, 16)), 0.012, 5.5)
        f1, f2, f3 = VOWELS[rng.choice("aeiou")]
        scale = 1.15 if f0 > 160 else 1.0
        vowel = [a + 0.7 * b + 0.25 * c for a, b, c in zip(
            biquad(source, "bandpass", f1 * scale, 5.0),
            biquad(source, "bandpass", f2 * scale, 8.0),
            biquad(source, "bandpass", f3 * scale, 10.0))]
        out += apply(vowel, envelope(len(vowel), 0.015, 0.03))
        if k == syllables // 2 and rng.random() < 0.6:
            out += silence(rng.uniform(0.08, 0.18))
    return out + silence(0.05)


def snore(rng: random.Random, flutter_exhale: bool) -> list[float]:
    """Inhale: throaty buzz with a palate flutter; pause; soft exhale (with lip puffs)."""
    inhale_s = rng.uniform(1.3, 1.6)
    n = int(inhale_s * RATE)
    breath = biquad(noise(rng, inhale_s), "lowpass", 900)
    buzz = biquad(tone(lambda t: 72 + 10 * t, inhale_s, tuple(1.0 / k for k in range(1, 10))), "lowpass", 700)
    flutter_rate = rng.uniform(24, 32)
    inhale = [(0.5 * b + 0.8 * z) * (0.45 + 0.55 * abs(math.sin(math.pi * flutter_rate * i / RATE)))
              for i, (b, z) in enumerate(zip(breath, buzz))]
    env = [math.sin(math.pi * (i / n) ** 0.8) ** 1.5 for i in range(n)]
    out = apply(inhale, env) + silence(rng.uniform(0.3, 0.45))
    exhale_s = rng.uniform(0.9, 1.2)
    m = int(exhale_s * RATE)
    puff = biquad(noise(rng, exhale_s), "lowpass", 1400)
    if flutter_exhale:
        puff = [p * (0.4 + 0.6 * abs(math.sin(math.pi * 11 * i / RATE))) for i, p in enumerate(puff)]
    out += [p * 0.35 * math.sin(math.pi * i / m) for i, p in enumerate(puff)]
    return out + silence(0.2)


def axe_chop(rng: random.Random) -> list[float]:
    n = int(0.35 * RATE)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        f = 70 + 80 * math.exp(-i / (0.02 * RATE))
        phase += TAU * f / RATE
        out[i] += math.sin(phase) * math.exp(-i / (0.06 * RATE))
        out[i] += 0.35 * math.sin(TAU * 380 * i / RATE) * math.exp(-i / (0.09 * RATE))
        out[i] += 0.2 * math.sin(TAU * 910 * i / RATE) * math.exp(-i / (0.05 * RATE))
    click = biquad(noise(rng, 0.02), "bandpass", 2000, 1.5)
    mix(out, apply(click, decay(len(click), 0.005)), 0, 0.9)
    return out


# --- the Saci -------------------------------------------------------------------------


def lip_whistle(rng: random.Random, freqs, seconds: float, vibrato: float = 0.012) -> list[float]:
    """A human (lip) whistle: an almost pure tone with a little wobble, under a breath
    hiss that follows its pitch, plus a faint airy hiss on top."""
    n = int(seconds * RATE)
    wobble_rate = rng.uniform(4.8, 6.2)
    pure = tone(freqs, seconds, (1.0, 0.06, 0.015), vibrato, wobble_rate)
    breath = noise(rng, seconds)
    centre = freqs(0.5)
    tonal_breath = biquad(biquad(breath, "bandpass", centre, 6.0), "bandpass", centre, 6.0)
    airy = biquad(noise(rng, seconds), "highpass", 4500)
    # Slow, uneven loudness: a breath is never perfectly steady.
    swell = [0.85 + 0.15 * math.sin(TAU * 1.3 * i / RATE + 0.7) for i in range(n)]
    out = [(p * 0.8 + b * 1.6 + a * 0.04) * w for p, b, a, w in zip(pure, tonal_breath, airy, swell)]
    return apply(out, envelope(n, 0.06, 0.18))


def saci_whistle(rng: random.Random, kind: int) -> list[float]:
    """The Saci's whistle (folklore: a shrill, drawn-out whistle in the dark).
    0: one long note sliding down; 1: a quick rise then a long fall; 2: three short calls."""
    if kind == 0:
        return lip_whistle(rng, glide(2500, 1500, 1.6), 1.5)
    if kind == 1:
        rise = lip_whistle(rng, glide(1700, 2550, 0.7), 0.35)
        fall = lip_whistle(rng, glide(2550, 1550, 1.4), 1.1)
        # The fall starts while the rise is still fading: one continuous breath.
        start = len(rise) - int(0.12 * RATE)
        out = rise + silence(len(fall) / RATE)
        mix(out, fall, start)
        return out[: start + len(fall)]
    out: list[float] = []
    for f0, f1, dur in ((2200, 2450, 0.22), (2200, 2450, 0.22), (2450, 1800, 0.6)):
        out += lip_whistle(rng, glide(f0, f1, 0.8), dur) + silence(0.09)
    return out


def clack(rng: random.Random, pitch: float) -> list[float]:
    """Stone on hard ground: a sharp band-passed click with two short ringing partials."""
    n = int(0.12 * RATE)
    out = [0.0] * n
    for f, amp, tau in ((pitch, 0.6, 0.018), (pitch * 2.7, 0.35, 0.01), (pitch * 0.45, 0.5, 0.03)):
        for i in range(n):
            out[i] += amp * math.sin(TAU * f * i / RATE) * math.exp(-i / (tau * RATE))
    click = biquad(noise(rng, 0.03), "bandpass", pitch * 1.6, 1.2)
    mix(out, apply(click, decay(len(click), 0.004)), 0, 1.4)
    return out


def stone_hit(rng: random.Random) -> list[float]:
    """First impact, one smaller bounce, then a brief gritty roll."""
    pitch = rng.uniform(1200, 1700)
    out = silence(0.75)
    mix(out, clack(rng, pitch), 0)
    bounce = int(rng.uniform(0.16, 0.24) * RATE)
    mix(out, clack(rng, pitch * rng.uniform(1.05, 1.2)), bounce, 0.45)
    roll = biquad(noise(rng, 0.35), "bandpass", 2600, 0.9)
    roll = [r * (0.5 + 0.5 * abs(math.sin(TAU * 23 * i / RATE))) for i, r in enumerate(roll)]
    mix(out, apply(roll, decay(len(roll), 0.08)), bounce + int(0.06 * RATE), 0.25)
    return out


# --- doors ----------------------------------------------------------------------------


def creak(rng: random.Random, seconds: float, rate0: float, rate1: float) -> list[float]:
    """A dry hinge: stick-slip friction is a train of tiny clicks whose rate wanders
    (`rate0` → `rate1` Hz), ringing the wood's resonances."""
    n = int(seconds * RATE)
    pulses = [0.0] * n
    t = 0.0
    wander = rng.uniform(0.0, TAU)
    while True:
        i = int(t * RATE)
        if i >= n:
            break
        x = i / n
        rate = rate0 + (rate1 - rate0) * x
        rate *= 1.0 + 0.25 * math.sin(TAU * 2.3 * t + wander) + rng.uniform(-0.12, 0.12)
        pulses[i] = rng.uniform(0.6, 1.0) * (1.0 if rng.random() > 0.08 else 0.2)
        t += 1.0 / max(rate, 15.0)
    out = [0.0] * n
    for freq, q, gain in ((rng.uniform(520, 640), 9.0, 1.0), (rng.uniform(1050, 1250), 10.0, 0.7),
                          (rng.uniform(2100, 2500), 12.0, 0.4), (3400, 8.0, 0.15)):
        ring = biquad(pulses, "bandpass", freq, q)
        mix(out, ring, 0, gain)
    # Uneven pressure: the creak swells and fades as the door moves.
    swell = [0.55 + 0.45 * math.sin(math.pi * min(i / n * 1.15, 1.0)) ** 0.7 for i in range(n)]
    rub = biquad(noise(rng, seconds), "bandpass", 900, 1.2)
    out = [(o + r * 0.04) * w for o, r, w in zip(out, rub, swell)]
    return apply(out, envelope(n, 0.04, 0.15))


def door_creak(rng: random.Random, kind: int) -> list[float]:
    """0: one long rising creak; 1: a short groan, a catch, then a longer squeal."""
    if kind == 0:
        return creak(rng, 0.85, 55, 140)
    first = creak(rng, 0.3, 45, 70)
    second = creak(rng, 0.6, 90, 170)
    return first + silence(0.08) + second


def thump(rng: random.Random, pitch: float, seconds: float) -> list[float]:
    """Wood hitting wood: a dropping low tone and a dull noise burst."""
    n = int(seconds * RATE)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        f = pitch * (1.0 + 0.6 * math.exp(-i / (0.015 * RATE)))
        phase += TAU * f / RATE
        out[i] = math.sin(phase) * math.exp(-i / (0.07 * RATE))
    knock = biquad(noise(rng, 0.08), "lowpass", 700)
    mix(out, apply(knock, decay(len(knock), 0.02)), 0, 1.2)
    return out


def latch(rng: random.Random) -> list[float]:
    """The iron latch dropping into its catch."""
    return clack(rng, rng.uniform(2300, 2800))


def door_close(rng: random.Random) -> list[float]:
    out = silence(0.5)
    mix(out, creak(rng, 0.18, 60, 40), 0, 0.35)
    mix(out, thump(rng, 95, 0.4), int(0.14 * RATE))
    mix(out, latch(rng), int(0.19 * RATE), 0.45)
    return out


def door_force(rng: random.Random) -> list[float]:
    out = silence(0.8)
    mix(out, thump(rng, 70, 0.5), 0, 1.0)
    # The latch and the planks rattle in the frame.
    for k in range(5):
        at = int((0.03 + 0.045 * k + rng.uniform(0.0, 0.015)) * RATE)
        mix(out, latch(rng), at, 0.5 * (0.75 ** k))
    mix(out, thump(rng, 120, 0.25), int(0.09 * RATE), 0.3)
    return out


# --- campfire -------------------------------------------------------------------------

CRACKLE_SECONDS = 6.0


def pop(rng: random.Random) -> list[float]:
    """A resin pocket bursting: a sharp bright click with a tiny ring."""
    return clack(rng, rng.uniform(1800, 3600))


def crackle(rng: random.Random) -> list[float]:
    """A quick run of 3-8 tiny ticks, like a twig splitting in the embers."""
    out = silence(0.25)
    t = 0
    for _ in range(rng.randint(3, 8)):
        tick = biquad(noise(rng, 0.006), "highpass", rng.uniform(2500, 4500))
        mix(out, apply(tick, decay(len(tick), 0.0015)), t, rng.uniform(0.3, 1.0))
        t += int(rng.uniform(0.008, 0.035) * RATE)
        if t >= len(out):
            break
    return out


def roar(rng: random.Random, seconds: float) -> list[float]:
    """The flames' breath: low-passed noise that slowly swells and sinks."""
    bed = biquad(biquad(noise(rng, seconds), "lowpass", 320), "lowpass", 320)
    phase = rng.uniform(0.0, TAU)
    return [b * (0.7 + 0.3 * math.sin(TAU * 0.4 * i / RATE + phase)) for i, b in enumerate(bed)]


def campfire_crackle(rng: random.Random) -> list[float]:
    buf = seamless_bed(rng, CRACKLE_SECONDS, lambda r, s: [x * 0.5 for x in roar(r, s)])
    scatter(rng, buf, crackle, 26, (0.15, 0.45))
    scatter(rng, buf, pop, 7, (0.25, 0.6))
    return normalize(buf, 0.6)


def campfire_light(rng: random.Random) -> list[float]:
    n = int(0.9 * RATE)
    air = biquad(noise(rng, 0.9), "bandpass", 700, 0.6)
    swell = [math.sin(math.pi * min(i / (0.35 * RATE), 1.0) / 2.0) * math.exp(-max(i - 0.35 * RATE, 0) / (0.2 * RATE))
             for i in range(n)]
    out = apply(air, swell)
    mix(out, roar(rng, 0.9), 0, 0.6)
    mix(out, crackle(rng), int(0.4 * RATE), 0.35)
    return out


def campfire_out(rng: random.Random) -> list[float]:
    """Earth thrown on the embers: a soft thud, then a hiss that fades."""
    out = silence(1.2)
    mix(out, thump(rng, 60, 0.3), 0, 0.5)
    hiss = biquad(noise(rng, 1.1), "highpass", 2800)
    mix(out, apply(hiss, apply(envelope(len(hiss), 0.03, 0.05), decay(len(hiss), 0.35))), int(0.05 * RATE), 0.6)
    return out


# --- loops ----------------------------------------------------------------------------


def scatter(rng: random.Random, buf: list[float], make, count: int, gain: tuple[float, float]) -> None:
    for _ in range(count):
        mix(buf, make(rng), rng.randrange(len(buf)), rng.uniform(*gain), wrap=True)


def forest_day(rng: random.Random) -> list[float]:
    buf = seamless_bed(rng, LOOP_SECONDS, lambda r, s: [x * 0.15 for x in wind(r, s)])
    scatter(rng, buf, chirp, 14, (0.08, 0.25))
    scatter(rng, buf, trill, 3, (0.06, 0.18))
    scatter(rng, buf, whistle, 2, (0.12, 0.25))
    return normalize(buf, 0.7)


def forest_night(rng: random.Random) -> list[float]:
    buf = seamless_bed(rng, LOOP_SECONDS, lambda r, s: [x * 0.08 for x in wind(r, s, 300)])
    for _ in range(3):  # crickets, each at its own pitch and pace, with rests
        carrier = rng.uniform(4200, 5200)
        gain = rng.uniform(0.04, 0.09)
        period = rng.uniform(0.9, 1.6)
        t = rng.uniform(0, period)
        while t < LOOP_SECONDS:
            mix(buf, cricket_chirp(rng, carrier), int(t * RATE), gain, wrap=True)
            t += period * rng.uniform(0.9, 1.1)
            if rng.random() < 0.15:  # a pause of a few seconds
                t += rng.uniform(2.0, 5.0)
    return normalize(buf, 0.55)


def main() -> None:
    write_wav("forest_day_loop", forest_day(random.Random(101)), loop=True)
    write_wav("forest_night_loop", forest_night(random.Random(102)), loop=True)

    rng = random.Random(201)
    write_wav("bird_call_a", normalize(whistle(rng) + silence(0.2) + whistle(rng)))
    write_wav("bird_call_b", normalize(trill(rng) + silence(0.15) + trill(rng)))
    write_wav("bird_call_c", normalize(sum((chirp(rng) + silence(rng.uniform(0.05, 0.15)) for _ in range(5)), [])))
    write_wav("cricket_call", normalize(cricket_call(random.Random(202))))

    rng = random.Random(301)
    for i, f0 in enumerate((110.0, 128.0, 205.0, 235.0)):
        write_wav(f"babble_{i}", normalize(babble(rng, f0, rng.randint(7, 11)), 0.8))
    write_wav("snore_0", normalize(snore(random.Random(401), False), 0.8))
    write_wav("snore_1", normalize(snore(random.Random(402), True), 0.8))
    write_wav("axe_chop", normalize(axe_chop(random.Random(501))))
    for kind in range(3):
        write_wav(f"saci_whistle_{kind}", normalize(saci_whistle(random.Random(601 + kind), kind), 0.85))
    for i in range(2):
        write_wav(f"stone_hit_{i}", normalize(stone_hit(random.Random(701 + i))))
    for kind in range(2):
        write_wav(f"door_creak_{kind}", normalize(door_creak(random.Random(801 + kind), kind), 0.8))
    write_wav("door_close", normalize(door_close(random.Random(811))))
    write_wav("door_force", normalize(door_force(random.Random(812))))
    write_wav("campfire_crackle", campfire_crackle(random.Random(901)), loop=True)
    write_wav("campfire_light", normalize(campfire_light(random.Random(902)), 0.7))
    write_wav("campfire_out", normalize(campfire_out(random.Random(903)), 0.7))


if __name__ == "__main__":
    main()
