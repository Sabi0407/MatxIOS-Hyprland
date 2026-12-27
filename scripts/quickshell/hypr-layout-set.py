#!/usr/bin/env python3
"""hypr-layout-set.py — disposition, bureaux et terminal avalé (onglets
« Disposition » et « Bureaux » de Réglages › Fenêtres).

    hypr-layout-set.py get              → JSON de tous les réglages
    hypr-layout-set.py set CLÉ VALEUR   → change une valeur, recharge Hyprland
    hypr-layout-set.py rules-set JSON   → remplace la liste « appli → bureau »

Disposition (réécrite à sa place dans configs/look.lua) :
  layout          lua:grille (cases égales, configs/dispositions.lua) | dwindle | master
  force_split     0 (suit la souris) | 1 (gauche / haut) | 2 (droite / bas)
  preserve_split  true | false
  smart_split     true | false
  master_new      master | slave        (nouvelle fenêtre en principale ou à côté)
  master_orient   left | right | top | bottom | center
  mfact           0.30 – 0.80           (taille de la fenêtre principale)

Forme (look.lua, réécrite à sa place) : rounding_power, resize_on_border,
  border_part_of_window, smart_resizing, glow / glow_range / glow_power,
  shadow / shadow_range / shadow_power.

Comportement (configs/comportement.json → configs/comportement.lua, généré) :
  back_and_forth  true | false   (rappuyer sur le bureau actuel = revenir au précédent)
  swallow         true | false   (le terminal disparaît quand il lance mpv, zathura…)
  rules           [{match: "class"|"title", pattern, workspace, silent}]
  float-set JSON  remplace la liste « toujours flottantes » [{pattern}]
  + snap, smart_gaps, focus_on_activate, curseur, groupes, shader… (voir EXTRA)

Copie de sauvegarde, hyprctl reload, puis retour arrière si Hyprland
signale une erreur.
"""
import json, os, re, shutil, subprocess, sys, time
from backup_rotate import rotate

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/hypr/configs")
LOOK = os.path.join(CONF, "look.lua")
STATE = os.path.join(CONF, "comportement.json")
LUA = os.path.join(CONF, "comportement.lua")
BACKUPS = os.path.join(HOME, ".local/state/backups")

LAYOUT = {
    "layout": (r'\blayout\s*=\s*"([\w:]+)"', "str", ("lua:grille", "dwindle", "master")),
    "force_split": (r"\bforce_split\s*=\s*(\d)", "int", ("0", "1", "2")),
    "preserve_split": (r"\bpreserve_split\s*=\s*(true|false)", "bool", None),
    "smart_split": (r"\bsmart_split\s*=\s*(true|false)", "bool", None),
    "master_new": (r'\bnew_status\s*=\s*"(\w+)"', "str", ("master", "slave")),
    "master_orient": (r'\borientation\s*=\s*"(\w+)"', "str", ("left", "right", "top", "bottom", "center")),
    "mfact": (r"\bmfact\s*=\s*([\d.]+)", "float", None),
    "rounding_power": (r"\brounding_power\s*=\s*([\d.]+)", "float", None),
    "resize_on_border": (r"\bresize_on_border\s*=\s*(true|false)", "bool", None),
    "border_part_of_window": (r"\bborder_part_of_window\s*=\s*(true|false)", "bool", None),
    "smart_resizing": (r"\bsmart_resizing\s*=\s*(true|false)", "bool", None),
}
LIMITS = {"mfact": (0.3, 0.8), "rounding_power": (2.0, 4.0)}

# Réglages dans un sous-bloc de look.lua : clé → (bloc, champ, type, min, max)
SCOPED = {
    "glow": ("glow", "enabled", "bool", 0, 1),
    "glow_range": ("glow", "range", "int", 1, 40),
    "glow_power": ("glow", "render_power", "int", 1, 4),
    "shadow": ("shadow", "enabled", "bool", 0, 1),
    "shadow_range": ("shadow", "range", "int", 1, 60),
    "shadow_power": ("shadow", "render_power", "int", 1, 4),
}

