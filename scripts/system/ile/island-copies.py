#!/usr/bin/env python3
"""island-copies.py — progression des copies rsync pour l'île (Copies.qml).

Chaque copie suivie est un journal rsync lancé avec --info=progress2, déposé
(ou lié par un lien symbolique) dans ~/.cache/dynamique-island/copies/ :
  <nom>.log    sortie de rsync ; une dernière ligne « EXIT=<code> » marque la fin
  <nom>.total  (optionnel) taille totale en octets, pour un pourcentage juste
               dès le début (rsync n'estime le total qu'au fil de son parcours)
Publie une ligne JSON à chaque changement :
  [{"name", "bytes", "total", "pct", "bps", "eta", "exit"}]
bps = débit lissé (octets/s) ; eta = secondes restantes (-1 si inconnu),
calculées sur le total réel plutôt que sur l'estimation de rsync ;
exit = null pendant la copie, sinon le code de sortie de rsync.
"""
import glob
import json
import os
import re
import sys
import time

_PARENT = os.getppid()


def parent_gone():
    """L'île (parent) a disparu : le script ne doit pas lui survivre."""
    return os.getppid() != _PARENT

DIR = os.path.expanduser("~/.cache/dynamique-island/copies")
# «   81.821.763   0%   37,28MB/s    2:27:51 » (séparateurs selon la locale)
PROG = re.compile(r"^\s*([\d.,'  ]+?)\s+(\d+)%\s+(\S+/s)\s+(\d+:\d{2}:\d{2})")
EXIT = re.compile(r"EXIT=(\d+)")
# Copies faites d'étapes (backup-usb.sh) : « START <epoch> » puis
# « STEP n/total libellé » ; pourcentage et temps restant par étape.
STEP = re.compile(r"^STEP (\d+)/(\d+) ?(.*)$")
START = re.compile(r"^START (\d+)$", re.M)


UNITS = {"B": 1, "kB": 1e3, "MB": 1e6, "GB": 1e9}
_bps = {}   # nom -> débit lissé


def rate_bps(txt):
    m = re.match(r"([\d.,]+)\s*([kMG]?B)/s", txt)
    if not m:
        return 0.0
    return float(m.group(1).replace(",", ".")) * UNITS[m.group(2)]


def tail(path, size=4096):
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - size))
            return f.read().decode("utf-8", "replace")
    except OSError:
        return None


def _head(path, size=256):
    try:
        with open(path, "rb") as f:
            return f.read(size).decode("utf-8", "replace")
    except OSError:
        return ""


def read(path):
    txt = tail(path)
    if txt is None:
        return None
    name = os.path.basename(path)[:-4]
    item = {"name": name, "bytes": 0, "total": 0, "pct": 0, "bps": 0, "eta": -1, "exit": None}
    rsync_eta = -1
    for line in reversed(re.split(r"[\r\n]", txt)):
        m = PROG.match(line)
        if m:
            item["bytes"] = int(re.sub(r"\D", "", m.group(1)) or 0)
            item["pct"] = int(m.group(2))
            inst = rate_bps(m.group(3))
            _bps[name] = 0.8 * _bps.get(name, inst) + 0.2 * inst
            item["bps"] = round(_bps[name])
            h, mi, se = (int(x) for x in m.group(4).split(":"))
            rsync_eta = h * 3600 + mi * 60 + se
            break
    m = EXIT.search(txt)
    if m:
        item["exit"] = int(m.group(1))
    steps = [STEP.match(l) for l in txt.splitlines()]
    steps = [x for x in steps if x]
    if steps:
        done, total = int(steps[-1].group(1)), int(steps[-1].group(2))
        item["label"] = steps[-1].group(3).strip()
        item["steps"] = [done, total]
        # l'étape n est en cours : n-1 sont finies
        item["pct"] = min(99, int(max(0, done - 1) * 100 / max(1, total)))
        st = START.search(_head(path))
        if st and done > 1:
            elapsed = time.time() - int(st.group(1))
            item["eta"] = round(elapsed / (done - 1) * max(0, total - done + 1))
        if item["exit"] is not None:
            item["eta"] = -1
            if item["exit"] == 0:
                item["pct"] = 100
        return item
    try:
        with open(path[:-4] + ".total") as f:
            item["total"] = int(f.read().strip() or 0)
    except (OSError, ValueError):
        pass
    if item["total"] > 0:
        item["pct"] = min(100, int(item["bytes"] * 100 / item["total"]))
        if item["bps"] > 0:
            item["eta"] = round(max(0, item["total"] - item["bytes"]) / item["bps"])
    else:
        item["eta"] = rsync_eta
    if item["exit"] is not None:
        item["bps"], item["eta"] = 0, -1
        if item["exit"] == 0:
            item["pct"] = 100
    return item


def main():
    last = None
    while True:
        if parent_gone():
            return
        items = [i for i in (read(p) for p in sorted(glob.glob(os.path.join(DIR, "*.log")))) if i]
        out = json.dumps(items, ensure_ascii=False)
        if out != last:
            print(out, flush=True)
            last = out
        time.sleep(2 if items else 5)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
