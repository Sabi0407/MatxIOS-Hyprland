#!/usr/bin/env python3
"""hypr-look-set.py — apparence et animations des fenêtres dans
~/.config/hypr/configs/look.lua (page Fenêtres de la fenêtre Réglages).

    hypr-look-set.py get                → JSON de tous les réglages
    hypr-look-set.py set CLÉ VALEUR     → change une valeur, recharge Hyprland
    hypr-look-set.py save-defaults      → les réglages actuels deviennent « par défaut »
    hypr-look-set.py reset [forme|animations]  → remet les réglages par défaut

Clés « forme » : gaps_in, gaps_out, border_size, rounding, blur_passes,
blur_size (entiers), blur (true/false).
Clés « transparence » : active_opacity, inactive_opacity, dim_strength (0-1),
dim_inactive, blur_xray (true/false), blur_noise, blur_contrast,
blur_brightness, blur_vibrancy (nombres), et dans windowrules.lua les
opacités « active inactive » des groupes : op_apps (DIM : Thunar, Obsidian,
scratchpads…), op_term (kitty), op_web (navigateurs).
Clés « animations » : animations (true/false), anim_speed (rapide|normal|lent),
anim_curve (doux|rebond|vif|ressort), ws_style (slide|slidefade|fade|slidevert|
slidefadevert), win_in et win_out (zoom|zoomfort|slide|gnomed|fondu),
sp_style (scratchpads : slidefadevert|slidevert|slide|slidefade|fade),
layer_style (menus et couches : fade|leger|zoom|slide).

Chaque valeur est réécrite à sa place. Copie de sauvegarde de look.lua,
hyprctl reload, puis retour arrière si Hyprland signale une erreur.
Défauts : look-defaults.json, à côté de ce script.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from backup_rotate import rotate

HOME = os.path.expanduser("~")
FILE = os.path.join(HOME, ".config/hypr/configs/look.lua")
BACKUPS = os.path.join(HOME, ".local/state/backups")
DEFAULTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "look-defaults.json")

SHAPE = ["gaps_in", "gaps_out", "border_size", "rounding", "blur", "blur_passes", "blur_size"]
GLASS = ["active_opacity", "inactive_opacity", "dim_inactive", "dim_strength", "blur_xray",
         "blur_noise", "blur_contrast", "blur_brightness", "blur_vibrancy", "op_apps", "op_term", "op_web"]
RULES = os.path.join(HOME, ".config/hypr/configs/windowrules.lua")
RULE_CONST = {"op_apps": "DIM", "op_term": "TERM", "op_web": "WEB"}
# Valeurs d'Hyprland quand la ligne n'existe pas encore dans le bloc blur.
BLUR_EXTRA = {"blur_noise": ("noise", 0.0117), "blur_contrast": ("contrast", 0.8916),
              "blur_brightness": ("brightness", 0.8172), "blur_vibrancy": ("vibrancy", 0.1696)}
BOOLS = ("blur", "animations", "dim_inactive", "blur_xray")
FLOATS = ("active_opacity", "inactive_opacity", "dim_strength", "blur_noise", "blur_contrast",
          "blur_brightness", "blur_vibrancy")
ANIMS = ["animations", "anim_speed", "anim_curve", "ws_style", "win_in", "win_out", "sp_style", "layer_style"]

# Durées et courbes « normales » de chaque animation (dixièmes de seconde).
NORMAL = {"windows": 3, "windowsIn": 2.4, "windowsOut": 1.8, "windowsMove": 3,
          "workspaces": 3.2, "workspacesIn": 3.2, "workspacesOut": 3.2,
          "specialWorkspaceIn": 2.6, "specialWorkspaceOut": 2.2, "border": 2.5,
          "fade": 2.4, "fadeIn": 2.4, "fadeOut": 1.8, "fadeDim": 2.4,
          "layers": 2.4, "layersIn": 2.4, "layersOut": 1.8}
SPEEDS = {"rapide": 0.6, "normal": 1.0, "lent": 1.5}
# Courbe des mouvements visibles ; « doux » = courbes d'origine de chaque animation.
DOUX = {"windows": "smooth_step", "windowsIn": "ease_out_quint", "windowsMove": "smooth_step", "workspaces": "ease_out_quint",
        "workspacesIn": "ease_out_quint", "workspacesOut": "ease_out_quint", "specialWorkspaceIn": "ease_out_quint"}
CURVES = {"rebond": "over_shoot", "vif": "smooth_out"}
WS = {"slide": "slide", "slidefade": "slidefade 12%", "fadefort": "slidefade 30%", "fade": "fade",
      "slidevert": "slidevert", "slidefadevert": "slidefadevert 12%", "vertfort": "slidefadevert 30%"}
# Scratchpads (workspaces spéciaux) : entrée et sortie gardent le même style.
SP = {"slidefadevert": "slidefadevert 12%", "slidevert": "slidevert", "slide": "slide",
      "slidefade": "slidefade 12%", "fade": "fade"}
# Fenêtres : zoom plus ou moins marqué, fondu pur, glissés par côté, génie.
WIN_IN = {"zoom": "popin 92%", "leger": "popin 97%", "zoomfort": "popin 60%", "fondu": "popin 100%",
          "slide": "slide", "haut": "slide top", "bas": "slide bottom", "gauche": "slide left",
          "droite": "slide right", "gnomed": "gnomed"}
WIN_OUT = {"zoom": "popin 94%", "leger": "popin 97%", "zoomfort": "popin 60%", "fondu": "popin 100%",
           "slide": "slide", "haut": "slide top", "bas": "slide bottom", "gauche": "slide left",
           "droite": "slide right", "gnomed": "gnomed"}
# Menus, lanceurs, notifications du système (couches « layers ») : entrée et sortie identiques.
LAYER = {"fade": "fade", "leger": "popin 94%", "zoom": "popin 80%", "slide": "slide"}
ANIM = re.compile(r'hl\.animation\(\{\s*leaf\s*=\s*"(\w+)",[^\n]*\}\)')


# ── Forme ────────────────────────────────────────────────────────────────
def blur_block(text):
    m = re.search(r"\n\s*blur\s*=\s*\{.*?\n\s*\},", text, re.S)
    return (m.start(), m.end()) if m else None


def spans(text):
    """Clés « forme » + animations on/off : (début, fin) de la valeur."""
    out = {}
    for key, pat in (("gaps_in", r"\bgaps_in\s*=\s*(\d+)"), ("gaps_out", r"\bgaps_out\s*=\s*(\d+)"),
                     ("border_size", r"\bborder_size\s*=\s*(\d+)"), ("rounding", r"\brounding\s*=\s*(\d+)")):
        m = re.search(pat, text)
        if m:
            out[key] = m.span(1)
    b = blur_block(text)
    if b:
        seg = text[b[0]:b[1]]
        for key, pat in (("blur", r"\benabled\s*=\s*(true|false)"), ("blur_passes", r"\bpasses\s*=\s*(\d+)"),
                         ("blur_size", r"\bsize\s*=\s*(\d+)")):
            m = re.search(pat, seg)
            if m:
                out[key] = (b[0] + m.start(1), b[0] + m.end(1))
    m = re.search(r"animations\s*=\s*\{\s*enabled\s*=\s*(true|false)", text)
    if m:
        out["animations"] = m.span(1)
    for key, pat in (("active_opacity", r"\bactive_opacity\s*=\s*([\d.]+)"),
                     ("inactive_opacity", r"\binactive_opacity\s*=\s*([\d.]+)"),
                     ("dim_inactive", r"\bdim_inactive\s*=\s*(true|false)"),
                     ("dim_strength", r"\bdim_strength\s*=\s*([\d.]+)")):
        m = re.search(pat, text)
        if m:
            out[key] = m.span(1)
    if b:
        seg = text[b[0]:b[1]]
        m = re.search(r"\bxray\s*=\s*(true|false)", seg)
        if m:
            out["blur_xray"] = (b[0] + m.start(1), b[0] + m.end(1))
        for key, (name, _) in BLUR_EXTRA.items():
            m = re.search(r"\b" + name + r"\s*=\s*([\d.]+)", seg)
            if m:
                out[key] = (b[0] + m.start(1), b[0] + m.end(1))
    return out


def rule_consts(text):
    """op_* → (début, fin, "a b") dans windowrules.lua."""
    out = {}
    for key, name in RULE_CONST.items():
        m = re.search(r'^local\s+' + name + r'\s*=\s*"([\d.]+ [\d.]+)"', text, re.M)
        if m:
            out[key] = (m.start(1), m.end(1), m.group(1))
    return out


def value(raw):
    if raw in ("true", "false"):
        return raw == "true"
    return float(raw) if "." in raw else int(raw)


# ── Animations ───────────────────────────────────────────────────────────
def anims(text):
    return {m.group(1): (m.start(), m.end(), m.group(0)) for m in ANIM.finditer(text)}


def fmt(x):
    return str(int(x)) if float(x).is_integer() else ("%.2f" % x).rstrip("0").rstrip(".")


def field(line, name):
    m = re.search(name + r'\s*=\s*"?([^",}]*)"?', line)
    return m.group(1).strip() if m else None


def key_of(table, style):
    return next((k for k, v in table.items() if v == style), style.split()[0] if style else "")


def anim_state(text):
    a = anims(text)
    out = {}
    if "windows" in a:
        sp = field(a["windows"][2], "speed")
        if sp:
            r = float(sp) / NORMAL["windows"]
            out["anim_speed"] = min(SPEEDS, key=lambda k: abs(SPEEDS[k] - r))
    if "windowsIn" in a:
        out["win_in"] = key_of(WIN_IN, field(a["windowsIn"][2], "style"))
        bz = field(a["windowsIn"][2], "bezier")
        if field(a["windowsIn"][2], "spring"):
            out["anim_curve"] = "ressort"
        else:
            out["anim_curve"] = next((k for k, v in CURVES.items() if v == bz), "doux")
    if "windowsOut" in a:
        out["win_out"] = key_of(WIN_OUT, field(a["windowsOut"][2], "style"))
    if "workspaces" in a:
        out["ws_style"] = key_of(WS, field(a["workspaces"][2], "style"))
    if "specialWorkspaceIn" in a:
        out["sp_style"] = key_of(SP, field(a["specialWorkspaceIn"][2], "style"))
    if "layersIn" in a:
        out["layer_style"] = key_of(LAYER, field(a["layersIn"][2], "style"))
    return out


def sub_field(line, name, val, quoted):
    rep = (name + ' = "' + val + '"') if quoted else (name + " = " + val)
    return re.sub(name + r'\s*=\s*("[^"]*"|[\d.]+)', lambda m: rep, line, count=1)


def anim_edits(text, key, raw):
    """{leaf: nouvelle ligne}, ou None si la valeur est invalide."""
    a = anims(text)
    ed = {}
    if key == "anim_speed":
        if raw not in SPEEDS:
            return None
        for leaf, base in NORMAL.items():
            if leaf in a:
                ed[leaf] = sub_field(a[leaf][2], "speed", fmt(base * SPEEDS[raw]), False)
    elif key == "anim_curve":
        if raw not in ("doux", "ressort") + tuple(CURVES):
            return None
        for leaf, orig in DOUX.items():
            if leaf in a:
                new = 'spring = "ressort"' if raw == "ressort" else 'bezier = "%s"' % (orig if raw == "doux" else CURVES[raw])
                ed[leaf] = re.sub(r'\b(bezier|spring)\s*=\s*"[^"]*"', lambda m: new, a[leaf][2], count=1)
    elif key == "ws_style":
        if raw not in WS:
            return None
        for leaf in ("workspaces", "workspacesIn", "workspacesOut"):
            if leaf in a:
                ed[leaf] = sub_field(a[leaf][2], "style", WS[raw], True)
    elif key == "sp_style":
        if raw not in SP:
            return None
        for leaf in ("specialWorkspaceIn", "specialWorkspaceOut"):
            if leaf in a:
                ed[leaf] = sub_field(a[leaf][2], "style", SP[raw], True)
    elif key == "layer_style":
        if raw not in LAYER:
            return None
        for leaf in ("layersIn", "layersOut"):
            if leaf in a:
                ed[leaf] = sub_field(a[leaf][2], "style", LAYER[raw], True)
    elif key in ("win_in", "win_out"):
        table, leaf = (WIN_IN, "windowsIn") if key == "win_in" else (WIN_OUT, "windowsOut")
        if raw not in table:
            return None
        if leaf in a:
            ed[leaf] = sub_field(a[leaf][2], "style", table[raw], True)
    return ed


def apply_one(text, key, raw):
    """Texte modifié, ou lève ValueError."""
    raw = str(raw).strip().lower()
    if key in ("blur", "animations"):
        if raw not in ("true", "false"):
            raise ValueError("true ou false attendu pour " + key)
    if key in ANIMS and key != "animations":
        ed = anim_edits(text, key, raw)
        if ed is None:
            raise ValueError("valeur inconnue pour " + key)
        a = anims(text)
        for leaf in sorted(ed, key=lambda l: a[l][0], reverse=True):
            s0, e0, _ = a[leaf]
            text = text[:s0] + ed[leaf] + text[e0:]
        return text
    if key in BOOLS and raw not in ("true", "false"):
        raise ValueError("true ou false attendu pour " + key)
    sp = spans(text)
    if key in BLUR_EXTRA and key not in sp:
        # Ligne absente : on l'ajoute dans le bloc blur, avant ignore_opacity.
        name = BLUR_EXTRA[key][0]
        m = re.search(r"\n(\s*)ignore_opacity", text)
        if not m:
            raise ValueError("bloc blur introuvable")
        text = text[:m.start()] + "\n" + m.group(1) + (name + " ").ljust(18) + "= " + raw + "," + text[m.start():]
        return text
    if key not in sp:
        raise ValueError("clé inconnue : " + key)
    if key in FLOATS:
        try:
            f = float(raw)
        except ValueError:
            raise ValueError("nombre attendu pour " + key)
        if not 0 <= f <= 2:
            raise ValueError("valeur hors limites pour " + key)
        raw = ("%.4f" % f).rstrip("0").rstrip(".") if "." in ("%.4f" % f) else str(f)
        if "." not in raw:
            raw += ".0"
    elif key not in BOOLS and (not raw.isdigit() or int(raw) > 60):
        raise ValueError("entier de 0 à 60 attendu pour " + key)
    a, b = sp[key]
    return text[:a] + raw + text[b:]


def rules_set(key, raw):
    """Opacité « active inactive » d'un groupe dans windowrules.lua."""
    m = re.fullmatch(r"([\d.]+)\s+([\d.]+)", raw.strip())
    if not m or not all(0.1 <= float(x) <= 1 for x in m.groups()):
        raise ValueError("deux nombres entre 0.1 et 1 attendus (active inactive)")
    with open(RULES) as f:
        text = f.read()
    rc = rule_consts(text)
    if key not in rc:
        raise ValueError("constante introuvable dans windowrules.lua : " + RULE_CONST[key])
    a, b, _ = rc[key]
    return text[:a] + m.group(1) + " " + m.group(2) + text[b:]