# Réglages « comportement » (comportement.json → comportement.lua) : clé → (type, min, max)
EXTRA = {
    "snap": ("bool",), "snap_window_gap": ("int", 1, 40), "snap_monitor_gap": ("int", 1, 40),
    "grab_area": ("int", 0, 40), "gaps_workspaces": ("int", 0, 60), "smart_gaps": ("bool",),
    "focus_on_activate": ("bool",), "fullscreen_takeover": ("int", 0, 2),
    "fullscreen_opacity": ("float", 0.3, 1.0),
    "animate_resize": ("bool",), "animate_drag": ("bool",),
    "cursor_hide_typing": ("bool",), "cursor_timeout": ("float", 0, 30), "cursor_no_warps": ("bool",),
    "group_auto": ("bool",), "group_after_current": ("bool",), "group_merge": ("bool",),
    "groupbar": ("bool",), "groupbar_height": ("int", 8, 40), "groupbar_font": ("int", 6, 24),
    "groupbar_gradients": ("bool",),
    "shader": ("choice", ("", "gris", "sepia", "chaud")),
}
SHADERS = os.path.join(HOME, ".config/hypr/shaders")

DEFAULT_STATE = {
    "back_and_forth": False,
    "swallow": False,
    "rules": [],
    "float_rules": [],
    "snap": False, "snap_window_gap": 10, "snap_monitor_gap": 10,
    "grab_area": 15, "gaps_workspaces": 0, "smart_gaps": False,
    "focus_on_activate": False, "fullscreen_takeover": 2, "fullscreen_opacity": 1.0,
    "animate_resize": False, "animate_drag": False,
    "cursor_hide_typing": False, "cursor_timeout": 0.0, "cursor_no_warps": False,
    "group_auto": True, "group_after_current": True, "group_merge": True,
    "groupbar": True, "groupbar_height": 14, "groupbar_font": 8, "groupbar_gradients": False,
    "shader": "",
}


def read(p):
    with open(p) as f:
        return f.read()


def write(p, text):
    with open(p, "w") as f:
        f.write(text)


def backup(p):
    if not os.path.exists(p):
        return None
    os.makedirs(BACKUPS, exist_ok=True)
    dst = os.path.join(BACKUPS, os.path.basename(p) + "." + time.strftime("%Y%m%d-%H%M%S"))
    rotate(BACKUPS, os.path.basename(p), keep=19)
    shutil.copy2(p, dst)
    return dst


