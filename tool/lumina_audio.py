"""Build Iron Meridian’s production sound palette with Lumina SFX."""

import argparse
import hashlib
import json
import math
import shutil
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

from spatial_sound import lowpass

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ROOT / "assets" / "rail_audio"
RATE = 32000

# Asset, recipe, maximum seconds, target peak (RMS for loops), recipe controls.
PALETTE = (
    ("console_open", "physical-light-switch", .12, .40, {"pitchShift": -2}),
    ("console_close", "physical-light-switch", .10, .35, {"pitchShift": -4}),
    ("console_select", "menu-selection-firm-downclick", .12, .38, {}),
    ("plot_course", "settings-apply-overcentre-latch", .20, .44, {}),
    ("console_hold", "physical-light-switch", .10, .37, {"pitchShift": -5}),
    ("console_resume", "physical-light-switch", .12, .39, {"pitchShift": 1}),
    ("console_reject", "toggle-disabled-rubber-latch", .13, .46, {}),
    ("repeater_1", "mounted-arcade-autocannon-close-dry-report", .19, .65, {"pitchShift": -1.5}),
    ("repeater_2", "mounted-arcade-autocannon-close-dry-report", .19, .65, {"pitchShift": -2.6, "speed": 1.09}),
    ("lance", "ion-blaster-shot", .45, .74, {"pitchShift": -2}),
    ("mortar", "armored-arcade-cannon-low-report-and-hull-ring", .39, .72, {"pitchShift": -2}),
    ("mortar_impact", "soft-earth-explosion-heavy-dirt-fall", .60, .74, {"pitchShift": -1}),
    ("arc_1", "electrical-arc-snap", .31, .63, {"pitchShift": -1}),
    ("arc_2", "electrical-arc-snap", .31, .63, {"pitchShift": -2.5, "speed": 1.1}),
    ("flechette", "arcade-scatter-blast", .28, .67, {"pitchShift": 1}),
    ("tether", "pneumatic-dart-launch", .24, .65, {"pitchShift": -3}),
    ("tether_latch", "armored-track-tensioner-snaps-once", .37, .59, {"pitchShift": 1}),
    ("rocket", "arcade-missile-compact-ignition-snap", .61, .73, {}),
    ("rocket_impact", "burned-out-car-hull-single-concussive-blast", .65, .75, {"pitchShift": -2}),
    ("screen_hit", "energy-shield-light-grazing-contact", .25, .54, {}),
    ("repair_link", "soft-servo-work-arm-connects", .34, .47, {"pitchShift": 2}),
    ("ram_surge", "armored-drive-sprocket-under-strain", .49, .59, {}),
    ("strike_1", "armor-chip-confirms-contact", .15, .55, {}),
    ("strike_2", "armor-chip-confirms-contact", .16, .55, {"pitchShift": -2}),
    ("drive_out", "armored-track-tensioner-snaps-once", .39, .56, {}),
    ("kill", "finisher-confirm-low-grate-snap", .36, .58, {}),
    ("breach", "derelict-boxcar-single-concussive-blast", .56, .76, {}),
    ("train_hit", "service-truck-bumper-hits-steel-bollard", .41, .73, {"pitchShift": -3}),
    ("train_critical", "radar-hard-lock-warning-dry-double-burst", .63, .59, {"pitchShift": -2}),
    ("gun_hit", "metal-ricochet", .29, .64, {"pitchShift": -2}),
    ("pursuit", "radar-console-track-lock", .19, .62, {"pitchShift": -2}),
    ("raid_scan", "radar-console-sweep-contacts", .31, .63, {}),
    ("mount", "armored-hatch-latch-dogs-engage", .60, .68, {}),
    ("mount_ready", "settings-apply-overcentre-latch", .23, .60, {"pitchShift": -4}),
    ("refit", "ratchet-at-workbench-short-tightening-stroke", .57, .68, {}),
    ("reclaim", "workbench-clamp-sprung-loose", .50, .65, {}),
    ("supply", "boat-deck-locker-latch-drops", .41, .58, {}),
    ("bus_guns", "rotary-selector-crosses-one-stop", .18, .59, {"pitchShift": -2}),
    ("bus_drive", "rotary-selector-spun-three-stops", .31, .59, {"pitchShift": -4}),
    ("rail_switch", "car-manual-gear-shift", .37, .66, {"pitchShift": -4}),
    ("relay_energize", "station-maintenance-relay-connects", .54, .65, {}),
    ("dispatch", "regional-passenger-train-door-unlatches", .83, .66, {"pitchShift": -2}),
    ("terminal_online", "amber-guidance-console-connects", 1.05, .72, {"pitchShift": -2}),
    ("relay_delivered", "low-orbit-recovery-beacon-connects", 1.25, .76, {"speed": .79}),
    ("terminal_down", "station-maintenance-relay-loses-power", .87, .69, {"speed": 1.27}),
    ("rail_brake", "heavy-truck-pneumatic-brake-seat", .82, .64, {"pitchShift": -2}),
    ("rail_stop", "train-air-brake-at-a-stop", 1.08, .79, {}),
    ("rail_warning", "heavy-truck-horn", .61, .56, {"pitchShift": -2}),
    ("rail_fire", "arcade-cannon-reservoir-discharge", .42, .69, {"pitchShift": -2}),
    ("rail_crash", "derelict-boxcar-blast-followed-by-falling-debris", .70, .75, {}),
    ("jam", "broken-relay-chatters-then-dies", .32, .54, {"speed": 1.4}),
    ("flood", "flooded-underpass-single-concussive-blast", 1.45, .66, {}),
    ("traction", "train-wheels-over-rail-joints-loop", None, .095, {}),
    ("locomotive_idle", "diesel-truck-idle-loop", None, .076, {"pitchShift": -3}),
    ("machine_ambience", "steel-patrol-cutter-harbor-idle-machinery-loop", None, .048, {}),
    ("turret_swivel", "habitat-rotating-clamp-loop", None, .040, {}),
    ("pursuer_drive", "motorcycle-steady-engine-loop", None, .052, {}),
    ("bastion_drive", "armored-crawler-gravel-creep-loop", None, .065, {}),
)
DRY_ONLY = {
    "console_open", "console_close", "console_select", "plot_course",
    "console_hold", "console_resume", "console_reject", "pursuit", "raid_scan",
    "supply", "terminal_online", "relay_delivered", "terminal_down",
    "machine_ambience", "turret_swivel", "pursuer_drive", "bastion_drive",
    "rail_warning", "train_critical",
}


