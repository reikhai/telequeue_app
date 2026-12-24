"""Makes the app icon and the iPhone launch picture, for iOS and Android.

Draws the login screen's logo, a heart with a pulse line cut out of it, so it
needs no licence. The same shape is in `lib/core/widgets/telequeue_logo.dart`.
Needs Pillow. Run from anywhere: python3 tools/make_app_icon.py
"""
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / 'ios/Runner/Assets.xcassets'
ANDROID = ROOT / 'android/app/src/main/res'

# AppColors.primary and primaryDark, the app's gradient.
TOP, BOTTOM = (0x70, 0x44, 0xD5), (0x56, 0x31, 0xB0)
SMOOTH = 4  # drawn this many times larger, then reduced

# On a 24 by 24 grid: where the heart starts, then its curves.
START = (12, 21.35)
CURVES = [
    ((10.55, 20.03),) * 3,
    ((5.4, 15.36), (2, 12.28), (2, 8.5)),
    ((2, 5.42), (4.42, 3), (7.5, 3)),
    ((9.24, 3), (10.91, 3.81), (12, 5.09)),
    ((13.09, 3.81), (14.76, 3), (16.5, 3)),
    ((19.58, 3), (22, 5.42), (22, 8.5)),
    ((22, 12.28), (18.6, 15.36), (13.45, 20.04)),
]
PULSE = [
    (0, 0.5), (0.28, 0.5), (0.38, 0.2), (0.5, 0.9), (0.6, 0.35), (0.68, 0.5),
    (1, 0.5),
]
PULSE_WIDTH, PULSE_HEIGHT = 24 * 32 / 44, 24 * 17 / 44
PULSE_LINE = PULSE_WIDTH * 0.075


def heart():
    points = [START]
    for a, b, end in CURVES:
        start = points[-1]
        for step in range(1, 41):
            t = step / 40
            points.append(tuple(
                (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1
                + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3
                for p0, p1, p2, p3 in zip(start, a, b, end)
            ))
    return points


def pulse():
    return [
        (12 + (x - 0.5) * PULSE_WIDTH, 12 + (y - 0.5) * PULSE_HEIGHT)
        for x, y in PULSE
    ]


def logo_mask(size, logo):
    """The logo, `logo` pixels wide, in the middle of a square of `size`."""
    big = size * SMOOTH
    scale = logo * SMOOTH / 24

    def place(points):
        return [(big / 2 + (x - 12) * scale, big / 2 + (y - 12) * scale)
                for x, y in points]

    mask = Image.new('L', (big, big))
    ImageDraw.Draw(mask).polygon(place(heart()), fill=255)
    cut = Image.new('L', (big, big))
    draw = ImageDraw.Draw(cut)
    line = place(pulse())
    width = PULSE_LINE * scale
    draw.line(line, fill=255, width=round(width))
    for x, y in line:  # round ends and corners
        draw.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2),
                     fill=255)
    return ImageChops.subtract(mask, cut).resize((size, size), Image.LANCZOS)


def icon(size):
    image = Image.new('RGB', (size, size))
    draw = ImageDraw.Draw(image)
    for y in range(size):
        t = y / max(1, size - 1)
        draw.line([(0, y), (size, y)], fill=tuple(
            round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    image.paste((255, 255, 255), (0, 0), logo_mask(size, size * 0.72))
    return image


def logo(size):
    image = Image.new('RGBA', (size, size), (255, 255, 255, 0))
    image.putalpha(logo_mask(size, size))
    return image


def main():
    master = icon(1024)
    folder = IOS / 'AppIcon.appiconset'
    for entry in json.loads((folder / 'Contents.json').read_text())['images']:
        size = round(float(entry['size'].split('x')[0])
                     * int(entry['scale'].rstrip('x')))
        master.resize((size, size), Image.LANCZOS).save(
            folder / entry['filename'], optimize=True)

    for scale in (1, 2, 3):
        suffix = '' if scale == 1 else f'@{scale}x'
        logo(112 * scale).save(
            IOS / f'LaunchImage.imageset/LaunchImage{suffix}.png', optimize=True)

    # Before Android 8. Later versions use the vector icon in res/drawable.
    for name, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144,
                       'xxxhdpi': 192}.items():
        master.resize((size, size), Image.LANCZOS).save(
            ANDROID / f'mipmap-{name}/ic_launcher.png', optimize=True)


if __name__ == '__main__':
    main()
