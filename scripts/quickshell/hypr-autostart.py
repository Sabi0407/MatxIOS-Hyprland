#!/usr/bin/env python3
"""hypr-autostart.py — active / désactive une ligne hl.exec_cmd(...) de
~/.config/hypr/configs/autostart.lua (fenêtre Réglages de l'île).

    hypr-autostart.py get MOTIF        → "on" | "off" | "absent"
    hypr-autostart.py set MOTIF on|off → (dé)commente la ligne qui contient MOTIF
    hypr-autostart.py list             → JSON des applis de la section « Applications »
    hypr-autostart.py add ID.desktop   → ajoute « gtk-launch ID » en fin de démarrage
    hypr-autostart.py remove MOTIF     → retire une ligne ajoutée depuis Réglages

Désactiver = préfixer la ligne par « -- » (commentaire Lua) ; rien n'est
supprimé. Prend effet à la prochaine ouverture de session (autostart).
"""
import json
import os
import re
import shutil
import sys
import time
from backup_rotate import rotate

FILE = os.path.expanduser("~/.config/hypr/configs/autostart.lua")
BACKUPS = os.path.expanduser("~/.local/state/backups")
LINE = re.compile(r'^(\s*)(--\s*)?(hl\.exec_cmd\(.*)$')


def find(lines, motif):
    for i, l in enumerate(lines):
        m = LINE.match(l)
        if m and motif in m.group(3):
            return i, m
    return None, None


MARK = "-- ajouté depuis Réglages"
KNOWN = {"thunar": "Thunar (en arrière-plan)", "udiskie": "udiskie (disques USB)",
         "localsend": "LocalSend", "signal-desktop": "Signal", "proton-pass": "Proton Pass"}
APP_DIRS = [os.path.expanduser("~/.local/share/applications"), "/usr/share/applications",
            "/var/lib/flatpak/exports/share/applications",
            os.path.expanduser("~/.local/share/flatpak/exports/share/applications")]


def desktop_name(did):
    for d in APP_DIRS:
        p = os.path.join(d, did if did.endswith(".desktop") else did + ".desktop")
        if os.path.exists(p):
            with open(p, errors="replace") as f:
                for l in f:
                    if l.startswith("Name="):
                        return l[5:].strip()
    return did.removesuffix(".desktop")


def pretty(cmd):
    m = re.search(r"gtk-launch\s+([\w.\-]+)", cmd)
    if m:
        return desktop_name(m.group(1)), m.group(1)
    for k, v in KNOWN.items():
        if k in cmd:
            return v, ""
    m = re.search(r'exec_cmd\("(?:bash -lc \'(?:[^;]*;\s*)*(?:pgrep[^|]*\|\|\s*)?(?:exec\s+)?)?([^\s"\']+)', cmd)
    word = os.path.basename(m.group(1)) if m else cmd
    return word[:1].upper() + word[1:], ""


def section_apps(lines):
    """Lignes hl.exec_cmd après le commentaire « -- Applications »."""
    out, inside = [], False
    for i, l in enumerate(lines):
        if re.match(r"\s*--\s*Applications\s*$", l):
            inside = True
            continue
        if inside and re.match(r"^end\)", l):
            break
        m = LINE.match(l) if inside else None
        if m:
            name, did = pretty(m.group(3))
            out.append({"line": i, "cmd": m.group(3).split("  --")[0].strip(), "on": not m.group(2),
                        "name": name, "desktop": did, "added": MARK in l})
    return out


def save(lines):
    os.makedirs(BACKUPS, exist_ok=True)
    shutil.copy2(FILE, os.path.join(BACKUPS, f"autostart.lua.{int(time.time())}"))
    rotate(BACKUPS, "autostart.lua")
    with open(FILE, "w") as f:
        f.write("\n".join(lines))


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ("get", "set", "list", "add", "remove"):
        print("usage : hypr-autostart.py get MOTIF | set MOTIF on|off | list | add ID | remove MOTIF")
        sys.exit(1)
    with open(FILE) as f:
        lines = f.read().split("\n")
    if sys.argv[1] == "list":
        print(json.dumps(section_apps(lines), ensure_ascii=False))
        return
    if sys.argv[1] == "add":
        did = sys.argv[2].removesuffix(".desktop") if len(sys.argv) > 2 else ""
        if not re.fullmatch(r"[\w.\-]+", did):
            print("ERREUR: identifiant invalide")
            sys.exit(1)
        if any(a["desktop"] == did for a in section_apps(lines)):
            print("OK")
            return
        end = max(i for i, l in enumerate(lines) if re.match(r"^end\)", l))
        lines.insert(end, f'    hl.exec_cmd("gtk-launch {did}")  {MARK}')
        save(lines)
        print("OK")
        return
    if sys.argv[1] == "remove":
        motif = sys.argv[2] if len(sys.argv) > 2 else ""
        for a in section_apps(lines):
            if a["added"] and motif and motif in a["cmd"]:
                del lines[a["line"]]
                save(lines)
                print("OK")
                return
        print("ERREUR: seules les applis ajoutées depuis Réglages se retirent")
        sys.exit(1)
    if len(sys.argv) < 3:
        sys.exit(1)
    i, m = find(lines, sys.argv[2])
    if sys.argv[1] == "get":
        print("absent" if m is None else ("off" if m.group(2) else "on"))
        return
    if m is None or len(sys.argv) != 4 or sys.argv[3] not in ("on", "off"):
        print("ERREUR: ligne introuvable ou état invalide")
        sys.exit(1)
    lines[i] = m.group(1) + ("" if sys.argv[3] == "on" else "-- ") + m.group(3)
    save(lines)
    print("OK")


if __name__ == "__main__":
    main()
