#!/usr/bin/env python3
"""island-surface.py — couleur de fond de l'île pour les applis externes (kitty, Thunar) : même teinte que les
surfaces de l'île, pour que tout soit harmonisé.
  Material : surface unie (Ui.surface = Theme.cardTop : conteneur élevé teinté par l'accent matugen, ou quasi noir avec « Noir profond »), opacité 1.
  Glass + verre liquide : base de Ui.winFill (surface teintée 5 % d'accent) et même opacité que le terminal et les fenêtres de l'île
                          (Ui.appAlpha) : 0,72, relevée par le curseur d'opacité de l'île (0,72 + 0,8 × (opacité − 0,45)) ou par le seuil de lisibilité.
  Glass sans verre liquide : surface teintée, opacité 0,95.
Lisibilité (12/12/2026) : en verre liquide l'opacité ne descend jamais sous `need_alpha(K)`, K = luminosité « haute » du fond d'écran
(90e centile après flou, ce que le flou du compositeur met derrière une fenêtre — `xray` : jamais les fenêtres dessous). La table vient
de mesures sur un écran virtuel : texte secondaire (#a28c82 sur fond sombre) ≥ 3:1, texte principal ≥ 7:1, devant un fond gris uni.
Sortie : « #rrggbb alpha need » (alpha et need à 2 décimales ; need = opacité minimale de lisibilité, servie à kitty)."""
import json, os, sys

home = os.path.expanduser("~")
flags = {}
try:
    flags = json.load(open(os.environ.get("XDG_STATE_HOME", home + "/.local/state") + "/dynamique-island/flags.json"))
except Exception:
    pass
try:
    col = json.load(open(home + "/.cache/dynamique-island/colors.json"))
except Exception:
    col = {}

def rgb(h, d):
    h = (col.get(h) or d).lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]

def mix(a, b, t):
    return [round(a[i] * (1 - t) + b[i] * t) for i in range(3)]

def wall_k():
    """Luminosité haute (0..1) du fond d'écran actuel : 90e centile de la luminance après flou. 0,5 si illisible (vidéo, fichier absent)."""
    try:
        from PIL import Image, ImageFilter
        st = os.environ.get("XDG_STATE_HOME", home + "/.local/state")
        path = open(st + "/dynamique-island-wallpaper").read().strip()
        im = Image.open(path)
        im.draft("RGB", (192, 108))
        g = im.convert("L").resize((96, 54), Image.BOX).filter(ImageFilter.GaussianBlur(2))
        d = sorted(g.tobytes())
        return d[int(len(d) * 0.9)] / 255.0
    except Exception:
        return 0.5

# (K, opacité minimale) : marge de 4 points incluse (vibrance et luminosité du flou ne sont pas strictement neutres).
NEED = [(0.0, 0.34), (0.25, 0.37), (0.5, 0.62), (0.75, 0.73), (1.0, 0.86)]
def need_alpha(k):
    k = max(0.0, min(1.0, k))
    for (k0, a0), (k1, a1) in zip(NEED, NEED[1:]):
        if k <= k1:
            return a0 + (a1 - a0) * (k - k0) / (k1 - k0)
    return NEED[-1][1]

primary = rgb("primary", "#a9c7ff")
style = flags.get("uiStyle", "material")
glass = flags.get("glassEffect", True)
if style == "material":
    tinted = flags.get("tintSurfaces", True) and flags.get("islandMatugen", True)
    if flags.get("deepBlack", True):
        # « Noir profond » : Theme.cardTop = tintOf("#050505", 0.03) (surfaces quasi noires, à peine teintées).
        base = [5, 5, 5]
        if tinted:
            base = mix(base, primary, min(0.6, 0.03 * flags.get("tintAmount", 100) / 100))
    else:
        base = rgb("surface_container_high", "#1d1f24")
        if tinted:
            base = mix(base, primary, min(0.6, 0.16 * flags.get("tintAmount", 100) / 100))
    alpha = 1.0
elif glass:
    base = mix(rgb("surface", "#0a0a0a"), primary, 0.05)
    # Réglage de l'utilisateur (curseur d'opacité), mais jamais sous le seuil de lisibilité du fond d'écran.
    # Même valeur que le terminal (kitty : 0,72, relevée au seuil), Thunar et les fenêtres de l'île (Ui.appAlpha).
    alpha = min(0.95, max(0.72, need_alpha(wall_k()), 0.72 + 0.8 * (flags.get("pillOpacity", 0.45) - 0.45)))
else:
    base = rgb("surface_container_low", "#101010")
    if flags.get("tintSurfaces", True) and flags.get("islandMatugen", True):
        base = mix(base, primary, min(0.6, 0.12 * flags.get("tintAmount", 100) / 100))
    alpha = 0.95
print("#%02x%02x%02x %.2f %.2f" % (base[0], base[1], base[2], alpha, need_alpha(wall_k())))
