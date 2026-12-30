#!/usr/bin/env python3
"""Turns drawn screens into Google Play pictures (1080x1920).

    python3 tool/store_pictures.py <dark-dir> <light-dir> <out-dir>
"""
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

W, H = 1080, 1920
YELLOW, INK = (243, 194, 49), (23, 25, 27)
PHONE_W, TOP, BEZEL, CORNER = 944, 400, 14, 64
FONT = pathlib.Path(__file__).parent.parent / "assets/fonts/Barlow_700Bold.ttf"

# Screen, headline, theme and background, in store order.
PICTURES = (
    ("meter", "How loud is it?\nSee it in decibels", "dark", YELLOW),
    ("noise_log", "Noisy neighbors?\nLog it all night", "light", INK),
    ("sound", "See every tone\nin a sound", "dark", YELLOW),
    ("tuner", "Tune guitar, bass,\nviolin and more", "light", INK),
    ("room", "Find the tones your\nroom makes louder", "dark", YELLOW),
    ("feedback", "Stop the howl\non stage", "light", INK),
    ("echoes", "Measure echo\nin any room", "dark", YELLOW),
    ("tools", "All your sound tools\nin one app", "light", INK),
)


def rounded(size, radius):
    big = Image.new("L", (size[0] * 3, size[1] * 3), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, big.width - 1, big.height - 1), radius * 3, fill=255)
    return big.resize(size, Image.LANCZOS)


def picture(shot, headline, background):
    canvas = Image.new("RGB", (W, H), background)
    ink = INK if background == YELLOW else YELLOW
    font = ImageFont.truetype(str(FONT), 100)
    draw = ImageDraw.Draw(canvas)
    box = draw.multiline_textbbox((0, 0), headline, font=font, spacing=6)
    assert box[2] <= W - 80, headline
    draw.multiline_text((W / 2, 205), headline, font=font, fill=ink, spacing=6, align="center", anchor="mm")
    screen = shot.resize((PHONE_W - 2 * BEZEL, round(shot.height * (PHONE_W - 2 * BEZEL) / shot.width)), Image.LANCZOS)
    body = (PHONE_W, screen.height + 2 * BEZEL)
    x = (W - PHONE_W) // 2
    edge = (0, 0, 0) if background == YELLOW else (70, 74, 78)
    canvas.paste(edge, (x, TOP), rounded(body, CORNER))
    canvas.paste(screen, (x + BEZEL, TOP + BEZEL), rounded(screen.size, CORNER - BEZEL))
    return canvas


def main(dark, light, out):
    pathlib.Path(out).mkdir(parents=True, exist_ok=True)
    for i, (name, headline, theme, background) in enumerate(PICTURES, 1):
        shot = Image.open(pathlib.Path(dark if theme == "dark" else light) / f"{name}.png").convert("RGB")
        picture(shot, headline, background).save(pathlib.Path(out) / f"{i}_{name}.png", optimize=True)


if __name__ == "__main__":
    main(*sys.argv[1:4])
