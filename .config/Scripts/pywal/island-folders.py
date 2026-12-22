#!/usr/bin/env python3
"""Dossiers Papirus à la couleur EXACTE de l'accent de l'île (équivalent de papirus-folders, sans droits root).
Crée/maj le thème utilisateur « Papirus-Island » (~/.local/share/icons) : il hérite de Papirus-Dark et ne contient que les
icônes de dossiers. Les icônes bleues de Papirus sont recoloriées avec l'accent (~/.cache/dynamique-island/colors.json,
clé « primary »), et les noms d'origine pointent vers ces copies. Sans palette lisible, ou avec `island-folders.py <couleur>`,
de simples liens vers une couleur Papirus. Lancé par palette-apply.sh à chaque changement de fond.
Avec `--image fond.jpg` et sans palette, la couleur vient de la teinte dominante du fond d'écran."""
import json, os, re, sys, shutil, subprocess, time

SRC = "/usr/share/icons/Papirus"
DST = os.path.expanduser("~/.local/share/icons/Papirus-Island")
COLORS = {"red": "ef5350", "carmine": "b3243c", "pink": "ec407a", "magenta": "ba68c8", "violet": "7e57c2", "indigo": "5c6bc0",
          "blue": "42a5f5", "cyan": "26c6da", "darkcyan": "00838f", "teal": "26a69a", "green": "66bb6a", "yellow": "fdd835",
          "orange": "ffa726", "deeporange": "ff7043", "brown": "8d6e63", "paleorange": "ffcc80", "bluegrey": "78909c", "grey": "9e9e9e"}

def nearest(hexc):
    r, g, b = (int(hexc[i:i + 2], 16) for i in (1, 3, 5))
    best, bd = "blue", 1e9
    for n, h in COLORS.items():
        cr, cg, cb = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        d = 2 * (r - cr) ** 2 + 4 * (g - cg) ** 2 + 3 * (b - cb) ** 2
        if d < bd: best, bd = n, d
    return best

