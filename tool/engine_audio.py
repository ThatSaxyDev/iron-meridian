"""Generate the loopable traction motor bed."""
import math
import random
import struct
import wave
from pathlib import Path

rate = 22050
duration = 4
destination = Path(__file__).resolve().parents[1] / 'assets' / 'audio' / 'traction.wav'
samples = bytearray()
for index in range(duration * rate):
    t = index / rate
    sine = lambda hz, phase=0: math.sin(t * math.tau * hz + phase)
    throb = .62 + .23 * sine(8.5) + .15 * sine(17, .3)
    iron = .39 * sine(46) + .22 * sine(69, .3) + .11 * sine(92, 1) + .14 * sine(138)
    whine = .048 * sine(306) + .026 * sine(427.25)
    samples.extend(struct.pack('<h', int((iron * throb + whine) * 14000)))
with wave.open(str(destination), 'wb') as output:
    output.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))
    output.writeframes(samples)

# The gate starts with a short hydraulic thump, followed by the water surge.
rng = random.Random(702)
sample_count = int(rate * 1.65)
samples = bytearray()
low = 0.0
for index in range(sample_count):
    t = index / rate
    hiss = rng.uniform(-1, 1)
    low += (hiss - low) * .022
    valve = math.sin(math.tau * (52 * t - 13 * t * t)) * math.exp(-t * 9) * .53
    swell = (1 - math.exp(-t * 17)) * max(0, 1 - t / 1.65) ** .82
    flow = (low * 2.1 + hiss * .14) * swell
    samples.extend(struct.pack('<h', int((valve + flow) * 16500)))
with wave.open(str(destination.with_name('flood.wav')), 'wb') as output:
    output.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))
    output.writeframes(samples)

# Artillery uses a tube discharge and a distinct, ground-coupled impact.
# The projector uses a brief sputtering electrical transient.
for name, length in [('mortar', .34), ('mortar_impact', .60), ('arc', .23)]:
    rng = random.Random(name)
    samples = bytearray()
    low = 0.0
    for index in range(int(rate * length)):
        t = index / rate
        noise = rng.uniform(-1, 1)
        low += (noise - low) * .1
        if name == 'mortar':
            tone = math.sin(math.tau * (114 * t - 100 * t * t))
            sound = (.61 * tone + .37 * low) * math.exp(-t * 19)
        elif name == 'mortar_impact':
            tone = math.sin(math.tau * (62 * t - 29 * t * t))
            sound = .66 * tone * math.exp(-t * 11) + .75 * low * math.exp(-t * 7)
        else:
            ripple = .64 + .35 * math.sin(252 * t)
            whine = math.sin(math.tau * (860 * t - 1370 * t * t))
            sound = (.29 * noise + .50 * whine) * ripple * math.exp(-t * 15)
        gate = min(1, t * 1300) * min(1, (length - t) * 80)
        samples.extend(struct.pack('<h', int(sound * gate * 17800)))
    with wave.open(str(destination.with_name(f'{name}.wav')), 'wb') as output:
        output.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))
        output.writeframes(samples)
