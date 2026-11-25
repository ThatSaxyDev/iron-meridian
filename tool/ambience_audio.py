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
    duration = 24
    count = RATE * duration
    noise = colored_noise(count, 29, .008, .035)
    events = [(2.4, 1.0), (8.8, .62), (14.3, .86), (19.8, .56)]
    for index, (air, room) in enumerate(noise):
        t = index / RATE
        swell = .68 + .15 * sine(2 / duration, t) + .11 * sine(5 / duration, t, 1.8)
        fan = .87 + .13 * sine(30 / duration, t, .3)
        body = (
            .086 * sine(43, t, .50 * sine(4 / duration, t))
            + .048 * sine(57, t, 1.9)
            + .042 * sine(86, t, .25 * sine(3 / duration, t))
        )
        room_tone = .022 * sine(131, t, 2) + .016 * sine(173, t, 2.8)
        impacts = 0.0
        for start, weight in events:
            ago = (t - start) % duration
            if ago < 1.7:
                envelope = min(1, ago * 70) * math.exp(-3.8 * ago)
                tail = min(1, (1.7 - ago) * 20)
                impacts += weight * envelope * tail * (
                    .057 * sine(63, ago) + .030 * sine(151, ago, 1.5)
                    + .018 * sine(307, ago) + room * .2
                )
        yield (body * fan + room_tone + air * .91 + room * .31) * swell + impacts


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
