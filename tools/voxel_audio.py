"""松间照水 / Pine Reflections. Render the Courtyard score and foley without samples.

uv run --no-project --with numpy --with scipy --with soundfile python tools/voxel_audio.py
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

OUT = Path(__file__).resolve().parents[1] / "src/asset/voxel/sounds"
FS = 32000
BEAT = 60 / 80
BAR = 4 * BEAT
TAU = 2 * np.pi

# Each line is a bar. Quarter-note offset, MIDI pitch, length, touch, optional
# starting bend in semitones. The opening phrase returns over a new bass.
SONG = [
    [(1.54, 66, 0.43, 0.68), (2, 69, 0.92, 0.79), (3, 71, 1.43, 0.77, -1.8)],
    [(0.5, 69, 0.49, 0.66), (1, 66, 0.91, 0.73), (2, 64, 1.35, 0.63, -0.4)],
    [
        (0.05, 62, 0.65, 0.63),
        (0.78, 64, 0.23, 0.55),
        (1, 66, 1.32, 0.72),
        (2.56, 69, 0.47, 0.63),
        (3, 64, 0.93, 0.59),
    ],
    [(0, 62, 1.84, 0.63, 0.35)],
    [],
    [],
    [],
    [],  # the qin takes the next four bars
    [(0, 74, 1.46, 0.75, -1.75), (1.5, 76, 0.37, 0.63), (2, 78, 1.36, 0.73)],
    [(0, 76, 0.48, 0.65), (0.53, 74, 0.94, 0.71), (1.55, 71, 1.54, 0.66, -0.23)],
    [(0.47, 69, 0.46, 0.55), (1, 71, 0.73, 0.73), (1.8, 73, 0.19, 0.49), (2, 74, 1.9, 0.75, -0.4)],
    [(0, 69, 1.76, 0.61, 0.18), (2.54, 66, 0.45, 0.56), (3, 64, 0.8, 0.54)],
    [(0.02, 62, 1.23, 0.6), (1.55, 66, 0.39, 0.58), (2, 69, 0.93, 0.71), (3, 71, 1.4, 0.7, -1.75)],
    [(0.5, 69, 0.48, 0.67), (1, 66, 0.93, 0.69), (2, 64, 1.24, 0.59)],
    [(0.5, 59, 0.48, 0.56), (1, 62, 0.94, 0.72, -1), (2, 66, 0.85, 0.66), (3, 64, 0.92, 0.59)],
    [(0, 62, 2.3, 0.62, 0.23)],
]

# A separate part for the fingers: open strings (no bend), stopped and
# sliding tones (signed approach), and lightly touched harmonics (H).
H = "harmonic"
QIN = [
    [(0.04, 38, 4, 0.83), (0.81, 57, 2.64, 0.78, -2), (3.66, 81, 2, 0.39, H)],
    [(0.08, 47, 3.6, 0.59), (2.82, 59, 0.73, 0.55), (3.5, 57, 1.75, 0.55, 2)],
    [(0.03, 43, 4.25, 0.68), (1.74, 50, 1.58, 0.42), (3.61, 52, 1.06, 0.46)],
    [
        (0.05, 45, 3.5, 0.73),
        (1.62, 57, 0.76, 0.62),
        (2.17, 62, 1.51, 0.75, -3),
        (3.51, 64, 0.48, 0.54),
        (3.78, 66, 0.54, 0.58),
    ],
    # The qin takes over: a sustained call, then its reply below.
    [
        (0.06, 47, 3.5, 0.65),
        (0.09, 69, 1.67, 0.84, -3),
        (1.63, 66, 0.79, 0.7),
        (2.21, 64, 0.45, 0.64),
        (2.52, 62, 1.42, 0.8, 2),
    ],
    [
        (0.08, 54, 3, 0.62),
        (0.48, 57, 0.62, 0.59),
        (0.99, 59, 1.46, 0.86, -2),
        (2.68, 54, 0.74, 0.58),
        (3.24, 50, 1.7, 0.72),
    ],
    [
        (0.04, 43, 3.9, 0.78),
        (0.79, 78, 2.6, 0.54, H),
        (1.39, 74, 2.27, 0.61, H),
        (1.84, 71, 1.9, 0.63, H),
        (2.18, 69, 1.37, 0.59, H),
        (2.64, 66, 1.67, 0.77, 3),
    ],
    [(0.04, 45, 3.61, 0.62), (0.56, 64, 1.34, 0.76, -2), (1.77, 59, 0.95, 0.59), (2.27, 57, 1.8, 0.75, 2)],
    [
        (0.12, 43, 3.9, 0.73),
        (0.39, 71, 1.93, 0.82, -2),
        (2.12, 69, 0.52, 0.63),
        (2.5, 66, 0.6, 0.59),
        (3.06, 62, 1.33, 0.72, 2),
    ],
    [(0.04, 50, 3, 0.7), (0.8, 57, 0.87, 0.58), (1.46, 54, 1.42, 0.73, 3), (3.21, 74, 2.62, 0.48, H)],
    [(0.07, 47, 3.65, 0.66), (1.59, 54, 1.65, 0.5), (3.41, 59, 1.82, 0.54, -2)],
    [(0.03, 45, 3.47, 0.63), (1.81, 57, 1.52, 0.71, -3), (2.58, 62, 1.3, 0.59), (3.41, 69, 2.36, 0.4, H)],
    [(0.04, 50, 3.73, 0.69), (1.07, 57, 1.95, 0.59, -2), (3.53, 66, 1.94, 0.41, H)],
    [(0.05, 49, 3.47, 0.6), (1.83, 57, 0.99, 0.5), (2.58, 59, 0.68, 0.61), (3.12, 62, 1.76, 0.72, -3)],
    [(0.04, 43, 4, 0.64), (0.68, 50, 1.38, 0.45), (2.69, 45, 1.94, 0.58), (3.33, 52, 1.5, 0.49)],
    [(0.04, 38, 4.7, 0.77), (1.61, 57, 1.05, 0.59), (2.26, 50, 2.86, 0.71, 4), (3.25, 74, 2.73, 0.4, H)],
]


def score(night):
    for i, bar in enumerate(QIN):
        start = 4 * i
        for onset, pitch, length, touch, *gesture in bar:
            move = gesture[0] if gesture else 0
            voice = H if move == H else "qin"
            yield start + onset, pitch, length, touch, 0 if voice == H else move, voice, -0.18
        # Leave room for the answer, then pick up the last high note.
        if not night or i not in (1, 2, 8, 9, 12, 13):
            for onset, pitch, length, touch, *bend in SONG[i]:
                yield start + onset, pitch, length, touch * (0.69 if night else 1), sum(bend), "xiao", 0.15
    # Across seven strings, gathering speed on the way down, then back up.
    for offset, pitch, touch in [
        (0, 64, 0.52),
        (0.19, 62, 0.52),
        (0.35, 59, 0.49),
        (0.48, 57, 0.47),
        (0.59, 54, 0.46),
        (0.68, 50, 0.48),
        (0.76, 45, 0.55),
        (0.99, 50, 0.39),
        (1.06, 54, 0.4),
        (1.14, 57, 0.42),
        (1.23, 59, 0.46),
        (1.35, 62, 0.46),
        (1.5, 64, 0.5),
        (1.7, 69, 0.59),
    ]:
        yield 30.47 + offset, pitch, 1.82, touch, 0, "qin", -0.15 + offset * 0.15


def time(seconds):
    return np.arange(round(FS * seconds)) / FS


def noise(t, lo, hi, rng):
    filt = signal.butter(2, [lo, hi], "bandpass", fs=FS, output="sos")
    x = signal.sosfilt(filt, rng.normal(size=len(t)))
    return x / x.std()


def rise(t, seconds):
    return np.sin(np.clip(t / seconds, 0, 1) * np.pi / 2) ** 2


def note_sound(note, length, touch, bend, voice, night, rng):
    t = time(length * BEAT)
    freq = 440 * 2 ** ((note - 69) / 12)
    if voice == "xiao":
        # Breath pressure and pitch settle together. The vibrato enters late.
        air = noise(t, 2, 9, rng)
        vibrato = rise(t - 0.10, 0.36) * np.sin(TAU * rng.uniform(4.35, 5.2) * t)
        cents = 100 * bend * (1 - rise(t, 0.135)) - 17 * np.exp(-t / 0.033) + 13 * vibrato + 2 * air
        cents -= 16 * rise(t - t[-1] + 0.10, 0.10)
        phase = TAU * freq * np.cumsum(2 ** (cents / 1200)) / FS
        flow = rise(t, min(0.106, t[-1] / 3)) * rise(t[-1] - t, min(0.146, t[-1] / 2))
        tone = np.sin(phase) + (0.19 + 0.1 * touch) * np.sin(2 * phase + 0.35)
        tone += 0.106 * np.sin(3 * phase + 0.19) + 0.046 * np.sin(4 * phase) + 0.024 * np.sin(5 * phase)
        wind = 0.051 * noise(t, 770, 2700, rng) + 0.021 * noise(t, 2700, 6400, rng)
        x = flow * (tone * (1 + 0.028 * air + 0.032 * vibrato) + wind * (1 + 2.2 * np.exp(-t / 0.07)))
        return 0.493 * touch * x
    # Damped string modes, a sliding stopped note and the fingertip transient.
    harmonic = voice == "harmonic"
    glide = min(0.44, t[-1] * 0.46)
    cents = bend * 100 * (1 - rise(t - 0.061, glide)) + 7 * np.exp(-t / 0.04)
    if bend:
        cents += 29 * rise(t - glide, 0.21) * np.sin(TAU * (3.1 * t + 0.38 * t * t))
    phase = TAU * freq * np.cumsum(2 ** (cents / 1200)) / FS
    x = np.zeros_like(t)
    pluck = rng.uniform(0.092, 0.158)
    for k in range(1, 6 if harmonic else 24):
        if k * freq > 12000:
            break
        weight = np.sin(np.pi * k * pluck) / np.sin(np.pi * pluck) / k ** (1.29 if not harmonic else 2.65)
        decay = 0.86 + 0.0016 * freq + (0.111 if night else 0.088) * k**1.4
        if harmonic:
            decay *= 0.47
        elif bend:
            decay *= 0.61 if k < 5 else 0.9
            weight *= 0.89
        x += weight * np.sin(phase * k * np.sqrt(1 + 0.000064 * (k * k - 1))) * np.exp(-t * decay)
    x += noise(t, 850, 3500, rng) * 0.102 * np.exp(-t * 90)
    if bend:
        x += 0.045 * noise(t, 500, 2400, rng) * np.exp(-(((t - 0.06 - glide * 0.55) / (0.42 * glide)) ** 2))
    return touch * x * rise(t, 0.003) * rise(t[-1] - t, 0.087)


def render(night):
    rng = np.random.default_rng(3205 + night)
    n = round(len(QIN) * BAR * FS)
    dry = np.zeros((n, 2))
    for onset, pitch, duration, touch, bend, voice, pan in score(night):
        mono = note_sound(pitch, duration, touch, bend, voice, night, rng)
        at = round(onset * BEAT * FS)
        ix = (at + np.arange(len(mono))) % n
        dry[ix] += mono[:, None] * np.sqrt([1 - pan, 1 + pan])
    # Different reflections to either side. Circular convolution retains the
    # end of the last chord under the first two notes of the next loop.
    t = time(3.1)
    mono = np.fft.rfft(dry.mean(axis=1))
    for side in range(2):
        tail = noise(t, 120, 4400, rng) * rise(t - 0.024, 0.044) * np.exp(-t * 2.65)
        tail *= (0.39 if night else 0.34) / np.linalg.norm(tail)
        for delay, gain in ((0.039, 0.14), (0.081, 0.1), (0.132, 0.07), (0.256, 0.045)):
            tail[round((delay + side * 0.013) * FS)] += gain
        dry[:, side] += np.fft.irfft(mono * np.fft.rfft(tail, n), n)
    return dry * (0.84 if night else 1)


def knock(t, modes):
    return sum(v * np.sin(TAU * f * t) * np.exp(-t / d) for f, v, d in modes)


def foot(run, floor, rng):
    wood = floor == "wood"
    # Low sole impact, then a softer toe and a scuff. Less roll in a run.
    t = time(0.27 if run else 0.36)
    heel = (145 if run else 166) - 21 * wood
    x = np.sin(TAU * (heel * t + 0.98 * (1 - np.exp(-t * 80)))) * np.exp(-32 * t)
    x += 0.43 * noise(t, 164, 535, rng) * np.exp(-43 * t)
    if wood:
        x += knock(t, [(275, 0.46, 0.052), (510, 0.24, 0.029), (804, 0.19, 0.016)])
    else:
        x += 0.31 * noise(t, 780, 3700, rng) * np.exp(-72 * t)
    u = np.maximum(0, t - (0.029 if run else 0.058))
    x += rise(u, 0.005) * (0.56 * noise(t, 252, 830, rng) + 0.28 * noise(t, 1420, 4310, rng)) * np.exp(-u * 44)
    x += (0.13 if wood else 0.23) * noise(t, 1180, 6200, rng) * rise(t, 0.017) * np.exp(-t * 18)
    if floor == "earth":
        x = signal.sosfilt(signal.butter(2, 1250, fs=FS, output="sos"), x)
        x += 0.33 * noise(t, 540, 3100, rng) * rise(t, 0.01) * np.exp(-t * 21)
    return x * rise(t, 0.0016) * rise(t[-1] - t, 0.045) * (0.178 if run else 0.124)


def door(rng):
    t = time(0.98)
    x = np.zeros_like(t)
    for at, force in ((0, 0.7), (0.057, 1), (0.477, 0.48), (0.51, 0.17)):
        u = np.maximum(t - at, 0)
        body = knock(
            u,
            [(102, 0.95, 0.071), (184, 0.72, 0.058), (333, 0.62, 0.036), (671, 0.42, 0.024), (1843, 0.14, 0.046)],
        )
        x += force * rise(u, 0.001) * (body + 0.83 * noise(t, 560, 4300, rng) * np.exp(-100 * u))
    # Friction against the jamb and a short, uneven hinge groan.
    u = t - 0.07
    rate = 215 + 74 * np.sin(9 * u) + 13 * np.sin(75 * u) + 6 * noise(t, 11, 33, rng)
    phase = TAU * np.cumsum(rate) / FS
    squeak = np.sin(phase) + 0.47 * np.sin(2 * phase) + 0.26 * np.sin(3 * phase) + 0.14 * np.sin(5 * phase)
    x += (
        rise(u, 0.047)
        * rise(0.42 - u, 0.13)
        * (
            0.42 * noise(t, 130, 660, rng)
            + 0.1 * noise(t, 1150, 3600, rng)
            + 0.54 * squeak * (0.76 + 0.24 * np.sin(63 * u)) * (0.65 + 0.35 * np.sin(16 * u))
        )
    )
    return 0.155 * x


def fountain(rng):
    # Air pockets rise as droplets strike the basin. A quieter diffuse
    # splash fills the space between them, without a constant wall of hiss.
    t = time(12)
    drops = np.zeros_like(t)
    for _ in range(12 * 126):
        start = rng.integers(len(t))
        f = np.exp(rng.uniform(np.log(690), np.log(3900)))
        decay = 0.043 * f + 0.0014 * f**1.5
        u = time(6 / decay)
        bubble = np.sin(TAU * f * u * (1 + 0.045 * decay * u)) * np.exp(-decay * u) * rise(u, 0.0011)
        drops[(start + np.arange(len(u))) % len(t)] += bubble * (1000 / f) ** 0.46 * rng.uniform(0.37, 1.24)
    mist = noise(t, 730, 4600, rng) * rise(t, 0.15) * rise(t[-1] - t, 0.15)
    flow = 0.91 + 0.06 * np.sin(TAU * t / 4) + 0.03 * np.cos(TAU * t * 7 / 12)
    return (0.044 * drops / drops.std() + 0.012 * mist) * flow


def write(name, samples):
    assert np.abs(samples).max() < 0.91
    sf.write(OUT / (name + ".ogg"), samples, FS, subtype="VORBIS", compression_level=0.53)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    day, night = render(False), render(True)
    gain = 0.54 / max(abs(day).max(), abs(night).max())
    write("day", day * gain)
    write("night", night * gain)
    random = np.random.default_rng(487)
    for gait in ("walk", "run"):
        for floor in ("stone", "wood", "earth"):
            write(gait + "_" + floor, foot(gait == "run", floor, random))
    write("door", door(random))
    write("fountain", fountain(random))
