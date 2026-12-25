#!/usr/bin/env python3
# Couleur vive dominante d'une pochette (adresse web ou fichier), pour l'accent de l'île pendant la lecture.
"""album-color.py URL → #rrggbb, ou rien si la pochette n'a pas de couleur franche."""
import colorsys
import re
import subprocess
import sys
import urllib.parse
import urllib.request


def pixels(url):
    if url.startswith(("http://", "https://")):
        with urllib.request.urlopen(url, timeout=8) as r:
            data = r.read(8_000_000)
        src, stdin = "-", data
    else:
        src = urllib.parse.unquote(url.split("#")[0].removeprefix("file://"))
        if not src.startswith("/"):
            return ""
        stdin = None
        src += "[0]"
    out = subprocess.run(["magick", src, "-resize", "96x96", "-colors", "12", "-format", "%c", "histogram:info:-"],
                         input=stdin, capture_output=True, timeout=15).stdout
    return out.decode(errors="replace")


def main():
    found = [(int(n), h) for n, h in re.findall(r"^\s*(\d+):.*?#([0-9A-Fa-f]{6})", pixels(sys.argv[1]), re.M)]
    total = sum(n for n, _ in found) or 1
    best, score = None, 0
    for n, h in found:
        hue, light, sat = colorsys.rgb_to_hls(*(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))
        part = n / total
        if sat < 0.22 or not 0.12 <= light <= 0.88 or part < 0.02:
            continue
        s = part ** 0.5 * sat
        if s > score:
            best, score = (hue, sat), s
    if best is None:
        return
    r, g, b = colorsys.hls_to_rgb(best[0], 0.74, min(0.9, max(0.5, best[1])))   # clair : lisible sur l'île noire
    print("#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255)))


if __name__ == "__main__":
    if len(sys.argv) > 1:
        try:
            main()
        except Exception:      # pochette injoignable ou illisible : on garde la couleur du fond d'écran
            pass
