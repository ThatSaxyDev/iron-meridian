"""Build Iron Meridian's event sounds and an optional listening reel (FFmpeg)."""

import argparse
import math
import struct
import subprocess
import wave
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art" / "audio_sources"
DEST = ROOT / "assets" / "audio"
RATE = 32000

STEEL = ("press.mp3", 18.48)
SLIDE = ("press.mp3", 3.20)
PUMP = ("shotgun_pump_springyspringo.wav", .018)
BOLT = ("rifle_reload_springyspringo.wav", .12)
SWITCH_DOWN = ("console_push.mp3", .117)
SWITCH_LATCH = ("console_push.mp3", .348)
SWITCH_UP = ("console_push.mp3", .920)
BUTTON_CUES = {
    # A single recorded switch contact for each action, without tonal layers.
    "console_select": (SWITCH_DOWN, .61, 1120, .44),
    "console_open": (SWITCH_LATCH, .64, 1250, .50),
    "console_close": (SWITCH_UP, .58, 1050, .46),
    "plot_course": (SWITCH_LATCH, .67, 1300, .50),
    "console_hold": (SWITCH_DOWN, .57, 975, .47),
    "console_resume": (SWITCH_UP, .63, 1180, .49),
}
AIR = ("train_air.mp3", 0)
WHEEL = ("rail_wheels.mp3", 5.4)
COIL = ("relay.mp3", 11)
WATER = ("sluice.mp3", 4)
CANNON = ("cannon_01.ogg", 0)
SHOT = ("shot_01.ogg", 0)
RIFLE = ("ak47.ogg", .12)


@lru_cache(maxsize=None)
def clip(source, length, pitch, high, low):
    filename, start = source
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-ss", str(start), "-i", str(SOURCE / filename),
        "-t", str(length),
        "-af", f"aresample={RATE},asetrate={int(RATE * pitch)},aresample={RATE},"
               f"highpass=f={high},lowpass=f={low}",
        "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-",
    ])
    samples = [value for (value,) in struct.iter_unpack("<f", raw)]
    level = max(abs(value) for value in samples)
    if level < 1e-5:
        raise ValueError(f"Silent source {source}")
    return tuple(
        value / level * min(1, (i + 1) / (RATE * .004), (len(samples) - i) / (RATE * .023))
        for i, value in enumerate(samples)
    )


def layer(source, at, length, pitch, high, low, gain):
    return at, gain, clip(source, length, pitch, high, low)


def resonance(at, length, start, end, gain, *, rise=.015, decay=4.0):
    """A loaded metal or electrical body, with a moving fundamental."""
    amount = round(length * RATE)
    samples = []
    for i in range(amount):
        time = i / RATE
        phase = math.tau * (start * time + (end - start) * time * time / (2 * length))
        edge = min(1, time / rise, (length - time) / .032)
        body = math.sin(phase) + .33 * math.sin(phase * 2.03 + .4)
        body += .14 * math.sin(phase * 3.72 + 1.7)
        samples.append(body * edge * math.exp(-decay * time / length))
    return at, gain, samples


def mix(length, peak, *layers):
    result = [0.0] * round(RATE * length)
    for time, gain, samples in layers:
        start = round(time * RATE)
        for i, value in enumerate(samples[:len(result) - start]):
            result[start + i] += gain * value
    for i in range(1, min(480, len(result)) + 1):
        result[-i] *= (i - 1) / 480
    scale = peak / max(abs(value) for value in result)
    return [value * scale for value in result]


