"""Render footsteps from the CC0 recordings listed in the README."""

import sys
from functools import cache
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal
from voxel_audio import FS, OUT, noise, rise, time, write


@cache
def read(path):
    data, rate = sf.read(path, always_2d=True)
    return signal.resample_poly(data.mean(axis=1), FS, rate)


def band(x, lo, hi):
    return signal.sosfilt(signal.butter(3, [lo, hi], "bandpass", fs=FS, output="sos"), x)


def unit(x):
    return x / np.linalg.norm(x)


def render(source, run, i, rng):
    # Each stance has a different recording. A running foot rolls off the
    # ground sooner, leaving less time for the board or loose grit to settle.
    t = time(0.26 if run else 0.41)
    k = i + (3 if run else 0)
    pace = 1.16 if run else 1

    def clip(file, start, rate, lo, hi, delay=0):
        audio = read(source / file)
        u = t - delay
        data = np.interp((start + u * rate * pace) * FS, np.arange(len(audio)), audio, left=0, right=0)
        return unit(band(data * rise(u, 0.005) * rise(t[-1] - t, 0.06), lo, hi))

    def step(name, x, db):
        x *= rise(t, 0.008) * rise(t[-1] - t, 0.032)
        write(f"{'run' if run else 'walk'}_{name}{i + 1}", unit(x) * np.sqrt(0.44 * FS) * 10 ** (db / 20))

    # Board flex, then a delayed stick-slip creak as weight transfers.
    board = clip("floor.wav", (0.14, 0.64, 1.16, 1.66, 2.20, 2.74)[k], 1.04, 76, 690)
    contact = clip(f"wood0{i + 1}.ogg", 0, 0.88, 160, 1630)
    file, start, rate, delay, gain = (
        (506661, 0.23, 1.15, 0.016, 1.06),
        (506664, 0.21, 0.65, 0.053, 0.74),
        (506662, 0.28, 1.08, 0.036, 0.90),
        (506664, 0.27, 0.72, 0.022, 0.86),
        (506662, 0.47, 0.96, 0.019, 0.83),
        (506661, 0.46, 0.93, 0.031, 0.57),
    )[k]
    creak = clip(f"{file}.ogg", start, rate, 260, 3250, delay)
    step("wood", board + 0.52 * contact + gain * creak, -26.3 if run else -25.9)

    # Alternate full heel-to-toe takes on dressed stone and soft ground.
    side = ("L1", "R2", "L3", "R1", "L2", "R3")[k]
    stone = clip(f"Fantozzi-Stone{side}.flac", 0, 0.90, 100, 5450)
    step("stone", stone, -28.9 if run else -28.7)
    sand = clip(f"Fantozzi-Sand{side}.flac", 0, 0.98, 135, 725)
    soil = clip("mud02.ogg", 0, 0.95, 130, 1500)
    pressure = noise(t, 93, 280, rng) * rise(t, 0.012) * np.exp(-t * (31 if run else 24))
    pressure = unit(pressure)
    step("earth", 1.45 * pressure + sand * np.exp(-3 * t) + 0.32 * soil, -26.2 if run else -26.6)

    # A scatter of individual stones followed by the sole grinding on finer grit.
    at = (31.83, 26.31, 6.24, 38.84, 43.46, 34.12)[k]
    pebbles = clip("stones.ogg", at, 1.03, 200, 7200)
    grit = clip("gravel.ogg", (0.01, 0.14, 0.25, 0.10, 0.19, 0.03)[k], 1.03, 1580, 9200)
    crunch = pebbles + 0.36 * grit + 0.49 * stone + 0.34 * pressure
    # Round only the sharpest stone-on-stone transients before level matching.
    step("gravel", np.tanh(crunch / (5 * crunch.std())), -29.9 if run else -29.6)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(251)
    for run in (False, True):
        for i in range(3):
            render(Path(sys.argv[1]), run, i, rng)