def load_state():
    try:
        st = json.loads(read(STATE))
    except Exception:
        st = {}
    out = dict(DEFAULT_STATE)
    for k, v in st.items():
        d = DEFAULT_STATE.get(k)
        if d is None:
            continue
        if isinstance(d, float) and isinstance(v, (int, float)) and not isinstance(v, bool):
            out[k] = float(v)
        elif type(v) is type(d):
            out[k] = v
    return out


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def render(st):
    b = lambda k: "true" if st[k] else "false"
    lines = [
        "-- GÉNÉRÉ par la fenêtre Réglages (Fenêtres › Bureaux / Disposition / Comportement) via",
        "-- Scripts/quickshell/hypr-layout-set.py. Ne pas éditer à la main : la",
        "-- source est comportement.json, ce fichier est réécrit à chaque changement.",
        "",
        "hl.config({",
        "    binds = { workspace_back_and_forth = %s }," % b("back_and_forth"),
        "    general = {",
        "        snap = { enabled = %s, window_gap = %d, monitor_gap = %d }," % (b("snap"), st["snap_window_gap"], st["snap_monitor_gap"]),
        "        extend_border_grab_area = %d," % st["grab_area"],
        "        gaps_workspaces = %d," % st["gaps_workspaces"],
        "    },",
        "    misc = {",
        "        enable_swallow = %s," % b("swallow"),
        '        swallow_regex = "^(kitty)$",',
        '        swallow_exception_regex = "^(wev|.*[Nn]vim.*)$",',
        "        focus_on_activate = %s," % b("focus_on_activate"),
        "        on_focus_under_fullscreen = %d," % st["fullscreen_takeover"],
        "        animate_manual_resizes = %s," % b("animate_resize"),
        "        animate_mouse_windowdragging = %s," % b("animate_drag"),
        "    },",
        "    decoration = {",
        "        fullscreen_opacity = %s," % ("%.2f" % st["fullscreen_opacity"]),
    ]
    if st["shader"] in ("gris", "sepia", "chaud"):
        lines.append("        screen_shader = %s," % lua_str(os.path.join(SHADERS, st["shader"] + ".frag")))
    lines += [
        "    },",
        "    cursor = {",
        "        hide_on_key_press = %s," % b("cursor_hide_typing"),
        "        inactive_timeout = %s," % ("%.1f" % st["cursor_timeout"]),
        "        no_warps = %s," % b("cursor_no_warps"),
        "    },",
        "    group = {",
        "        auto_group = %s," % b("group_auto"),
        "        insert_after_current = %s," % b("group_after_current"),
        "        merge_groups_on_drag = %s," % b("group_merge"),
        "        groupbar = { enabled = %s, height = %d, font_size = %d, gradients = %s }," % (
            b("groupbar"), st["groupbar_height"], st["groupbar_font"], b("groupbar_gradients")),
        "    },",
        "})",
        "",
    ]
    if st["smart_gaps"]:
        lines += [
            "-- Une seule fenêtre : ni espace, ni bordure, ni arrondi",
            'hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })',
            'hl.window_rule({ name = "no-gaps-wtv1", match = { float = false, workspace = "w[tv1]" }, border_size = 0, rounding = 0 })',
            "",
        ]
    lines.append("-- Toujours flottantes")
    for r in st["float_rules"]:
        pat = str(r.get("pattern", "")).strip()
        if pat:
            lines.append("hl.window_rule({ match = { class = %s }, float = true, center = true })" % lua_str(pat))
    lines += ["", "-- Appli → bureau"]
    for r in st["rules"]:
        pat = r.get("pattern", "").strip()
        ws = str(r.get("workspace", "")).strip()
        if not pat or not ws:
            continue
        kind = "title" if r.get("match") == "title" else "class"
        target = ws + (" silent" if r.get("silent", True) else "")
        lines.append("hl.window_rule({ match = { %s = %s }, workspace = %s })" % (kind, lua_str(pat), lua_str(target)))
    return "\n".join(lines) + "\n"


def reload_ok():
    subprocess.run(["hyprctl", "reload"], capture_output=True)
    time.sleep(0.4)
    out = subprocess.run(["hyprctl", "configerrors"], capture_output=True, text=True).stdout.strip()
    return out in ("", "no errors")


def block_span(text, name):
    """(début, fin) du contenu entre accolades de « name = { … } », ou None."""
    m = re.search(r"\b" + name + r"\s*=\s*\{", text)
    if not m:
        return None
    depth, i = 1, m.end()
    while i < len(text) and depth:
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        i += 1
    return (m.end(), i - 1) if depth == 0 else None


def scoped_match(text, key):
    block, field, kind, _, _ = SCOPED[key]
    sp = block_span(text, block)
    if not sp:
        return None
    pat = r"\b" + field + r"\s*=\s*(true|false|[\d.]+)"
    m = re.search(pat, text[sp[0]:sp[1]])
    return (sp[0] + m.start(1), sp[0] + m.end(1)) if m else None


def get():
    text = read(LOOK)
    out = {}
    for key, (_, _, kind, _, _) in SCOPED.items():
        sp = scoped_match(text, key)
        if sp:
            raw = text[sp[0]:sp[1]]
            out[key] = raw == "true" if kind == "bool" else int(float(raw))
    for key, (pat, kind, _) in LAYOUT.items():
        m = re.search(pat, text)
        if not m:
            continue
        raw = m.group(1)
        out[key] = raw == "true" if kind == "bool" else (float(raw) if kind == "float" else (int(raw) if kind == "int" else raw))
    out.update(load_state())
    print(json.dumps(out, ensure_ascii=False))


