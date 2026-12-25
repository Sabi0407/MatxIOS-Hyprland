#!/usr/bin/env python3
"""lock-options.py — réglages de l'écran de verrouillage Quickshell (page Réglages › Verrouillage).

  lock-options.py get              JSON des valeurs en vigueur (réglage de l'utilisateur, sinon valeur par défaut)
  lock-options.py set CLÉ VALEUR   enregistre un réglage dans ~/.local/state/dynamique-island/hyprlock.json (nom historique du fichier)
  lock-options.py reset            efface tous les réglages

Le fichier est relu par quickshell/lock/LockStyle.qml (disposition, police, secondes, options de l'encoche) et par lock-start.sh (« bg »).
"""
import json
import os
import sys

HOME = os.path.expanduser("~")
STATE = os.environ.get("XDG_STATE_HOME", HOME + "/.local/state") + "/dynamique-island/hyprlock.json"

# Réglages booléens (vrai par défaut sauf OFF_BY_DEFAULT).
BOOLS = ["seconds", "notch_date", "notch_battery", "notch_progress", "notch_tries", "notch_peek", "notch_shine"]
OFF_BY_DEFAULT = ("seconds", "notch_peek")   # « seconds » : secondes de l'horloge (faux par défaut)
# « layout » : disposition (pilule = v2 par défaut, classique = v1, encoche = v3 : l'heure et le mot de passe dans l'île).
# « bg » : fond (capture floutée de chaque écran, ou fond d'écran de l'île).
CHOICES = {"bg": ("screenshot", "wallpaper"), "layout": ("pilule", "classique", "encoche"), "font": ("auto", "sf", "roboto", "inter", "ile")}


def load():
    try:
        with open(STATE) as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except Exception:
        return {}


def save(d):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE, "w") as f:
        json.dump(d, f, indent=2)


def effective():
    """Valeurs en vigueur : réglage utilisateur, sinon défaut."""
    u = load()
    eff = {"bg": "screenshot", "layout": "pilule", "font": "auto"}
    for k in BOOLS:
        eff[k] = k not in OFF_BY_DEFAULT
    for k, v in u.items():
        if k in eff:
            eff[k] = v
    eff["custom"] = sorted(k for k in u if k in eff)
    return eff


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else ""
    if cmd == "get":
        print(json.dumps(effective()))
    elif cmd == "set" and len(a) == 3:
        k, v = a[1], a[2]
        u = load()
        if k in BOOLS:
            u[k] = v in ("1", "true", "on")
        elif k in CHOICES and v in CHOICES[k]:
            u[k] = v
        else:
            sys.exit("réglage inconnu : " + k)
        save(u)
        print(json.dumps(effective()))
    elif cmd == "reset":
        save({})
        print(json.dumps(effective()))
    else:
        print(__doc__)
        sys.exit(1)


if __name__ == "__main__":
    main()
