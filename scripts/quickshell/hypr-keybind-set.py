#!/usr/bin/env python3
"""hypr-keybind-set.py — change la touche d'un raccourci de keybindings.lua
(page Raccourcis de la fenêtre Réglages de l'île).

    hypr-keybind-set.py LIGNE MODS TOUCHE
    hypr-keybind-set.py --delete LIGNE   (désactive le raccourci : la ligne est
                                          mise en commentaire, rien n'est effacé)
      LIGNE  : numéro de ligne du hl.bind(...) dans keybindings.lua
      MODS   : modificateurs séparés par des virgules (SUPER,CTRL,SHIFT,ALT), ou ""
      TOUCHE : lettre/chiffre (E, 5) ou nom de touche xkb (Return, F5, Print, left…)

Seul le premier argument du hl.bind est réécrit (même style que le fichier :
mainMod .. " + SHIFT + E") ; l'action et les options ne bougent pas.
Refuse une touche inconnue, un raccourci déjà pris (dans tous les fichiers de
configs/, bureaux 1-10 compris) et une ligne qui n'est pas un hl.bind simple.
Copie de sauvegarde, hyprctl reload, puis retour arrière si Hyprland signale
une erreur. Sortie : « OK », ou « ERREUR: … » / « CONFLIT: … » (code ≠ 0).
"""
import os
import re
import shutil
import subprocess
import sys
import time
from backup_rotate import rotate

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/hypr/configs")
FILE = os.path.join(CONF, "keybindings.lua")
BACKUPS = os.path.join(HOME, ".local/state/backups")
KEYSYMS = "/usr/include/xkbcommon/xkbcommon-keysyms.h"
ORDER = ["CTRL", "SHIFT", "ALT"]
BIND = re.compile(r'^(\s*hl\.bind\(\s*)(mainMod\s*\.\.\s*"([^"]*)"|vars\.mainMod\s*\.\.\s*"([^"]*)"|"([^"]*)")')
LABEL = {"SUPER": "Super", "CTRL": "Ctrl", "SHIFT": "Maj", "ALT": "Alt"}


def fail(msg, code=1):
    print(msg)
    sys.exit(code)


def known_key(k):
    if re.fullmatch(r"[A-Za-z0-9]", k):
        return True
    try:
        with open(KEYSYMS) as f:
            return re.search(r"#define XKB_KEY_" + re.escape(k) + r"\s", f.read()) is not None
    except OSError:
        return re.fullmatch(r"[A-Za-z0-9_]+", k) is not None


def canon(mods, key):
    m = set()
    for t in mods:
        t = t.strip().upper()
        if t in ("SUPER", "MOD4", "WIN", "LOGO"):
            m.add("SUPER")
        elif t in ("CTRL", "CONTROL"):
            m.add("CTRL")
        elif t in ("SHIFT", "ALT"):
            m.add(t)
    k = key.strip()
    if len(k) == 1:
        k = k.upper()
    return frozenset(m), k.lower() if len(k) > 1 else k


def parse_expr(super_part, plain):
    """Combo d'un premier argument : (mods, touche)."""
    toks = [t.strip() for t in (super_part if super_part is not None else plain).split("+")]
    toks = [t for t in toks if t]
    if not toks:
        return None
    mods = toks[:-1] + (["SUPER"] if super_part is not None else [])
    return canon(mods, toks[-1])


def all_binds():
    """(fichier, n° ligne, combo, texte) de chaque hl.bind simple de configs/*.lua."""
    out = []
    for name in sorted(os.listdir(CONF)):
        if not name.endswith(".lua"):
            continue
        path = os.path.join(CONF, name)
        with open(path) as f:
            for i, line in enumerate(f, 1):
                if line.lstrip().startswith("--"):
                    continue
                m = BIND.match(line)
                if not m:
                    continue
                sup = m.group(3) if m.group(3) is not None else m.group(4)
                c = parse_expr(sup, m.group(5))
                if c:
                    out.append((path, i, c, line.strip()))
    return out


def ws_combos(text):
    """Bureaux 1-10 : Super+touche et Super+Maj+touche (boucle sur wsKeys)."""
    m = re.search(r"local\s+wsKeys\s*=\s*\{([^}]*)\}", text)
    if not m:
        return set()
    keys = re.findall(r'"([^"]+)"', m.group(1))
    s = set()
    for k in keys:
        s.add(canon(["SUPER"], k))
        s.add(canon(["SUPER", "SHIFT"], k))
    return s


