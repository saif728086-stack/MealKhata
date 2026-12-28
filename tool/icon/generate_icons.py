#!/usr/bin/env python3
"""Generate launcher icon PNGs from committed base64 text.

The GitHub push tooling used for this repo only accepts UTF-8 files, so the
launcher artwork is committed as base64 text (the largest density of each
icon) and this script decodes + resizes it into every mipmap density.
CI runs it before building the APK; it can also be run locally:

    python3 tool/icon/generate_icons.py
"""

import base64
import io
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
ICON_DIR = Path(__file__).resolve().parent
RES_DIR = REPO_ROOT / "android" / "app" / "src" / "main" / "res"

# Pixel size per density. ic_launcher is the legacy 48dp icon;
# ic_launcher_foreground is the adaptive-icon foreground layer (108dp).
ICON_SIZES = {
    "ic_launcher": {
        "mdpi": 48,
        "hdpi": 72,
        "xhdpi": 96,
        "xxhdpi": 144,
        "xxxhdpi": 192,
    },
    "ic_launcher_foreground": {
        "mdpi": 108,
        "hdpi": 162,
        "xhdpi": 216,
        "xxhdpi": 324,
        "xxxhdpi": 432,
    },
}


def main() -> None:
    for name, densities in ICON_SIZES.items():
        encoded = (ICON_DIR / f"{name}.b64").read_text(encoding="ascii")
        source = Image.open(io.BytesIO(base64.b64decode(encoded)))
        source.load()
        for density, size in densities.items():
            out_dir = RES_DIR / f"mipmap-{density}"
            out_dir.mkdir(parents=True, exist_ok=True)
            if source.size == (size, size):
                icon = source
            else:
                icon = source.resize((size, size), Image.LANCZOS)
            out_path = out_dir / f"{name}.png"
            icon.save(out_path, "PNG", optimize=True)
            print(f"{out_path.relative_to(REPO_ROOT)} {size}x{size}")


if __name__ == "__main__":
    main()
