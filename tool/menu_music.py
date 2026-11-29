"""Render the original Iron Meridian title theme to game-ready stereo PCM."""

from array import array
import math
from pathlib import Path
import sys
import wave

RATE = 32_000
BEAT = .625
FRAMES = round(64 * BEAT * RATE)
DEST = Path(__file__).resolve().parents[1] / "assets/rail_audio/title_theme.wav"


def render():
    left = array("f", [0]) * FRAMES
    right = array("f", [0]) * FRAMES

    def note(start, length, midi, gain, pan, *, struck=False):
        offset = round(start * BEAT * RATE)
        frames = round(length * BEAT * RATE)
        angular = math.tau * 440 * 2 ** ((midi - 69) / 12) / RATE
        l_gain = gain * math.sqrt((1 - pan) / 2)
        r_gain = gain * math.sqrt((1 + pan) / 2)
        for frame in range(frames):
            at = frame / RATE
            remaining = (frames - frame - 1) / RATE
            phase = frame * angular
            if struck:
                attack = min(1, at / .027)
                envelope = attack * math.exp(-at * 1.65) * min(1, remaining / .3)
                sound = (
                    math.sin(phase)
                    + .28 * math.sin(phase * 2.01) * math.exp(-at * 2.8)
                    + .20 * math.sin(phase * 2.76) * math.exp(-at * 6)
                )
            else:
                fade = min(1, at / .85, remaining / 1.2)
                envelope = fade * fade * (3 - 2 * fade)
                sound = (
                    math.sin(phase + .12 * math.sin(at * 1.8))
                    + .19 * math.sin(phase * 2)
                    + .13 * math.sin(phase * 1.006 + .4)
                )
            index = (offset + frame) % FRAMES
            sample = sound * envelope
            left[index] += sample * l_gain
            right[index] += sample * r_gain

    chords = [(38, 45, 53), (34, 46, 53), (43, 50, 58), (45, 52, 55)]
    for repeat in range(2):
        for bar, chord in enumerate(chords):
            start = repeat * 32 + bar * 8
            for midi, gain, pan in zip(chord, (.52, .26, .20), (0, -.43, .43)):
                note(start - .45, 9.15, midi, gain, pan)

    motif = [
        (2, 62), (5.5, 69), (8, 65), (14, 60),
        (19, 62), (22.5, 65), (27, 57), (30, 60),
        (34, 62), (37.5, 69), (40, 65), (45.5, 72),
        (51, 70), (54.5, 65), (59, 64), (61.5, 57),
    ]
    for index, (start, midi) in enumerate(motif):
        pan = -.18 if index % 2 == 0 else .21
        note(start, 4.4, midi, .25, pan, struck=True)
        note(start + .74, 3.6, midi, .054, -pan * 2, struck=True)

    peak = max(max(map(abs, left)), max(map(abs, right)))
    gain = .40 / peak
    pcm = array("h")
    for l_sample, r_sample in zip(left, right):
        pcm.extend((round(l_sample * gain * 32767), round(r_sample * gain * 32767)))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(DEST), "wb") as track:
        track.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        track.writeframes(pcm.tobytes())


if __name__ == "__main__":
    render()