def from_image(path):
    """Couleur Papirus la plus proche de la teinte dominante de l'image ; gris si le fond est presque sans couleur."""
    import colorsys
    from PIL import Image
    im = Image.open(path).convert("RGB"); im.thumbnail((96, 96))
    bins = [[0.0, 0.0, 0.0, 0.0] for _ in range(36)]  # poids, somme s, somme v, (réservé)
    total = 0.0
    raw = im.tobytes()
    for i in range(0, len(raw) - 2, 3):
        r, g, b = raw[i], raw[i + 1], raw[i + 2]
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        w = (s ** 1.5) * (v ** 1.2)
        if w < 0.02: continue
        k = int(h * 36) % 36
        bins[k][0] += w; bins[k][1] += w * s; bins[k][2] += w * v; total += w
    if total < 1.0: return "grey"
    # Fenêtre glissante de 3 classes (30°) : évite qu'une teinte coupée en deux par une frontière de classe perde contre une autre.
    best = max(range(36), key=lambda k: sum(bins[(k + d) % 36][0] for d in (-1, 0, 1)))
    grp = [bins[(best + d) % 36] for d in (-1, 0, 1)]
    wsum = sum(x[0] for x in grp)
    # Teinte moyenne du groupe (vecteur, car la teinte est circulaire).
    import math
    cx = sum(x[0] * math.cos(2 * math.pi * ((best + d + 0.5) / 36)) for x, d in zip(grp, (-1, 0, 1)))
    cy = sum(x[0] * math.sin(2 * math.pi * ((best + d + 0.5) / 36)) for x, d in zip(grp, (-1, 0, 1)))
    hue = (math.atan2(cy, cx) / (2 * math.pi)) % 1.0
    sat = sum(x[1] for x in grp) / wsum
    if sat < 0.12: return "grey"
    r, g, b = colorsys.hsv_to_rgb(hue, max(sat, 0.55), 0.85)
    return nearest("#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255)))

def accent():
    """Accent exact du thème (celui des sélections et des boutons), ou None si la palette est illisible."""
    try:
        c = json.load(open(os.path.expanduser("~/.cache/dynamique-island/colors.json")))["primary"]
    except Exception:
        return None
    return c.lower() if re.fullmatch(r"#[0-9a-fA-F]{6}", c or "") else None

def shade(hexc, k):
    return "#" + "".join("%02x" % round(int(hexc[i:i + 2], 16) * k) for i in (1, 3, 5))

def recolor(src, dst, color):
    """Copie une icône bleue Papirus en remplaçant ses trois bleus (face, dos, symbole) par des tons de `color`."""
    svg = open(src, encoding="utf-8").read()
    for old, new in (("#5294e2", color), ("#4877b1", shade(color, 0.76)), ("#1d344f", shade(color, 0.30))):
        svg = re.sub(old, new, svg, flags=re.I)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    open(dst, "w", encoding="utf-8").write(svg)

def main():
    exact = None if len(sys.argv) > 1 and sys.argv[1] in COLORS else accent()
    if exact:
        color = exact
    elif len(sys.argv) > 2 and sys.argv[1] == "--image":
        try: color = from_image(sys.argv[2])
        except Exception as e: print("island-folders: image illisible :", e, file=sys.stderr); return 1
    elif len(sys.argv) > 1 and sys.argv[1] in COLORS: color = sys.argv[1]
    else:
        try: color = nearest(json.load(open(os.path.expanduser("~/.cache/dynamique-island/colors.json")))["primary"])
        except Exception as e: print("island-folders: palette illisible :", e, file=sys.stderr); return 1
    stamp = os.path.join(DST, ".color"); want = color + " v4"
    if os.path.exists(stamp) and open(stamp).read().strip() == want: return 0
    # Construction dans un dossier voisin puis échange atomique : GTK ne voit jamais un thème à moitié construit (il garderait
    # alors des icônes bleues en mémoire).
    NEW, OLD = DST + ".new", DST + ".old"
    for d in (NEW, OLD):
        if os.path.isdir(d): shutil.rmtree(d)
    os.makedirs(NEW)
    idx = open(SRC + "/index.theme", encoding="utf-8").read()
    idx = re.sub(r"(?m)^Name=.*$", "Name=Papirus-Island", idx, count=1)
    idx = re.sub(r"(?m)^Comment=.*$", "Comment=Papirus-Dark avec les dossiers à la couleur de l'accent de l'île", idx, count=1)
    idx = re.sub(r"(?m)^Inherits=.*$", "Inherits=Papirus-Dark", idx, count=1)
    open(NEW + "/index.theme", "w", encoding="utf-8").write(idx)
    # Toute icône qui, en suivant les liens jusqu'au bout (folder-downloads -> folder-download -> folder-blue-download…), aboutit à une
    # variante BLEUE reçoit un lien vers la même variante de la couleur choisie. (Avant : seuls les liens directs vers *-blue-* étaient
    # refaits, d'où des dossiers restés dans l'ancienne couleur : Téléchargements, Public, Maison…)
    blue = re.compile(r"^((?:folder|user)-)blue((?:-.*)?\.svg)$")
    n = 0
    for root, dirs, files in os.walk(SRC):
        for f in files:
            p = os.path.join(root, f)
            if not os.path.islink(p): continue
            real = os.path.realpath(p); m = blue.match(os.path.basename(real))
            if not m: continue
            out = os.path.join(NEW, os.path.relpath(root, SRC))
            if exact:
                # Lien relatif : il reste bon après le renommage de NEW en DST.
                colored = os.path.join(NEW, "_teinte", os.path.relpath(real, SRC))
                if not os.path.exists(colored): recolor(real, colored, color)
                colored = os.path.relpath(colored, out)
            else:
                colored = os.path.join(os.path.dirname(real), m.group(1) + color + m.group(2))
                if not os.path.exists(colored): continue
            os.makedirs(out, exist_ok=True)
            os.symlink(colored, os.path.join(out, f)); n += 1
    # Thunar affiche l'icône « image manquante » (⊘) sous la barre latérale quand aucune image n'est sélectionnée :
    # une version transparente la rend invisible sans couper l'aperçu (16/12/2026).
    os.makedirs(NEW + "/16x16/actions", exist_ok=True)
    open(NEW + "/16x16/actions/image-missing.svg", "w", encoding="utf-8").write(
        '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"/>\n')
    open(NEW + "/.color", "w").write(want + "\n")
    os.system("gtk-update-icon-cache -q -f %s >/dev/null 2>&1" % NEW)
    if os.path.isdir(DST): os.rename(DST, OLD)
    os.rename(NEW, DST)
    shutil.rmtree(OLD, ignore_errors=True)
    print("island-folders : %d icônes, couleur %s" % (n, color))
    # Les applis GTK déjà ouvertes (Thunar…) gardent leurs icônes en mémoire : un aller-retour du thème les force à tout relire.
    cur = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "icon-theme"], capture_output=True, text=True).stdout.strip().strip("'")
    if cur == "Papirus-Island":
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", "Papirus-Dark"])
        time.sleep(0.4)
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", "Papirus-Island"])
    return 0
sys.exit(main())
