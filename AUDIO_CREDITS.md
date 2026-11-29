# Iron Meridian audio

The game ships the Lumina SFX palette in `assets/rail_audio/`. The palette
covers console feedback, weapons and impacts, railway events, operation alerts
and outcomes, plus motion loops. The title screen plays an original 40-second score. The campaign chart has no background track. Before dispatch and at stops, the train uses spatial near and far diesel-idle cues. The former continuous machinery room tone is disabled. World cues have filtered
distance takes. The chart camera controls gain and stereo position. Overview
keeps the width of the battle audible with a broader field and filtered cues. Zooming in favors the nearby fight.

Regenerate the game WAVs with Node.js and FFmpeg installed:

```sh
python3 tool/lumina_audio.py ~/.agents/skills/lumina-sfx
python3 tool/menu_music.py
```

The [Lumina SFX license](https://github.com/LuminaBench/lumina-sfx/blob/main/LICENSE)
covers the game exports. Recipe IDs, recording credits, QA results and shipped
WAV hashes are in [the audio manifest](art/lumina-audio.json).

## Earlier palette

The earlier sound palette used rail and workshop recordings, cut and mixed with original
low-frequency resonances. Build, weapon ready, refit and recovery have separate
cues. The terminal arrival combines wheel friction, an air discharge and a
settling lock. Operation clearance, final relay delivery and defeat have distinct
cues. The mixer plays repeated combat sounds with alternating takes, distance
attenuation and lower background gain during important railway events.

`python3 tool/dispatch_sound.py` regenerates the event WAVs from the sources below
using FFmpeg. Add `--review /tmp/iron-meridian-audio.wav` to export a listening reel
at representative game gains. The machinery bed, turret swivel and traction
loops are generated separately using `python3 tool/ambience_audio.py`. The runtime
rail brake and stop cues are owned by `dispatch_sound.py`.

Menu and camera buttons use individual downstroke, latch and return cuts from the
same recorded push switch. Opening, confirming, backing out, pausing and resuming
use different short contacts voiced as controls on the same console.

## Spatial mix

The animated camera acts as the chart listener. The mix updates gain and stereo
position for moving sources and playing tails as the view pans and zooms. At
overview scale the world uses lower gain and softer attack, including for a full
hostile column. Engine loops follow the train, active swivels, light contacts and
heavy vehicles. Contact drive is based on the stride actually applied by the
simulation, so a stopped contact falls quiet. Briefing and warning cues retain
their own level, with a small stereo bias toward the control or contact.

After regenerating the event cues or machinery loops, run
`python3 tool/spatial_sound.py` to rebuild the filtered distant takes and
contact drives. The latter use the attributed wheel, relay and steel recordings
below. Distant takes are selected at cue onset. Gain and balance continue to
follow camera motion for the rest of the sound.

## Recorded sources

All are released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
The retained copies in `art/audio_sources/` stay outside the game bundle.

| Source | Recording |
| --- | --- |
| `console_push.mp3` | cookies+policy, [Push Toggle Switch 1](https://freesound.org/people/cookies%2Bpolicy/sounds/556630/) |
| `train_air.mp3` | Singular_Estudio, [Train air release between cars](https://freesound.org/people/Singular_Estudio/sounds/136462/) |
| `rail_wheels.mp3` | JotrainG, [Train Wheels Ringing Around Bend](https://freesound.org/people/JotrainG/sounds/700035/) |
| `press.mp3` | rsellick, [Kettlebell on concrete](https://freesound.org/people/rsellick/sounds/545544/) |
| `relay.mp3` | Craig Smith, [Electrical Buzz](https://freesound.org/people/craigsmith/sounds/438501/) |
| `sluice.mp3` | LPA134, [Sluice of the Canal du Midi](https://freesound.org/people/LPA134/sounds/547231/) |
| `rifle_reload_springyspringo.wav`, `shotgun_pump_springyspringo.wav` | SpringySpringo, [Gun reload sounds](https://opengameart.org/content/gun-reload-sounds) |
| `cannon_01.ogg`, `shot_01.ogg` | rubberduck, [25 CC0 bang/firework SFX](https://opengameart.org/content/25-cc0-bang-firework-sfx) |
| `ak47.ogg` | Ben Jaszczak, Brian Nelson, Kevin Heras and Matthew Nanney, [The Free Firearm Sound Library](https://opengameart.org/content/the-free-firearm-sound-library) |

For the repeated-event approach, see Audiokinetic's [Wwise User's Guide on random and sequence containers](https://www.audiokinetic.com/files/?get=2015.1.9_5624%2FWwise_UserGuide_en.pdf).
