#!/usr/bin/env python3
"""Moteur du renommage de séries (la fenêtre est dans l'île : components/SeriesRenameWindow.qml).

    South.Park.S13.MULTi.VFi.1080p.HDLight.AC3.2.0.H265-TARDiS/                  →  Season 13/
        South.Park.S13E09.MULTi.VFi.1080p.HDLight.AC3.2.0.H265-TARDiS.mkv         →  South Park S13E09.mkv
    (dossier de la série : « South Park »)

Les sous-titres gardent leur code de langue (« South Park S13E09.fr.srt »). Un nom déjà pris n'est jamais écrasé.

Usage (tout en JSON sur la sortie standard) :
    serie-rename.py plan DOSSIER...        aperçu : [{path, new, kind, state}]
    serie-rename.py apply JSON|< plan.json renomme (plan en argument ou sur l'entrée) : {done: [[nouveau, ancien]], errors: [..]}
    serie-rename.py undo  < done.json      remet les anciens noms (liste [[nouveau, ancien]]) : {restored: n}
"""
import json
import os
import re
import sys
from urllib.parse import unquote, urlparse


# ── Réglages de nommage ────────────────────────────────────────────────────────────────
SEASON_FOLDER = "Season {n}"        # dossier de saison (Jellyfin le reconnaît tel quel) ; "Saison {n}" marche aussi
EPISODE_NAME = "{series} S{s:02d}E{e:02d}"
MAX_DEPTH = 4                       # profondeur de recherche sous le dossier déposé

VIDEO = {".mkv", ".mp4", ".avi", ".m4v", ".ts", ".mov", ".wmv", ".webm"}
SUBS = {".srt", ".ass", ".ssa", ".sub", ".idx", ".vtt"}
OTHER = {".nfo", ".jpg", ".jpeg", ".png"}

EP_RE = re.compile(r"^(?P<series>.+?)[. _-]+[Ss](?P<s>\d{1,2})[Ee](?P<e>\d{1,3})(?!\d)")
SEASON_DIR_RE = re.compile(r"(?<![A-Za-z0-9])[Ss](?:eason|aison)?[ ._-]?(?P<s>\d{1,2})(?![A-Za-z0-9])")


def clean_series(raw):
    return re.sub(r"\s+", " ", re.sub(r"[._]+", " ", raw)).strip(" -")


def episode_new_name(fname):
    """(nouveau_nom, série) pour un fichier d'épisode, sinon (None, None)."""
    stem, ext = os.path.splitext(fname)
    ext_l = ext.lower()
    if ext_l not in VIDEO | SUBS | OTHER:
        return None, None
    m = EP_RE.match(stem)
    if not m:
        return None, None
    series = clean_series(m.group("series"))
    base = EPISODE_NAME.format(series=series, s=int(m.group("s")), e=int(m.group("e")))
    lang = ""
    if ext_l in SUBS:
        # « …-GROUPE.fr.srt » : on garde le code de langue s'il est le dernier suffixe avant l'extension.
        tail = stem.rsplit(".", 1)
        if len(tail) == 2 and re.fullmatch(r"[A-Za-z]{2,3}(-[A-Za-z]{2,4})?|forced|sdh", tail[1]):
            lang = "." + tail[1].lower()
    return base + lang + ext_l, series


def plan_for(folder):
    """Liste de (chemin, nouveau_nom, type) pour un dossier déposé, du plus profond au plus haut."""
    folder = os.path.abspath(folder)
    items = []
    series_names = {}
    top_depth = folder.count(os.sep)

    def walk(d, depth):
        try:
            entries = sorted(os.scandir(d), key=lambda e: e.name)
        except OSError:
            return None
        ep_count = 0
        for e in entries:
            if e.is_dir(follow_symlinks=False):
                if depth < MAX_DEPTH:
                    walk(e.path, depth + 1)
            else:
                new, series = episode_new_name(e.name)
                if new:
                    ep_count += 1
                    series_names[series] = series_names.get(series, 0) + 1
                    if new != e.name:
                        items.append((e.path, new, "fichier"))
        # un dossier qui contient des épisodes et dont le nom désigne une saison devient « Season N »
        if ep_count:
            base = os.path.basename(d)
            m = SEASON_DIR_RE.search(base)
            if m:
                new = SEASON_FOLDER.format(n=int(m.group("s")))
                if new != base:
                    items.append((d, new, "dossier"))
        return ep_count

    walk(folder, 0)
    # dossier de la série : celui qu'on a déposé s'il n'est pas une saison et que son nom est « sale » (points, étiquettes…)
    if series_names and not any(p == folder for p, _n, _k in items):
        series = max(series_names, key=series_names.get)
        base = os.path.basename(folder)
        if base != series and clean_series(base).lower().startswith(series.lower()) and not SEASON_DIR_RE.fullmatch(base):
            items.append((folder, series, "série"))
    # le plus profond d'abord : on renomme les fichiers avant leur dossier
    items.sort(key=lambda it: it[0].count(os.sep), reverse=True)
    return items


def state_of(path, new):
    target = os.path.join(os.path.dirname(path), new)
    if os.path.exists(target) and os.path.realpath(target) != os.path.realpath(path):
        return "existe"
    return "ok"


def cmd_plan(folders):
    seen, out = set(), []
    for f in folders:
        if f.startswith("file://"):
            f = unquote(urlparse(f).path)
        if not os.path.isdir(f):
            continue
        for path, new, kind in plan_for(f):
            if path in seen:
                continue
            seen.add(path)
            out.append({"path": path, "new": new, "kind": kind, "state": state_of(path, new)})
    print(json.dumps(out, ensure_ascii=False))


def cmd_apply(plan):
    done, errors, moved = [], [], {}
    # plan déjà trié du plus profond au plus haut ; un parent renommé change le chemin de ses enfants restants
    for it in plan:
        cur = it["path"]
        for old_p, new_p in moved.items():
            if cur.startswith(old_p + os.sep):
                cur = new_p + cur[len(old_p):]
        target = os.path.join(os.path.dirname(cur), it["new"])
        if os.path.exists(target) and os.path.realpath(target) != os.path.realpath(cur):
            errors.append(os.path.basename(cur) + " → " + it["new"] + " : existe déjà")
            continue
        try:
            os.rename(cur, target)
            done.append([target, cur])
            moved[it["path"]] = target
        except OSError as e:
            errors.append(os.path.basename(cur) + " : " + str(e.strerror))
    print(json.dumps({"done": done, "errors": errors, "moved": moved}, ensure_ascii=False))


def cmd_undo(done):
    back, n = {}, 0
    for new_p, old_p in reversed(done):
        cur = new_p
        for a, b in back.items():
            if cur.startswith(a + os.sep):
                cur = b + cur[len(a):]
        dest = os.path.join(os.path.dirname(cur), os.path.basename(old_p))
        try:
            if not os.path.exists(dest):
                os.rename(cur, dest)
                back[new_p] = dest
                n += 1
        except OSError:
            pass
    print(json.dumps({"restored": n, "back": back}, ensure_ascii=False))


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    mode = sys.argv[1]
    if mode == "plan":
        cmd_plan(sys.argv[2:])
    elif mode == "apply":
        cmd_apply(json.loads(sys.argv[2]) if len(sys.argv) > 2 else json.load(sys.stdin))
    elif mode == "undo":
        cmd_undo(json.loads(sys.argv[2]) if len(sys.argv) > 2 else json.load(sys.stdin))
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
