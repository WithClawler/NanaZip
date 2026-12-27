"""Draws every LalaZip icon file from the vector sources in this folder.

Needs Python with Pillow and Google Chrome. Run it from anywhere:
    python3 Assets/LalaZip/Generate.py [path of the Chrome executable]
"""

import io
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
CHROME = (sys.argv[1] if len(sys.argv) > 1 else
          "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
MASTER = 2048
SMALL_LIMIT = 32
ICON_SIZES = [16, 20, 24, 32, 40, 48, 64, 256]
# The Windows shell never asks for anything larger than 256 pixels.
TARGET_SIZES = [
    16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 120, 128, 144, 192, 256]
SCALES = [100, 125, 150, 200, 400]
# Logo name: width, height, share of the height which the logo takes.
TILES = {
    "LargeTile": (310, 310, 0.40),
    "SmallTile": (71, 71, 0.68),
    "Square150x150Logo": (150, 150, 0.50),
    "Square44x44Logo": (44, 44, 1.00),
    "StoreLogo": (50, 50, 1.00),
    "Wide310x150Logo": (310, 150, 0.50),
}
CONTRASTS = {"": "Standard", "black": "ContrastBlack", "white": "ContrastWhite"}


def render(svg_path):
    with tempfile.TemporaryDirectory() as folder:
        page = Path(folder, "page.html")
        svg = re.sub(r'(<svg[^>]*?) width="\d+" height="\d+"',
                     rf'\1 width="{MASTER}" height="{MASTER}"',
                     svg_path.read_text("utf-8"), count=1)
        page.write_text(f"<body style='margin:0;overflow:hidden'>{svg}", "utf-8")
        shot = Path(folder, "shot.png")
        subprocess.run(
            [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
             f"--user-data-dir={folder}/profile", "--force-device-scale-factor=1",
             "--default-background-color=00000000",
             f"--window-size={MASTER},{MASTER}", f"--screenshot={shot}",
             page.as_uri()],
            check=True, capture_output=True)
        return Image.open(io.BytesIO(shot.read_bytes())).convert("RGBa")


MASTERS = {path.stem: render(path) for path in sorted(HERE.glob("*.svg"))}


def draw(name, size):
    source = MASTERS.get(f"{name}.Small") if size <= SMALL_LIMIT else None
    source = source or MASTERS[name]
    return source.resize((size, size), Image.LANCZOS).convert("RGBA")


def save(image, name):
    image.save(HERE / "Package" / name, optimize=True)


def tile(name, scale, contrast):
    width, height, share = TILES[name]
    width = int(width * scale / 100 + 0.5)
    height = int(height * scale / 100 + 0.5)
    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    size = round(height * share)
    logo = draw(CONTRASTS[contrast], size)
    canvas.paste(logo, ((width - size) // 2, (height - size) // 2))
    return canvas


def icon(name, path):
    images = [draw(name, size) for size in ICON_SIZES]
    images[-1].save(path, format="ICO", append_images=images[:-1],
                    sizes=[(size, size) for size in ICON_SIZES])


(HERE / "Package").mkdir(exist_ok=True)
for target in TARGET_SIZES:
    save(draw("ArchiveFile", target), f"ArchiveFile.targetsize-{target}.png")
    for contrast, kind in CONTRASTS.items():
        suffix = f"_contrast-{contrast}" if contrast else ""
        for form in ("", "_altform-unplated", "_altform-lightunplated"):
            save(draw(kind, target),
                 f"Square44x44Logo.targetsize-{target}{form}{suffix}.png")
for tile_name in TILES:
    for scale in SCALES:
        for contrast in CONTRASTS:
            suffix = f"_contrast-{contrast}" if contrast else ""
            save(tile(tile_name, scale, contrast),
                 f"{tile_name}.scale-{scale}{suffix}.png")
icon("Standard", HERE / "LalaZip.ico")
icon("SelfExtractingExecutable", HERE / "LalaZipSfx.ico")
draw("Standard", 64).save(HERE / "LalaZip.png", optimize=True)
