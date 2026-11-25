# Iron Meridian

A continental rail-defense game built with Flutter and Flame. Deliver the Aster
relay core across nine operations chosen from twelve. The campaign map keeps
your route, hull, and salvage. Saltland Training is available from the main menu.

## Play

See [How to play Iron Meridian](HOW_TO_PLAY.md) for campaign and combat instructions on desktop and mobile.

## Run

```sh
flutter pub get
flutter run -d macos
# Or select an attached Android or iOS device
flutter devices
flutter run -d DEVICE_ID
```

Run `flutter analyze` and `flutter test` from this directory. The tests
exercise both full campaign routes, save migration, combat rules, trackpad controls, and phone gestures.

The terrain contours, route drawing, and tactical marks are drawn in Flame.
The traction, floodgate, mortar and arc sounds are original and reproducible with `tool/engine_audio.py`.
The remaining WAVs are bundled in `assets/audio/`. See [audio credits](AUDIO_CREDITS.md).

The launcher artwork is in `art/launcher.png`. With Pillow installed, run
`python3 tool/launcher_art.py` to regenerate the platform icons.