def pretty(c):
    mods, key = c
    names = [LABEL[x] for x in ["SUPER"] + ORDER if x in mods]
    return " + ".join(names + [key if len(key) == 1 else key.capitalize()])


def delete(lineno):
    with open(FILE) as f:
        lines = f.read().split("\n")
    if not (1 <= lineno <= len(lines)) or not BIND.match(lines[lineno - 1]):
        fail("ERREUR: ce raccourci n'est pas supprimable ici (pas un hl.bind simple)", 4)
    lines[lineno - 1] = "-- [supprimé depuis Réglages le " + time.strftime("%d/%m/%Y") + "] " + lines[lineno - 1].lstrip()
    save_reload(lines)
    print("OK supprimé")


def save_reload(lines):
    os.makedirs(BACKUPS, exist_ok=True)
    backup = os.path.join(BACKUPS, f"keybindings.lua.{int(time.time())}")
    rotate(BACKUPS, "keybindings.lua", keep=19)
    shutil.copy2(FILE, backup)
    with open(FILE, "w") as f:
        f.write("\n".join(lines))
    subprocess.run(["hyprctl", "reload"], capture_output=True)
    time.sleep(0.8)
    err = subprocess.run(["hyprctl", "configerrors"], capture_output=True, text=True).stdout.strip()
    if err:
        shutil.copy2(backup, FILE)
        subprocess.run(["hyprctl", "reload"], capture_output=True)
        fail("ERREUR: Hyprland a refusé le changement, fichier remis : " + err.splitlines()[0], 3)


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--delete":
        try:
            return delete(int(sys.argv[2]))
        except ValueError:
            fail("ERREUR: numéro de ligne invalide")
    if len(sys.argv) != 4:
        fail("ERREUR: usage : hypr-keybind-set.py LIGNE MODS TOUCHE")
    try:
        lineno = int(sys.argv[1])
    except ValueError:
        fail("ERREUR: numéro de ligne invalide")
    mods = [x.strip().upper() for x in sys.argv[2].split(",") if x.strip()]
    key = sys.argv[3].strip()
    if not key:
        fail("ERREUR: aucune touche")
    if any(x not in ("SUPER", "CTRL", "SHIFT", "ALT") for x in mods):
        fail("ERREUR: modificateur inconnu")
    if not known_key(key):
        fail(f"ERREUR: touche inconnue « {key} » (ex. E, 5, Return, F5, Print, left)")
    if len(key) == 1:
        key = key.upper()

    with open(FILE) as f:
        text = f.read()
    lines = text.split("\n")
    if not (1 <= lineno <= len(lines)):
        fail("ERREUR: ligne hors du fichier")
    line = lines[lineno - 1]
    m = BIND.match(line)
    if not m:
        fail("ERREUR: ce raccourci n'est pas modifiable ici (pas un hl.bind simple)", 4)

    new = canon(mods, key)
    for path, i, c, raw in all_binds():
        if path == FILE and i == lineno:
            continue
        if c == new:
            fail(f"CONFLIT: {pretty(new)} est déjà utilisé : {raw}", 2)
    if new in ws_combos(text):
        fail(f"CONFLIT: {pretty(new)} sert déjà aux bureaux 1-10", 2)

    rest = [x for x in ORDER if x in mods]
    if "SUPER" in mods:
        expr = 'mainMod .. " + ' + " + ".join(rest + [key]) + '"'
    else:
        expr = '"' + " + ".join(rest + [key]) + '"'
    lines[lineno - 1] = m.group(1) + expr + line[m.end():]

    os.makedirs(BACKUPS, exist_ok=True)
    backup = os.path.join(BACKUPS, f"keybindings.lua.{int(time.time())}")
    rotate(BACKUPS, "keybindings.lua", keep=19)
    shutil.copy2(FILE, backup)
    with open(FILE, "w") as f:
        f.write("\n".join(lines))

    subprocess.run(["hyprctl", "reload"], capture_output=True)
    time.sleep(0.8)
    err = subprocess.run(["hyprctl", "configerrors"], capture_output=True, text=True).stdout.strip()
    if err:
        shutil.copy2(backup, FILE)
        subprocess.run(["hyprctl", "reload"], capture_output=True)
        fail("ERREUR: Hyprland a refusé le changement, ancien raccourci remis : " + err.splitlines()[0], 3)
    print("OK " + pretty(new))


if __name__ == "__main__":
    main()
