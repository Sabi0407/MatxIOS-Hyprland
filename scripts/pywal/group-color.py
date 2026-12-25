#!/usr/bin/env python3
# Couleur des fenêtres groupées : une teinte prise dans le fond d'écran, nettement différente de l'accent (pour reconnaître un groupe).
"""group-color.py ACCENT [IMAGE] → #rrggbb"""
import colorsys
import os
import re
import subprocess
import sys

MIN_DIST = 0.17     # écart de teinte minimal avec l'accent (~60°)


def hls(hex_color):
    h = hex_color.lstrip("#")
    return colorsys.rgb_to_hls(*(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))


def dist(a, b):
    d = abs(a - b)
    return min(d, 1 - d)


def from_image(path, accent_hue):
    if not path or not os.path.isfile(path):
        return None
    try:
        out = subprocess.run(["magick", path + "[0]", "-resize", "200x200", "-colors", "16", "-format", "%c", "histogram:info:-"],
                             capture_output=True, text=True, timeout=20).stdout
    except (OSError, subprocess.TimeoutExpired):
        return None
    found = [(int(n), h) for n, h in re.findall(r"^\s*(\d+):.*?#([0-9A-Fa-f]{6})", out, re.M)]
    total = sum(n for n, _ in found) or 1
    best, score = None, 0
    for n, h in found:
        hue, light, sat = hls(h)
        part = n / total
        if sat < 0.25 or not 0.2 <= light <= 0.85 or part < 0.01 or dist(hue, accent_hue) < MIN_DIST:
            continue
        s = part ** 0.5 * sat * dist(hue, accent_hue)
        if s > score:
            best, score = hue, s
    return best


def main():
    accent_hue = hls(sys.argv[1])[0]
    hue = from_image(sys.argv[2] if len(sys.argv) > 2 else "", accent_hue)
    if hue is None:                       # fond presque d'une seule teinte : accent décalé de 130°
        hue = (accent_hue + 0.36) % 1
    r, g, b = colorsys.hls_to_rgb(hue, 0.72, 0.85)    # clair et vif : lisible sur fond sombre
    print("#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255)))


if __name__ == "__main__":
    main()