def build():
    cues = {}
    L = layer
    R = resonance

    for name, (source, pitch, cutoff, peak) in BUTTON_CUES.items():
        cues[name] = mix(.050, peak, L(source, 0, .040, pitch, 145, cutoff, 1))
    cues["console_reject"] = mix(.27, .50,
        R(0, .124, 181, 144, .60),
        R(.115, .14, 152, 119, .44))

    cues["mount"] = mix(.60, .77,
        L(SLIDE, .016, .34, .69, 105, 2400, .50),
        L(STEEL, .20, .26, .73, 82, 3100, .88),
        L(PUMP, .392, .18, .76, 175, 3700, .56),
        R(.19, .34, 155, 89, .53))
    cues["mount_ready"] = mix(.23, .58,
        L(PUMP, 0, .18, .85, 160, 3000, .68),
        R(.042, .17, 168, 231, .33))
    cues["refit"] = mix(.57, .70,
        L(BOLT, 0, .27, .78, 170, 2600, .49),
        L(COIL, .073, .24, 1.09, 180, 2800, .29),
        R(.07, .29, 112, 230, .47, rise=.067, decay=2),
        L(PUMP, .35, .18, .84, 160, 4000, .69))
    cues["reclaim"] = mix(.50, .67,
        L(PUMP, 0, .14, .74, 175, 3000, .72),
        L(SLIDE, .11, .33, .85, 125, 2250, .57),
        R(.09, .34, 201, 98, .36, rise=.05))
    cues["supply"] = mix(.41, .63,
        L(STEEL, .008, .23, 1.05, 200, 2700, .44),
        R(.039, .18, 170, 193, .47),
        R(.177, .21, 241, 256, .37))
    cues["rail_switch"] = mix(.37, .69,
        L(PUMP, .011, .23, .64, 120, 3300, .8),
        L(STEEL, .134, .21, .85, 105, 3100, .55))
    cues["bus_guns"] = mix(.43, .66,
        L(COIL, .03, .35, .92, 120, 3050, .40),
        R(.011, .36, 83, 175, .65, rise=.058, decay=2))
    cues["bus_drive"] = mix(.40, .64,
        L(WHEEL, .06, .27, .67, 95, 1900, .42),
        L(PUMP, .01, .15, .74, 165, 2900, .43),
        R(.039, .33, 155, 87, .52, rise=.05))
    cues["dispatch"] = mix(.83, .73,
        L(AIR, 0, .42, .88, 150, 4100, .54),
        L(WHEEL, .14, .62, .67, 84, 3100, .58),
        R(.14, .63, 84, 144, .55, rise=.18, decay=1.9))
    cues["rail_brake"] = mix(.82, .70,
        L(WHEEL, .013, .72, .76, 130, 3500, .54),
        L(AIR, .08, .64, .72, 180, 5100, .61),
        R(.03, .68, 183, 83, .40, rise=.09, decay=2.4))
    cues["rail_stop"] = mix(1.08, .81,
        L(WHEEL, 0, .69, .75, 130, 3300, .64),
        L(AIR, .14, .64, .79, 180, 4800, .62),
        L(STEEL, .59, .27, .70, 72, 3000, .67),
        R(.55, .48, 138, 72, .58, rise=.013, decay=3.3))
    cues["terminal_online"] = mix(1.05, .77,
        L(PUMP, .007, .29, .65, 90, 2700, .54),
        L(COIL, .13, .63, .93, 100, 2250, .27),
        R(.055, .63, 108, 163, .56, rise=.07, decay=2.2),
        R(.28, .59, 190, 223, .34, rise=.06, decay=2.2),
        R(.48, .49, 251, 251, .18, rise=.055))
    cues["relay_energize"] = mix(.54, .68,
        L(COIL, .012, .48, 1.05, 180, 2830, .49),
        R(0, .43, 106, 238, .54, rise=.073, decay=2.9),
        L(PUMP, .26, .23, .81, 150, 3200, .47))
    cues["relay_delivered"] = mix(1.60, .80,
        L(PUMP, .025, .26, .67, 94, 3300, .54),
        L(AIR, .12, .68, .84, 170, 3500, .32),
        L(COIL, .32, 1.17, .93, 100, 2340, .28),
        R(.10, 1.31, 92, 128, .67, rise=.14, decay=2.1),
        R(.24, 1.17, 154, 192, .39, rise=.17, decay=2.25),
        R(.52, 1.01, 217, 258, .27, rise=.13, decay=2.3))
    cues["terminal_down"] = mix(.87, .73,
        L(STEEL, .02, .3, .66, 95, 2450, .51),
        L(COIL, .18, .59, .63, 100, 2400, .34),
        R(.025, .77, 177, 57, .56, rise=.09, decay=2.8))

    cues["raid_scan"] = mix(.48, .66,
        R(0, .19, 274, 219, .61, rise=.023),
        R(.218, .24, 285, 216, .38, rise=.02),
        L(COIL, .08, .34, 1.18, 270, 2900, .29))
    cues["pursuit"] = mix(.40, .62,
        R(0, .13, 173, 145, .54, rise=.023),
        R(.101, .24, 223, 186, .60, rise=.025),
        L(COIL, .04, .28, 1.06, 260, 3100, .23))
    cues["jam"] = mix(.32, .55,
        L(COIL, .01, .29, 1.35, 350, 4100, .60),
        R(.05, .25, 320, 95, .42, rise=.014))
    cues["flood"] = mix(1.45, .70,
        L(STEEL, .035, .32, .67, 96, 2300, .54),
        L(WATER, .12, 1.26, .89, 125, 3200, .61),
        R(.014, .5, 140, 65, .47))

    for variant, pitch in enumerate((.88, 1.04), 1):
        cues[f"repeater_{variant}"] = mix(.19, .72,
            L(RIFLE, .002, .135, pitch, 160, 4750, .77),
            L(PUMP, .049, .115, .91 * pitch, 240, 3400, .25),
            R(.003, .14, 202 * pitch, 108, .45))
        cues[f"strike_{variant}"] = mix(.22, .65,
            L(STEEL, .002, .18, pitch, 280, 4600, .67),
            R(.006, .17, 296 * pitch, 189, .36))
        cues[f"arc_{variant}"] = mix(.31, .67,
            L(COIL, .007, .265, 1.5 * pitch, 400, 5100, .66),
            R(0, .22, 367 * pitch, 137, .50, rise=.018),
            R(.087, .19, 292, 169 * pitch, .23))
    cues["lance"] = mix(.45, .76,
        L(CANNON, .005, .25, .82, 135, 3800, .80),
        L(COIL, .018, .35, 1.27, 300, 3200, .42),
        R(0, .37, 293, 92, .66))
    cues["mortar"] = mix(.39, .73,
        L(CANNON, .029, .285, .77, 90, 2470, .72),
        L(PUMP, 0, .14, .84, 260, 3400, .63),
        R(.019, .314, 181, 69, .68))
    cues["mortar_impact"] = mix(.60, .77,
        L(CANNON, .001, .38, .78, 75, 2700, .75),
        L(SLIDE, .072, .44, .83, 145, 3100, .29),
        R(.008, .53, 151, 56, .52))
    cues["drive_out"] = mix(.39, .56,
        L(COIL, 0, .32, .92, 205, 3100, .53),
        L(STEEL, .064, .25, .82, 105, 2700, .38),
        R(.02, .33, 201, 73, .47))
    cues["kill"] = mix(.36, .62,
        L(STEEL, 0, .27, .79, 170, 3450, .64),
        L(SHOT, .037, .20, .79, 115, 2200, .38),
        R(.03, .24, 169, 76, .49))
    cues["breach"] = mix(.56, .78,
        L(CANNON, 0, .38, .72, 75, 3180, .78),
        L(STEEL, .065, .34, .67, 125, 3390, .55),
        R(.018, .46, 136, 67, .60))
    cues["train_hit"] = mix(.41, .72,
        L(STEEL, 0, .31, .68, 90, 3190, .60),
        L(CANNON, .003, .22, .89, 85, 1420, .42),
        R(.006, .33, 216, 133, .62))
    cues["gun_hit"] = mix(.29, .69,
        L(STEEL, 0, .22, 1.15, 310, 4100, .59),
        L(PUMP, .075, .16, .83, 165, 3200, .41),
        R(.012, .22, 269, 179, .40))
    return cues