def current(text):
    out = {k: value(text[a:b]) for k, (a, b) in spans(text).items()}
    for key, (_, dflt) in BLUR_EXTRA.items():
        out.setdefault(key, dflt)
    out.update(anim_state(text))
    try:
        with open(RULES) as f:
            out.update({k: v[2] for k, v in rule_consts(f.read()).items()})
    except OSError:
        pass
    return out


def write_reload(new, target=None):
    target = target or FILE
    os.makedirs(BACKUPS, exist_ok=True)
    backup = os.path.join(BACKUPS, f"{os.path.basename(target)}.{int(time.time())}")
    shutil.copy2(target, backup)
    rotate(BACKUPS, os.path.basename(target))
    with open(target, "w") as f:
        f.write(new)
    subprocess.run(["hyprctl", "reload"], capture_output=True)
    time.sleep(0.8)
    err = subprocess.run(["hyprctl", "configerrors"], capture_output=True, text=True).stdout.strip()
    if err:
        shutil.copy2(backup, target)
        subprocess.run(["hyprctl", "reload"], capture_output=True)
        print("ERREUR: Hyprland a refusé, valeur précédente remise : " + err.splitlines()[0])
        sys.exit(3)
    print("OK")


def main():
    with open(FILE) as f:
        text = f.read()
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "get":
        out = current(text)
        out["has_defaults"] = os.path.exists(DEFAULTS)
        print(json.dumps(out))
    elif cmd == "save-defaults":
        with open(DEFAULTS, "w") as f:
            json.dump(current(text), f, indent=2)
        print("OK")
    elif cmd == "reset":
        if not os.path.exists(DEFAULTS):
            print("ERREUR: aucun réglage par défaut enregistré")
            sys.exit(1)
        with open(DEFAULTS) as f:
            d = json.load(f)
        part = sys.argv[2] if len(sys.argv) > 2 else ""
        keys = SHAPE if part == "forme" else ANIMS if part == "animations" \
            else GLASS if part == "transparence" else SHAPE + ANIMS + GLASS
        try:
            for k in keys:
                if k in d and k not in RULE_CONST:
                    text = apply_one(text, k, str(d[k]).lower())
            rtext = None
            if any(k in d for k in RULE_CONST if k in keys):
                with open(RULES) as f:
                    rtext = f.read()
                for k in RULE_CONST:
                    if k in keys and k in d:
                        rc = rule_consts(rtext)
                        a, b, _ = rc[k]
                        rtext = rtext[:a] + d[k] + rtext[b:]
        except ValueError as e:
            print("ERREUR: " + str(e))
            sys.exit(1)
        if rtext is not None:
            os.makedirs(BACKUPS, exist_ok=True)
            shutil.copy2(RULES, os.path.join(BACKUPS, f"windowrules.lua.{int(time.time())}"))
            rotate(BACKUPS, "windowrules.lua")
            with open(RULES, "w") as f:
                f.write(rtext)
        write_reload(text)
    elif cmd == "set" and len(sys.argv) == 4 and sys.argv[2] in RULE_CONST:
        try:
            write_reload(rules_set(sys.argv[2], sys.argv[3]), RULES)
        except ValueError as e:
            print("ERREUR: " + str(e))
            sys.exit(1)
    elif cmd == "reset-keys" and len(sys.argv) > 2:
        # reset-keys clé… : remet seulement ces clés à leur valeur par défaut.
        if not os.path.exists(DEFAULTS):
            print("ERREUR: aucun réglage par défaut enregistré")
            sys.exit(1)
        with open(DEFAULTS) as f:
            d = json.load(f)
        try:
            for k in sys.argv[2:]:
                if k in d and k not in RULE_CONST:
                    text = apply_one(text, k, str(d[k]).lower())
        except ValueError as e:
            print("ERREUR: " + str(e))
            sys.exit(1)
        write_reload(text)
    elif cmd == "set-many" and len(sys.argv) > 2:
        # set-many clé=valeur… : une seule écriture, un seul rechargement (profils).
        try:
            for kv in sys.argv[2:]:
                k, v = kv.split("=", 1)
                if k in RULE_CONST:
                    raise ValueError("set-many ne gère pas " + k)
                text = apply_one(text, k, v)
        except ValueError as e:
            print("ERREUR: " + str(e))
            sys.exit(1)
        write_reload(text)
    elif cmd == "set" and len(sys.argv) == 4:
        try:
            write_reload(apply_one(text, sys.argv[2], sys.argv[3]))
        except ValueError as e:
            print("ERREUR: " + str(e))
            sys.exit(1)
    else:
        print("usage : hypr-look-set.py get | set CLÉ VALEUR | set-many CLÉ=VALEUR… | reset-keys CLÉ… | save-defaults | reset [forme|animations|transparence]")
        sys.exit(1)


if __name__ == "__main__":
    main()