def apply(look_text=None, state=None):
    """Écrit les fichiers, recharge, revient en arrière en cas d'erreur."""
    saved = {}
    if look_text is not None:
        saved[LOOK] = read(LOOK)
        backup(LOOK)
        write(LOOK, look_text)
    if state is not None:
        saved[LUA] = read(LUA) if os.path.exists(LUA) else None
        saved[STATE] = read(STATE) if os.path.exists(STATE) else None
        write(STATE, json.dumps(state, indent=2, ensure_ascii=False) + "\n")
        write(LUA, render(state))
    if reload_ok():
        return True
    for p, old in saved.items():
        if old is None:
            os.remove(p)
        else:
            write(p, old)
    reload_ok()
    print("erreur : Hyprland a refusé la valeur, rien n'a changé", file=sys.stderr)
    return False


def set_value(key, raw):
    if key in SCOPED:
        _, _, kind, lo, hi = SCOPED[key]
        if kind == "bool":
            if raw not in ("true", "false"):
                sys.exit("valeur attendue : true | false")
        elif not raw.lstrip("-").isdigit() or not lo <= int(raw) <= hi:
            sys.exit("entier de %d à %d attendu" % (lo, hi))
        text = read(LOOK)
        sp = scoped_match(text, key)
        if not sp:
            sys.exit("réglage introuvable dans look.lua : " + key)
        return apply(look_text=text[:sp[0]] + raw + text[sp[1]:])
    if key in LAYOUT:
        pat, kind, allowed = LAYOUT[key]
        if kind == "bool":
            if raw not in ("true", "false"):
                sys.exit("valeur attendue : true | false")
        elif kind == "float":
            lo, hi = LIMITS.get(key, (0.3, 0.8))
            v = max(lo, min(hi, float(raw)))
            raw = ("%.2f" % v).rstrip("0").rstrip(".")
        elif allowed and raw not in allowed:
            sys.exit("valeur attendue : " + " | ".join(allowed))
        text = read(LOOK)
        m = re.search(pat, text)
        if not m:
            sys.exit("réglage introuvable dans look.lua : " + key)
        return apply(look_text=text[:m.start(1)] + raw + text[m.end(1):])
    if key in ("back_and_forth", "swallow"):
        if raw not in ("true", "false"):
            sys.exit("valeur attendue : true | false")
        st = load_state()
        st[key] = raw == "true"
        return apply(state=st)
    if key in EXTRA:
        spec = EXTRA[key]
        st = load_state()
        if spec[0] == "bool":
            if raw not in ("true", "false"):
                sys.exit("valeur attendue : true | false")
            st[key] = raw == "true"
        elif spec[0] == "choice":
            if raw not in spec[1]:
                sys.exit("valeur attendue : " + " | ".join(x or "(aucun)" for x in spec[1]))
            st[key] = raw
        else:
            try:
                v = float(raw)
            except ValueError:
                sys.exit("nombre attendu")
            v = max(spec[1], min(spec[2], v))
            st[key] = int(round(v)) if spec[0] == "int" else round(v, 2)
        return apply(state=st)
    sys.exit("clé inconnue : " + key)


def main():
    a = sys.argv[1:]
    if a[:1] == ["get"]:
        get()
    elif a[:1] == ["set"] and len(a) == 3:
        sys.exit(0 if set_value(a[1], a[2]) else 1)
    elif a[:1] == ["rules-set"] and len(a) == 2:
        rules = json.loads(a[1])
        if not isinstance(rules, list):
            sys.exit("liste attendue")
        st = load_state()
        st["rules"] = [{"match": "title" if r.get("match") == "title" else "class",
                        "pattern": str(r.get("pattern", "")).strip(),
                        "workspace": str(r.get("workspace", "")).strip(),
                        "silent": bool(r.get("silent", True))} for r in rules]
        sys.exit(0 if apply(state=st) else 1)
    elif a[:1] == ["float-set"] and len(a) == 2:
        rules = json.loads(a[1])
        if not isinstance(rules, list):
            sys.exit("liste attendue")
        st = load_state()
        st["float_rules"] = [{"pattern": str(r.get("pattern", "")).strip()} for r in rules if str(r.get("pattern", "")).strip()]
        sys.exit(0 if apply(state=st) else 1)
    else:
        print(__doc__)
        sys.exit(1)


if __name__ == "__main__":
    main()