def write(path, samples):
    peak = max(abs(value) for value in samples)
    assert 0 < peak < .99 and abs(samples[0]) < .025 and abs(samples[-1]) < .001, path
    with wave.open(str(path), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(b"".join(struct.pack("<h", round(value * 32767)) for value in samples))


def review(path, cues):
    # Representative timing and gains from the game, with a busy combat mix.
    sequence = [
        (.10, "console_open", .140), (.57, "plot_course", .145),
        (1.09, "console_select", .120), (1.43, "mount", .64),
        (2.21, "refit", .55), (3.00, "reclaim", .53),
        (3.68, "dispatch", .66), (4.69, "bus_guns", .50),
        (5.30, "raid_scan", .46), (5.89, "pursuit", .48),
        (6.25, "repeater_1", .36), (6.36, "repeater_2", .36),
        (6.50, "strike_1", .36), (6.64, "lance", .63),
        (6.77, "drive_out", .50), (7.08, "mortar", .59),
        (7.22, "arc_1", .52), (7.60, "train_hit", .70),
        (7.84, "mortar_impact", .65), (8.19, "kill", .43),
        (9.24, "rail_stop", .73), (10.52, "terminal_online", .73),
        (12.12, "relay_delivered", .78),
    ]
    result = [0.0] * (RATE * 14)
    for time, name, gain in sequence:
        for i, value in enumerate(cues[name]):
            result[round(time * RATE) + i] += value * gain
    with wave.open(str(DEST / "machine_ambience.wav")) as bed:
        raw = bed.readframes(bed.getnframes())
        ambience = [value / 32768 for (value,) in struct.iter_unpack("<h", raw)]
        for i in range(len(result) - 1):
            result[i] += ambience[int(i * bed.getframerate() / RATE)] * .29                 * min(1, i / 1500, (len(result) - i - 1) / 5000)
    print(f"Representative mix peak: {max(abs(value) for value in result):.3f}")
    write(path, result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review", type=Path)
    parser.add_argument("--only", metavar="CUE", action="append")
    args = parser.parse_args()
    cues = build()
    for name in args.only or []:
        if name not in cues:
            parser.error(f"Unknown cue: {name}")
    output = cues if args.only is None else {name: cues[name] for name in args.only}
    for name, samples in output.items():
        write(DEST / f"{name}.wav", samples)
    print(f"Wrote {len(output)} PCM cues")
    if args.review:
        review(args.review, cues)
