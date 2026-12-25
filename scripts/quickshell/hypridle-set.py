#!/usr/bin/env python3
"""hypridle-set.py — délais de ~/.config/hypr/hypridle.conf (page Énergie de
la fenêtre Réglages de l'île).

    hypridle-set.py get                         → JSON {kbd, lock, dpms, battery, ac} en secondes
    hypridle-set.py set kbd|lock|battery|ac N   → change le délai (secondes), relance hypridle
    hypridle-set.py set dpms_after N            → écran éteint N secondes après le verrouillage

Chaque listener est reconnu à sa commande on-timeout (lock-start.sh,
hypr-dpms.sh off, idle-suspend.sh battery / ac, auto-backlight.sh idle).
Changer le verrouillage décale l'extinction de l'écran du même écart. Copie de
sauvegarde dans ~/.local/state/backups avant chaque écriture.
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
CONF = os.path.join(HOME, ".config/hypr/hypridle.conf")
BACKUPS = os.path.join(HOME, ".local/state/backups")
KINDS = {
    "kbd": r"on-timeout\s*=.*auto-backlight\.sh\s+idle",
    "lock": r"on-timeout\s*=.*lock-start\.sh",
    "dpms": r"on-timeout\s*=.*hypr-dpms\.sh\s+off",
    "battery": r"on-timeout\s*=.*idle-suspend\.sh\s+battery",
    "ac": r"on-timeout\s*=.*idle-suspend\.sh\s+ac",
}
BLOCK = re.compile(r"listener\s*\{.*?\}", re.S)
TIMEOUT = re.compile(r"(timeout\s*=\s*)(\d+)")


def blocks(text):
    out = {}
    for m in BLOCK.finditer(text):
        for kind, pat in KINDS.items():
            if re.search(pat, m.group(0)):
                t = TIMEOUT.search(m.group(0))
                if t:
                    out[kind] = (m.start(), m.end(), int(t.group(2)))
    return out


def main():
    with open(CONF) as f:
        text = f.read()
    if len(sys.argv) >= 2 and sys.argv[1] == "get":
        print(json.dumps({k: v[2] for k, v in blocks(text).items()}))
        return
    if len(sys.argv) != 4 or sys.argv[1] != "set" or sys.argv[2] not in ("kbd", "lock", "battery", "ac", "dpms_after"):
        print("usage : hypridle-set.py get | set kbd|lock|battery|ac|dpms_after SECONDES")
        sys.exit(1)
    kind, secs = sys.argv[2], int(sys.argv[3])
    found = blocks(text)
    if secs < (5 if kind in ("kbd", "dpms_after") else 30):
        print("ERREUR: délai trop court")
        sys.exit(1)
    lock = found.get("lock", (0, 0, 300))[2]
    gap = found.get("dpms", (0, 0, lock + 30))[2] - lock
    if kind == "dpms_after":
        want = {"dpms": lock + secs}
    else:
        want = {kind: secs}
        if kind == "lock":
            want["dpms"] = secs + max(5, gap)
    # Remplacer de la fin vers le début pour garder les positions valides.
    for k in sorted(want, key=lambda k: found.get(k, (0,))[0], reverse=True):
        if k not in found:
            continue
        a, b, _ = found[k]
        text = text[:a] + TIMEOUT.sub(lambda m: m.group(1) + str(want[k]), text[a:b], count=1) + text[b:]
    os.makedirs(BACKUPS, exist_ok=True)
    shutil.copy2(CONF, os.path.join(BACKUPS, f"hypridle.conf.{int(time.time())}"))
    rotate(BACKUPS, "hypridle.conf")
    with open(CONF, "w") as f:
        f.write(text)
    # hypridle ne relit pas sa config : on le relance, détaché.
    subprocess.run(["pkill", "-x", "hypridle"])
    time.sleep(0.3)
    subprocess.Popen(["hypridle", "-c", CONF], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)
    print("OK")


if __name__ == "__main__":
    main()
