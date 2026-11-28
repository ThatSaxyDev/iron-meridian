"""Synthesize the seamless machinery bed and turret drive for Iron Meridian."""

import math
import random
import struct
import wave
from pathlib import Path


RATE = 22050
ASSETS = Path(__file__).resolve().parents[1] / "assets" / "audio"


def sine(frequency, time, phase=0):
    return math.sin(math.tau * frequency * time + phase)


def colored_noise(count, seed, slow, fast):
    """Filter a periodic noise sequence, warming the filters across the seam."""
    rng = random.Random(seed)
    raw = [rng.uniform(-1, 1) for _ in range(count)]
    low = mid = 0.0
    result = []
    for index, sample in enumerate(raw + raw):
        low += (sample - low) * slow
        mid += (sample - mid) * fast
        if index >= count:
            result.append((low, mid - low))
    return result


def write(name, samples):
    with wave.open(str(ASSETS / f"{name}.wav"), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(
            b"".join(struct.pack("<h", round(sample * 32767)) for sample in samples)
        )


def machinery_bed():
    duration = 32
    for index in range(RATE * duration):
        t = index / RATE
        load = sine(2 / duration, t, .8)
        drift = sine(3 / duration, t, 1.7)
        # A loaded transformer and a distant shaft, voiced into the phone's
        # useful range. The fundamentals stay present throughout the cycle.
        transformer = (
            .058 * sine(72.5, t)
            + .124 * sine(145, t, .20 * load)
            + .063 * sine(217.5, t, .45 + .15 * drift)
            + .026 * sine(290, t, 1.7)
            + .011 * sine(362.5, t, 2.4)
        )
        shaft = (
            .031 * sine(96, t, .18 * drift)
            + (.023 + .004 * load) * sine(192, t, 1.9 + .23 * load)
            + .009 * sine(288, t, .37)
        )
        yield transformer * (.92 + .035 * load) + shaft


def rail_motion():
    for index in range(RATE * 4):
        t = index / RATE
        joint = t % .5
        def strike(age, frequency):
            if age < 0 or age > .18:
                return 0
            ramp = min(1, age * 290, (.18 - age) * 50)
            return ramp * math.exp(-age * 30) * (
                .115 * sine(frequency, age)
                + .083 * sine(193, age)
                + .040 * sine(392, age, .8)
            )
        wheels = strike(joint, 87) + .64 * strike(joint - .115, 108)
        wheels += .24 * strike(joint - .235, 131)
        motor = .095 * sine(68, t, .14 * sine(2, t)) + .049 * sine(136, t)
        motor += .025 * sine(204, t, .5) + .014 * sine(272, t)
        yield motor + wheels


def swivel_motor():
    count = RATE * 2
    noise = colored_noise(count, 811, .027, .125)
    for index, (low, grit) in enumerate(noise):
        t = index / RATE
        teeth = .70 + .20 * sine(23, t) + .10 * sine(46, t, 1.1)
        load = .93 + .07 * sine(3, t, .35)
        shaft = .157 * sine(89, t) + .08 * sine(134, t, .3)
        gear = .073 * sine(230, t, .36 * sine(11, t)) + .040 * sine(381, t, 1.7)
        yield (shaft + gear * teeth + .57 * low + .47 * grit) * load


if __name__ == "__main__":
    write("machine_ambience", machinery_bed())
    write("turret_swivel", swivel_motor())
    write("traction", rail_motion())
