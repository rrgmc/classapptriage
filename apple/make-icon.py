#!/usr/bin/env python3
"""Makes the icon of the Mac and the iPhone app, Shared/AppIcon.icon, from docs/icon.svg.

    python3 make-icon.py

docs/icon.svg is the picture of all the apps. An Icon Composer document wants its parts as separate
layers without a background: the system draws the shape, the margins, the light and the shadows, and makes
the dark, clear and tinted looks. Icon Composer, which comes with Xcode, opens the result. Change the numbers
here and not there, or the next run undoes the change. README.md says how to look at every look.
"""

import json
import re
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "docs" / "icon.svg"
TARGET = HERE / "Shared" / "AppIcon.icon"

CANVAS = 1024  # the size that Icon Composer expects for a layer
WIDTH = 0.72  # of the canvas, for the drawing
# The box around the drawing, in the units of its paths: left, top, right, bottom.
BOX = (11, 19, 60.6, 57.6)
# The paths of docs/icon.svg, in their order.
NAMES = ("envelope", "badge", "funnel")


def color(value):
    red, green, blue = (int(value[i : i + 2], 16) / 255 for i in (1, 3, 5))
    return {"solid": f"srgb:{red:.5f},{green:.5f},{blue:.5f},1.00000"}


def main():
    svg = SOURCE.read_text(encoding="utf-8")
    paths = re.findall(r"<path [^>]*/>", svg)
    gradient = re.search(r'<linearGradient id="rainbow".*?</linearGradient>', svg, re.DOTALL)
    if len(paths) != len(NAMES) or not gradient:
        raise SystemExit(f"{SOURCE} has other parts than {', '.join(NAMES)}: adapt this script")

    left, top, right, bottom = BOX
    scale = CANVAS * WIDTH / (right - left)
    x = CANVAS / 2 - scale * (left + right) / 2
    y = CANVAS / 2 - scale * (top + bottom) / 2

    shutil.rmtree(TARGET, ignore_errors=True)
    (TARGET / "Assets").mkdir(parents=True)
    for name, path in zip(NAMES, paths):
        definitions = f"  <defs>{gradient.group(0)}</defs>\n" if "url(#" in path else ""
        (TARGET / "Assets" / f"{name}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" '
            f'viewBox="0 0 {CANVAS} {CANVAS}">\n{definitions}'
            f'  <g transform="translate({x:.2f} {y:.2f}) scale({scale:.4f})">{path}</g>\n</svg>\n',
            encoding="utf-8",
        )

    document = {
        "fill-specializations": [
            {"value": {"linear-gradient": [color(part)["solid"] for part in ("#1D5A92", "#103457")]}},
            {"appearance": "dark", "value": color("#1C1C1E")},
        ],
        # The first group and the first layer are on top.
        "groups": [
            {
                "layers": [
                    {"name": "funnel", "image-name": "funnel.svg"},
                    {"name": "badge", "image-name": "badge.svg"},
                ],
                "shadow": {"kind": "neutral", "opacity": 0.4},
                "translucency": {"enabled": False, "value": 0.5},
            },
            {
                "layers": [{"name": "envelope", "image-name": "envelope.svg"}],
                "shadow": {"kind": "neutral", "opacity": 0.4},
                "translucency": {"enabled": False, "value": 0.5},
            },
        ],
        "supported-platforms": {"squares": "shared"},
    }
    (TARGET / "icon.json").write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")
    print(f"Made {TARGET.relative_to(HERE)}")


if __name__ == "__main__":
    main()
