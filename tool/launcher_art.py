"""Export Iron Meridian's launcher artwork for macOS, iOS, Android, and web."""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


PROJECT = Path(__file__).resolve().parents[1]
SIZE = 1024
RESAMPLE = Image.Resampling.LANCZOS


def save_icon(image, path, size):
    image.resize((size, size), RESAMPLE).save(path, optimize=True)


def mac_tile(image):
    # Leave transparent breathing room around the tile for the Dock.
    tile_size = 832
    inset = (SIZE - tile_size) // 2
    mask = Image.new("L", (tile_size, tile_size))
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, tile_size - 1, tile_size - 1), radius=188, fill=255
    )
    tile = Image.new("RGBA", (SIZE, SIZE))
    tile.paste(image.resize((tile_size, tile_size), RESAMPLE), (inset, inset), mask)
    return tile


def mac_composer_layer(image):
    # Blend the artwork into the black Icon Composer canvas.
    inset = 72
    matte = Image.new("L", (SIZE, SIZE))
    ImageDraw.Draw(matte).rounded_rectangle(
        (inset, inset, SIZE - inset - 1, SIZE - inset - 1), radius=140, fill=255
    )
    layer = image.convert("RGBA")
    layer.putalpha(matte.filter(ImageFilter.GaussianBlur(24)))
    return layer


def android_foreground(image):
    # The launcher displays the center 72dp of the 108dp foreground layer.
    layer = Image.new("RGBA", (432, 432))
    layer.paste(image.resize((288, 288), RESAMPLE), (72, 72))
    return layer


def main():
    with Image.open(PROJECT / "art/launcher.png") as source:
        # Pack neutral values as opaque RGB for the iOS asset catalog.
        artwork = source.convert("L").convert("RGB").resize((SIZE, SIZE), RESAMPLE)

    mac = PROJECT / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    tile = mac_tile(artwork)
    for path in mac.glob("app_icon_*.png"):
        save_icon(tile, path, int(path.stem.rsplit("_", 1)[1]))

    composer = PROJECT / "macos/Runner/AppIcon.icon/Assets/Locomotive.png"
    save_icon(mac_composer_layer(artwork), composer, SIZE)

    ios = PROJECT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for entry in json.loads((ios / "Contents.json").read_text())["images"]:
        points = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].removesuffix("x"))
        save_icon(artwork, ios / entry["filename"], round(points * scale))

    android = PROJECT / "android/app/src/main/res"
    foreground = android / "drawable-nodpi/ic_launcher_foreground.png"
    android_foreground(artwork).save(foreground, optimize=True)
    densities = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for density, size in densities.items():
        save_icon(artwork, android / f"mipmap-{density}/ic_launcher.png", size)

    web = PROJECT / "web"
    save_icon(artwork, web / "favicon.png", 32)
    for size in (192, 512):
        save_icon(artwork, web / f"icons/Icon-{size}.png", size)
        save_icon(artwork, web / f"icons/Icon-maskable-{size}.png", size)


if __name__ == "__main__":
    main()