def decode(path):
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path),
        "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-",
    ])
    return [value for (value,) in struct.iter_unpack("<f", raw)]


def level(samples, target, *, loop=False):
    peak = max(map(abs, samples))
    if not math.isfinite(peak) or peak < 1e-5:
        raise ValueError("Invalid or silent render")
    measure = math.sqrt(sum(value * value for value in samples) / len(samples)) if loop else peak
    gain = min(target / measure, .90 / peak)
    return [sample * gain for sample in samples]


def fade_tail(samples, seconds):
    frames = min(round(seconds * RATE), len(samples))
    for offset in range(1, frames + 1):
        samples[-offset] *= (offset - 1) / frames


def write(path, samples, channels=1):
    peak = max(map(abs, samples))
    if not math.isfinite(peak) or peak >= 1:
        raise ValueError(f"Clipped mix {path.name}: {peak:.3f}")
    with wave.open(str(path), "wb") as stream:
        stream.setparams((channels, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(b"".join(struct.pack("<h", round(value * 32767)) for value in samples))


def render(studio, stage):
    catalog = json.loads((studio / "catalog.json").read_text())
    entries = {sound["id"]: sound for sound in catalog["sounds"]}
    provenance = {}
    for name, recipe, duration, peak, macros in PALETTE:
        loop = duration is None
        command = [
            "node", "scripts/remix.mjs", recipe, "--id", "studio-" + name.replace("_", "-"),
            "--format", "wav", "--dest", str(stage), "--space", "dry", "--wetness", "0",
        ]
        for key, value in macros.items():
            command.append(f"--{key}={value}")
        if name == "rail_stop":
            command.extend(("--fit-seconds", str(duration)))
        process = subprocess.run(command, cwd=studio, capture_output=True, text=True)
        if process.returncode:
            raise RuntimeError(f"{recipe}\n{process.stdout}\n{process.stderr}")
        report = json.loads(process.stdout)
        source = Path(report["file"])
        samples = decode(source)
        source.unlink()
        if loop:
            if not entries[recipe]["loopable"]:
                raise ValueError(f"Expected a loop recipe for {name}")
        else:
            samples = samples[:round(duration * RATE)]
            fade_tail(samples, min(.075, duration * .22))
        samples = level(samples, peak, loop=loop)
        if name == "train_critical":
            # Let the hull impact's transient clear before the warning burst.
            samples = [0.0] * round(.14 * RATE) + samples
        near_path = stage / f"{name}.wav"
        write(near_path, samples)
        outputs = [near_path]
        if name not in DRY_ONLY:
            cutoff = 625 if loop else 860
            distant = lowpass(samples + samples if loop else samples, RATE, cutoff)
            if loop:
                distant = level(distant[len(samples):], peak * .9, loop=True)
            else:
                distant = level(distant, peak * .68)
                fade_tail(distant, .018)
            far_path = stage / f"{name}_far.wav"
            write(far_path, distant)
            outputs.append(far_path)
        provenance[name] = {
            "recipe": recipe, "masterSha256": report["masterSha256"],
            "qaVariants": report["variants"], "credits": report["credits"],
            "assetSha256": {
                asset.name: hashlib.sha256(asset.read_bytes()).hexdigest()
                for asset in outputs
            },
        }
        print(f'{name}: {len(samples) / RATE:.3f}s, Lumina QA passed', flush=True)
    return provenance



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("studio", type=Path, help="Installed Lumina SFX skill directory")
    args = parser.parse_args()
    studio = args.studio.expanduser().resolve()
    with tempfile.TemporaryDirectory(prefix="iron-meridian-lumina-") as temp:
        stage = Path(temp)
        provenance = render(studio, stage)
        AUDIO.mkdir(parents=True, exist_ok=True)
        for asset in stage.glob("*.wav"):
            shutil.copyfile(asset, AUDIO / asset.name)
        (ROOT / "art" / "lumina-audio.json").write_text(json.dumps(provenance, indent=2) + "\n")


if __name__ == "__main__":
    main()
