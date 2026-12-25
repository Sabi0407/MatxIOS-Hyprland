#!/usr/bin/env python3
"""video-marks.py — marques « vu » / « en cours » des vidéos, qui survivent
aux renommages, déplacements et copies.

Les emblèmes de Thunar (gvfs metadata::emblems) sont attachés au CHEMIN du
fichier : un `mv`, une synchro, une copie sur un autre disque… et la marque
disparaît. Ici chaque marque est aussi gardée dans une base reconnaissant la
vidéo par son CONTENU (taille + empreinte du début et de la fin du fichier),
puis réappliquée là où la vidéo se trouve maintenant.

  video-marks.py mark FICHIER vu|encours|aucune
        marque (appelé par mpv : marque-episodes.lua). « encours » ne
        remplace jamais « vu » : relancer un épisode déjà vu le laisse vu.
        Le choix manuel (Thunar) passe par --force.
  video-marks.py restore [DOSSIER...]
        réapplique les marques perdues (par défaut : Téléchargements, Vidéos,
        disques de /run/media).
  video-marks.py import [DOSSIER...]
        enregistre dans la base les emblèmes déjà posés.
  video-marks.py watch
        service : restore au démarrage, puis à chaque fichier arrivé/déplacé
        (inotify sur Téléchargements et Vidéos), et toutes les 30 min partout.
"""
import hashlib
import json
import os
import subprocess
import sys
import threading
import time

HOME = os.path.expanduser("~")
DB = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "video-marks.json")
VIDEO_EXT = (".mkv", ".mp4", ".avi", ".m4v", ".webm", ".mov", ".ts", ".wmv", ".mpg", ".mpeg")
EMBLEM = {"vu": "emblem-checked", "encours": "emblem-pause"}
STATUS_OF = {v: k for k, v in EMBLEM.items()}
CHUNK = 64 * 1024
WATCH_DIRS = [HOME + "/Téléchargements", HOME + "/Vidéos"]
ALL_DIRS = WATCH_DIRS + ["/run/media/" + os.environ.get("USER", "")]
LOCK = threading.Lock()


def key_of(path):
    """Identité de la vidéo : taille + md5 des 64 premiers et derniers Kio."""
    try:
        size = os.path.getsize(path)
        h = hashlib.md5()
        with open(path, "rb") as f:
            h.update(f.read(CHUNK))
            if size > CHUNK:
                f.seek(max(CHUNK, size - CHUNK))
                h.update(f.read(CHUNK))
        return "%d-%s" % (size, h.hexdigest())
    except OSError:
        return None


def load():
    try:
        with open(DB, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save(db):
    os.makedirs(os.path.dirname(DB), exist_ok=True)
    tmp = DB + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(db, f, ensure_ascii=False, indent=0)
    os.replace(tmp, DB)


def get_emblem(path):
    try:
        out = subprocess.run(["gio", "info", "-a", "metadata::emblems", path],
                             capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return None
    for name in EMBLEM.values():
        if name in out:
            return name
    return None


def set_emblem(path, status):
    if status in EMBLEM:
        args = ["gio", "set", "-t", "stringv", path, "metadata::emblems", EMBLEM[status]]
    else:
        args = ["gio", "set", "-t", "unset", path, "metadata::emblems"]
    try:
        subprocess.run(args, capture_output=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        pass


def is_video(name):
    return name.lower().endswith(VIDEO_EXT)


def videos(dirs):
    for d in dirs:
        if os.path.isfile(d):
            if is_video(d):
                yield d
            continue
        for root, subdirs, files in os.walk(d, onerror=lambda e: None):
            subdirs[:] = [s for s in subdirs if not s.startswith(".") and s != "lost+found"]
            for n in files:
                if is_video(n) and not n.startswith("."):
                    yield os.path.join(root, n)


def mark(path, status, force=False):
    path = os.path.abspath(path)
    k = key_of(path)
    if not k:
        set_emblem(path, status)
        return
    with LOCK:
        db = load()
        old = db.get(k, {}).get("status")
        # Déjà vu : relancer l'épisode (même un peu) ne le repasse pas « en cours ».
        if old == "vu" and status == "encours" and not force:
            status = "vu"
        if status in EMBLEM:
            db[k] = {"status": status, "path": path, "name": os.path.basename(path), "ts": int(time.time())}
        else:
            db.pop(k, None)
        save(db)
    set_emblem(path, status)


def restore(dirs, quiet=False):
    """Réapplique les marques des vidéos connues (filtre rapide sur la taille)."""
    with LOCK:
        db = load()
    sizes = {k.split("-", 1)[0] for k in db}
    fixed, changed = 0, False
    for p in videos(dirs):
        try:
            if str(os.path.getsize(p)) not in sizes:
                continue
        except OSError:
            continue
        k = key_of(p)
        rec = db.get(k) if k else None
        if not rec:
            continue
        if get_emblem(p) != EMBLEM[rec["status"]]:
            set_emblem(p, rec["status"])
            fixed += 1
        if rec.get("path") != p:
            rec["path"], rec["name"] = p, os.path.basename(p)
            changed = True
    if changed:
        with LOCK:
            cur = load()
            for k, rec in db.items():
                if k in cur:
                    cur[k]["path"], cur[k]["name"] = rec["path"], rec["name"]
            save(cur)
    if not quiet or fixed:
        print("%d marque(s) restaurée(s)" % fixed, flush=True)
    return fixed


def import_existing(dirs):
    n = 0
    for p in videos(dirs):
        e = get_emblem(p)
        if e in STATUS_OF:
            k = key_of(p)
            if not k:
                continue
            with LOCK:
                db = load()
                if k not in db:
                    db[k] = {"status": STATUS_OF[e], "path": p, "name": os.path.basename(p), "ts": int(time.time())}
                    save(db)
                    n += 1
    print("%d marque(s) importée(s)" % n)


def watch():
    restore(ALL_DIRS, quiet=True)

    def periodic():
        while True:
            time.sleep(1800)
            restore(ALL_DIRS, quiet=True)
    threading.Thread(target=periodic, daemon=True).start()

    dirs = [d for d in WATCH_DIRS if os.path.isdir(d)]
    proc = subprocess.Popen(["inotifywait", "-m", "-r", "-q", "-e", "close_write", "-e", "moved_to",
                             "--format", "%w%f", "--"] + dirs, stdout=subprocess.PIPE, text=True)
    for line in proc.stdout:
        p = line.rstrip("\n")
        if is_video(p):
            # Laisse finir l'écriture / le déplacement, puis restaure ce fichier.
            threading.Timer(2.0, restore, args=([p], True)).start()


def main():
    a = sys.argv[1:]
    if not a:
        print(__doc__)
        return 2
    cmd, rest = a[0], a[1:]
    if cmd == "mark" and len(rest) >= 2:
        force = "--force" in rest
        rest = [x for x in rest if x != "--force"]
        mark(rest[0], rest[1], force)
    elif cmd == "restore":
        restore(rest or ALL_DIRS)
    elif cmd == "import":
        import_existing(rest or ALL_DIRS)
    elif cmd == "watch":
        watch()
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
