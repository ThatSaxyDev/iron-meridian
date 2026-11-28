"""Make distance-filtered cue layers and seamless contact drive loops."""

import math
import struct
import wave

from dispatch_sound import COIL, DEST, RATE, SLIDE, WHEEL, clip

WORLD = (
    "repeater_1", "repeater_2", "lance", "mortar", "mortar_impact",
    "arc_1", "arc_2", "strike_1", "strike_2", "drive_out", "kill",
    "breach", "train_hit", "gun_hit", "mount", "mount_ready", "refit",
    "reclaim", "rail_switch", "relay_energize", "dispatch", "rail_brake",
    "rail_stop", "jam", "flood", "bus_guns", "bus_drive",
)


def lowpass(samples, rate, cutoff):
    weight = 1 - math.exp(-math.tau * cutoff / rate)
    first = second = 0.0
    output = []
    for value in samples:
        first += (value - first) * weight
        second += (first - second) * weight
        output.append(second)
    return output


def read(name):
    with wave.open(str(DEST / f"{name}.wav"), "rb") as source:
        samples = [
            sample / 32768 for (sample,) in
            struct.iter_unpack("<h", source.readframes(source.getnframes()))
        ]
        return source.getframerate(), samples


def write_far(name):
    rate, samples = read(name)
    filtered = lowpass(samples, rate, 625 if name == "traction" else 860)
    if name != "traction":
        # Retain body in the filtered take without restoring its lost attack.
        peak = max(abs(x) for x in filtered)
        denominator = max(.25, peak)
        target = min(.66, max(abs(x) for x in samples) * .94)
        filtered = [x * target / denominator for x in filtered]
        for i in range(1, min(480, len(filtered)) + 1):
            filtered[-i] *= (i - 1) / 480
    else:
        # Train running gear is periodic. Warm the filter at the loop seam.
        filtered = lowpass(samples + samples, rate, 625)[len(samples):]
    with wave.open(str(DEST / f"{name}_far.wav"), "wb") as result:
        result.setparams((1, 2, rate, 0, "NONE", "not compressed"))
        result.writeframes(b"".join(struct.pack("<h", round(x * 32767)) for x in filtered))


def periodic_layer(source, pitch, high, low, length=2.4):
    overlap = round(RATE * .34)
    count = round(RATE * length)
    raw = clip(source, length + .35, pitch, high, low)
    if len(raw) < count + overlap:
        raise ValueError(f"Drive sample too short: {source}")
    result = list(raw[:count])
    for i in range(overlap):
        t = i / (overlap - 1)
        fade = .5 - .5 * math.cos(math.pi * t)
        result[i] = raw[count + i] * (1 - fade) + raw[i] * fade
    return result


def contact_loop(name, heavy):
    coil = periodic_layer(COIL, .77 if heavy else 1.28, 115, 2100)
    mechanism = periodic_layer(WHEEL if heavy else SLIDE, .72 if heavy else 1.31, 115, 1800)
    samples = []
    for i, (bed, friction) in enumerate(zip(coil, mechanism)):
        phase = math.tau * i / len(coil)
        pulse = .71 + .20 * math.sin(phase * (10 if heavy else 18))
        drive = math.sin(phase * (241 if heavy else 434)) * .074
        drive += math.sin(phase * (487 if heavy else 739) + .43) * .025
        samples.append((bed * .15 + friction * .19 + drive) * pulse)
    with wave.open(str(DEST / f"{name}.wav"), "wb") as result:
        result.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        result.writeframes(b"".join(struct.pack("<h", round(x * 32767)) for x in samples))


if __name__ == "__main__":
    for asset in (*WORLD, "traction"):
        write_far(asset)
    contact_loop("pursuer_drive", False)
    contact_loop("bastion_drive", True)
