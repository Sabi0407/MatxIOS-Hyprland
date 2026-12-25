#!/usr/bin/env python3
"""Réglages › « Rétablir cette page » : écrit sur stdout, en JSON, { réglage: valeur d'origine } pour tous les réglages
de l'île (Flags) utilisés par les fichiers d'une page de la fenêtre Réglages. Les valeurs d'origine viennent du bloc
JsonAdapter de Singletons/Flags.qml (valeurs littérales seulement). Usage : reglages-reset.py <page> [onglet] | --defaults"""
import json, os, re, sys

ILE = os.path.expanduser("~/.config/quickshell/dynamique-island")
COMP = os.path.join(ILE, "components")
# Seulement les pages dont les réglages sont des réglages de l'île (Flags) : les autres (fenêtres, écrans, verrouillage…)
# écrivent aussi dans Hyprland ou des fichiers système, un « rétablir » partiel y serait trompeur.
SECTIONS = {
    "apparence": ["Apparence", "Fond"],
    "meteo": ["Meteo"],
    "son/son": ["Son"],
    "energie/profil": ["Energie"], "energie/batterie": ["Energie"],
    "reseau/vpn": ["Reseau"],
    "ile/ile": ["Apparence"], "ile/dock": ["Dock"],
    "ile/notifications": ["Notifications"],
    "outils": ["Outils"],
}
# État ou choix lourds : jamais rétablis par ce bouton (le style bascule via son propre interrupteur).
EXCLUDE = re.compile(r"^(dnd|keepAwake|activeMode|recentPages|uiStyle|mainDisplay|nightLightOverride\w*|homepagePin[XY]|settingsDense|"
                     r"obsidianAutoMin|wallpaper\w*|weatherCity|weatherLat|weatherLon)$")

def defaults():
    src = open(os.path.join(ILE, "Singletons", "Flags.qml"), encoding="utf-8").read()
    i = src.index("JsonAdapter")
    out = {}
    for m in re.finditer(r"^\s*property (bool|int|real|string) (\w+): (.+?)\s*(?://.*)?$", src[i:], re.M):
        t, name, val = m.groups()
        try:
            if t == "bool" and val in ("true", "false"): out[name] = (val == "true")
            elif t in ("int", "real"): out[name] = float(val) if t == "real" else int(val)
            elif t == "string" and re.fullmatch(r'"(?:[^"\\]|\\.)*"', val): out[name] = json.loads(val)
        except ValueError:
            pass
    return out

def main():
    # --defaults (22/12/2026) : toutes les valeurs d'origine (hors EXCLUDE), pour le point « modifié » des lignes de Réglages.
    if len(sys.argv) > 1 and sys.argv[1] == "--defaults":
        d = defaults()
        print(json.dumps({k: v for k, v in d.items() if not EXCLUDE.match(k)}, ensure_ascii=False))
        return
    sec = sys.argv[1] if len(sys.argv) > 1 else ""
    tab = sys.argv[2] if len(sys.argv) > 2 else ""
    names = SECTIONS.get(sec + "/" + tab) or SECTIONS.get(sec, [])
    d = defaults()
    keys = set()
    for n in names:
        try:
            txt = open(os.path.join(COMP, "Reglages%s.qml" % n), encoding="utf-8").read()
        except OSError:
            continue
        for m in re.finditer(r"\bFlags\.(\w+)", txt):
            k = m.group(1)
            if k in d and not EXCLUDE.match(k):
                keys.add(k)
    print(json.dumps({"section": sec, "tab": tab, "keys": {k: d[k] for k in sorted(keys)}}, ensure_ascii=False))

main()
