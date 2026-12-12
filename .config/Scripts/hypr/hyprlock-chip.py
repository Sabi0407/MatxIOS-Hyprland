#!/usr/bin/env python3
"""hyprlock-chip.py — pastille Material (icône + texte) rendue en PNG pour hyprlock.

usage : hyprlock-chip.py <align west|east|center> <taille px (carré, à 2x)> <ton normal|orange|red> <texte…>

Le texte vient de hyprlock-info.sh : chaque icône Nerd Font (« 󰖩 ») en tête de segment est
remplacée par l'icône Material Design correspondante (material-glyphs.json). Fond tonal arrondi,
couleurs de la palette matugen de l'île. Affiche le chemin du PNG (blank.png si texte vide).
"""
import hashlib, json, os, re, subprocess, sys
from PIL import Image, ImageChops, ImageDraw, ImageFont

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hyprlock-info")
os.makedirs(STATE, exist_ok=True)
align, size, tone = sys.argv[1], int(sys.argv[2]), sys.argv[3]
text = " ".join(sys.argv[4:]).strip()
blank = os.path.join(STATE, "blank.png")
if not text:
    print(blank); sys.exit(0)

GLYPHS = json.load(open(os.path.join(HOME, ".config/Scripts/hypr/material-glyphs.json")))
MAP = {0xF099D: "vpn_lock", 0xF099E: "vpn_key", 0xF05A9: "wifi", 0xF05AA: "wifi_off", 0xF0200: "settings_ethernet",
       0xF009A: "notifications", 0xF0026: "warning", 0xF0A9B: "keyboard_capslock", 0xF0307: "key",
       0xF051B: "timer", 0xF0FB4: "coffee", 0xF012C: "check_circle", 0xF051F: "schedule",
       0xF008E: "battery_2_bar", 0xF007A: "battery_2_bar", 0xF007B: "battery_2_bar", 0xF007C: "battery_2_bar",
       0xF007D: "battery_4_bar", 0xF007E: "battery_4_bar", 0xF007F: "battery_4_bar", 0xF0080: "battery_4_bar",
       0xF0081: "battery_full", 0xF0082: "battery_full", 0xF0079: "battery_full", 0xF0084: "battery_charging_full"}
TONES = {"keyboard_capslock": (255, 165, 2), "key": (255, 165, 2), "warning": (255, 71, 87)}
try:
    pal = json.load(open(os.path.join(HOME, ".cache/dynamique-island/colors.json")))
except Exception:
    pal = {}
def hexrgb(h, d):
    h = (pal.get(h) or d).lstrip("#"); return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))
accent = hexrgb("primary", "#a9c7ff"); fg = hexrgb("cream", "#e1e2ea"); bg = hexrgb("surface_container_high", "#1c1c1d")

try:
    style = json.load(open(os.path.join(os.environ.get("XDG_STATE_HOME", os.path.join(HOME, ".local/state")), "dynamique-island/flags.json"))).get("uiStyle", "material")
except Exception:
    style = "material"
glass = style == "classic"
key = hashlib.md5(f"{align}|{size}|{tone}|{text}|{accent}|{fg}|{bg}|{style}".encode()).hexdigest()[:12]
out = os.path.join(STATE, f"chipx-{key}.png")
if os.path.exists(out):
    print(out); sys.exit(0)

# segments : une icône Nerd Font démarre un segment
segs, cur = [], None
for ch in text:
    if 0xF0000 <= ord(ch) <= 0xFFFFF:
        cur = [MAP.get(ord(ch)), ""]; segs.append(cur)
    else:
        if cur is None: cur = [None, ""]; segs.append(cur)
        cur[1] += ch
segs = [(g, re.sub(r"^[\s·]+|[\s·]+$", "", t)) for g, t in segs]
segs = [(g, t) for g, t in segs if g or t]

fpath = subprocess.run(["fc-match", "-f", "%{file}", "Adwaita Sans"], capture_output=True, text=True).stdout.strip()
font = ImageFont.truetype(fpath, 27)
ICON = 38; GAP = 12; SEP = 26; PADX = 26; H = 62

def icon_img(name, color):
    color = TONES.get(name, color)
    d = GLYPHS.get(name)
    if not d: return None
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="{ICON}" height="{ICON}"><path d="{d}" fill="rgb{color}"/></svg>'
    p = subprocess.run(["rsvg-convert", "-w", str(ICON), "-h", str(ICON)], input=svg.encode(), capture_output=True)
    if p.returncode: return None
    from io import BytesIO
    return Image.open(BytesIO(p.stdout)).convert("RGBA")

parts = []  # (img|None, text, width)
for g, t in segs:
    im = icon_img(g, accent) if g else None
    tw = int(font.getlength(t)) if t else 0
    w = (ICON if im else 0) + (GAP if im and t else 0) + tw
    parts.append((im, t, w))
inner = sum(p[2] for p in parts) + SEP * (len(parts) - 1)
W = min(size, inner + 2 * PADX)
canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
chip = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(chip)
if glass:
    # Glass : même verre que les pastilles de l'île (blanc translucide teinté, reflet en haut, liseré fin).
    chip.alpha_composite(Image.new("RGBA", (W, H), (255, 255, 255, 26)))
    sheen = Image.new("RGBA", (W, H), (0, 0, 0, 0)); sp = sheen.load()
    for yy in range(H // 2):
        for xx in range(W):
            sp[xx, yy] = (255, 255, 255, int(46 * (1 - yy / (H / 2))))
    chip.alpha_composite(sheen)
    cm = Image.new("L", (W, H), 0)
    ImageDraw.Draw(cm).rounded_rectangle((0, 0, W - 1, H - 1), radius=H // 2, fill=255)
    chip.putalpha(ImageChops.multiply(chip.getchannel("A"), cm))
    ImageDraw.Draw(chip).rounded_rectangle((0, 0, W - 1, H - 1), radius=H // 2, outline=(255, 255, 255, 80), width=2)
else:
    d.rounded_rectangle((0, 0, W - 1, H - 1), radius=H // 2, fill=bg + (150,))
x = PADX
for i, (im, t, w) in enumerate(parts):
    if im:
        chip.alpha_composite(im, (x, (H - ICON) // 2)); x += ICON + (GAP if t else 0)
    if t:
        d.text((x, H // 2), t, font=font, fill=fg + (255,), anchor="lm"); x += int(font.getlength(t))
    x += SEP
cx = {"west": 0, "east": size - W, "center": (size - W) // 2}[align]
canvas.alpha_composite(chip, (cx, (size - H) // 2))
canvas.save(out)
# vieilles pastilles
files = sorted((os.path.join(STATE, f) for f in os.listdir(STATE) if f.startswith("chipx-")), key=os.path.getmtime, reverse=True)
for f in files[40:]:
    try: os.remove(f)
    except OSError: pass
print(out)
