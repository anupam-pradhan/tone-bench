#!/usr/bin/env python3
"""Draws the ToneBench logo into every file that needs it.

    uv run -q --with pillow python tool/make_icon.py

The same shapes are painted inside the app by BrandMark in ui_kit.dart.
"""
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).parent.parent
RES = ROOT / "android/app/src/main/res"
YELLOW, INK = (242, 194, 48), (23, 24, 26)

# x, y, width, height and corner radius on a 32 by 32 grid.
SHAPES = (
    (6.6, 13.6, 3.2, 6.2, 1.6),
    (11.8, 8.6, 3.2, 11.2, 1.6),
    (17, 5.4, 3.2, 14.4, 1.6),
    (22.2, 11.2, 3.2, 8.6, 1.6),
    (4.6, 21.6, 22.8, 2.8, 1.4),
    (7, 22, 2.8, 5.6, 1.4),
    (22.2, 22, 2.8, 5.6, 1.4),
)


def paint(size, corner=0.0):
    """The logo as an image; [corner] rounds the background."""
    big = size * 4
    image = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((0, 0, big - 1, big - 1), corner * big, fill=YELLOW)
    glyph(draw, 0, 0, big / 32)
    return image.resize((size, size), Image.LANCZOS)


def glyph(draw, left, top, unit, ink=INK):
    for x, y, w, h, r in SHAPES:
        box = (left + x * unit, top + y * unit, left + (x + w) * unit, top + (y + h) * unit)
        draw.rounded_rectangle(box, r * unit, fill=ink)


def vector(viewport, size, color, unit=1.0):
    """An Android vector drawable with the logo in the middle."""
    move = lambda v, middle: viewport / 2 + (v - middle) * unit
    paths = []
    for x, y, w, h, r in SHAPES:
        l, t, r = move(x, 16), move(y, 16.5), r * unit
        w, h = w * unit - 2 * r, h * unit - 2 * r
        arc = lambda dx, dy: f"a{r:.2f},{r:.2f} 0 0 1 {dx:.2f},{dy:.2f}"
        paths.append(
            f"M{l + r:.2f},{t:.2f}h{w:.2f}{arc(r, r)}v{h:.2f}{arc(-r, r)}"
            f"h{-w:.2f}{arc(-r, -r)}v{-h:.2f}{arc(r, -r)}z"
        )
    body = "\n".join(f'    <path android:fillColor="{color}" android:pathData="{p}" />' for p in paths)
    return (
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        f'    android:width="{size}dp"\n    android:height="{size}dp"\n'
        f'    android:viewportWidth="{viewport}"\n    android:viewportHeight="{viewport}">\n{body}\n</vector>\n'
    )


def main():
    for name in ("foreground", "monochrome"):
        (RES / f"drawable/ic_launcher_{name}.xml").write_text(vector(108, 108, "#17181A", 2))
    (RES / "drawable/ic_stat_noise.xml").write_text(vector(32, 24, "#FFFFFFFF", 1.15))
    for folder, size in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
        paint(size, 0.22).save(RES / f"mipmap-{folder}/ic_launcher.png", optimize=True)
    store = paint(512).convert("RGB")
    for path in ("fastlane/metadata/android/en-US/images/icon.png", "store_assets/play_store_icon_512.png"):
        store.save(ROOT / path, optimize=True)


if __name__ == "__main__":
    main()
