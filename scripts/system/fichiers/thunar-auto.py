#!/usr/bin/env python3
"""thunar-auto.py — réglages automatiques de Thunar par dossier (23/12/2026), lancé toutes les 10 min (thunar-auto.timer).

1. Vue adaptée au contenu : un dossier surtout fait d'images s'ouvre en galerie (grandes miniatures), de vidéos en miniatures,
   de documents en liste détaillée ; Téléchargements en liste, du plus récent au plus ancien. Écrit les métadonnées que Thunar
   lit (metadata::thunar-view-type…), avec /misc-directory-specific-settings activé. Un dossier dont la vue a été changée à la
   main n'est plus jamais touché (la valeur ne correspond plus à celle notée dans l'état).
2. Badges automatiques (metadata::emblems) : dépôt git (emblem-ile-git, ou emblem-ile-git-modif s'il a des changements non
   commités), dossier Syncthing (emblem-ile-sync), coffre Obsidian (emblem-ile-obsidian), partage monté (emblem-ile-partage).
   Seuls les badges posés par ce script sont retirés ; les badges mis à la main (favori, réglage…) et les marques des vidéos
   (video-marks.py) restent.
État : ~/.local/state/thunar-auto.json. Usage : thunar-auto.py [--dry-run] [--verbose]
"""
import json, os, re, subprocess, sys

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "thunar-auto.json")
DRY = "--dry-run" in sys.argv
VERBOSE = "--verbose" in sys.argv or DRY

IMG = {"jpg", "jpeg", "png", "webp", "gif", "avif", "heic", "bmp", "svg", "tif", "tiff", "jxl"}
VID = {"mp4", "mkv", "webm", "avi", "mov", "m4v", "ts", "wmv", "mpg", "mpeg", "flv"}
# Racines parcourues pour les vues (profondeur max) ; les dossiers cachés sont ignorés.
VIEW_ROOTS = [("Images", 3), ("Vidéos", 2), ("Documents", 3), ("Téléchargements", 2), ("Échange", 2)]
GIT_ROOTS = [("Projets", 3), ("Documents", 2), ("dotfiles", 0), ("dotfiles-public", 0), (".config", 0)]
OBSIDIAN_ROOTS = [("Documents", 3)]
AUTO_EMBLEMS = ["emblem-ile-git", "emblem-ile-git-modif", "emblem-ile-sync", "emblem-ile-obsidian", "emblem-ile-partage"]


def log(*a):
    if VERBOSE: print(*a)


def gio_get(path, key):
    r = subprocess.run(["gio", "info", "-a", "metadata::" + key, path], capture_output=True, text=True)
    m = re.search(r"metadata::" + re.escape(key) + r": (.*)", r.stdout)
    return m.group(1).strip() if m else None


def gio_set(path, key, value, kind="string"):
    log("  set", key, "=", value, "→", path)
    if DRY: return
    if kind == "stringv":
        if value: subprocess.run(["gio", "set", "-t", "stringv", path, "metadata::" + key, *value], capture_output=True)
        else: subprocess.run(["gio", "set", "-t", "unset", path, "metadata::" + key], capture_output=True)
    else:
        subprocess.run(["gio", "set", "-t", "string", path, "metadata::" + key, value], capture_output=True)


def dirs_under(root, depth):
    """Le dossier lui-même puis ses sous-dossiers non cachés, jusqu'à `depth` niveaux."""
    if not os.path.isdir(root): return
    yield root
    if depth <= 0: return
    try:
        for e in sorted(os.scandir(root), key=lambda e: e.name):
            if e.is_dir(follow_symlinks=False) and not e.name.startswith("."):
                yield from dirs_under(e.path, depth - 1)
    except OSError:
        pass


# ── 1. Vues
def classify(d):
    """(vue, zoom, tri, ordre) voulus pour un dossier, ou None s'il n'a pas assez de fichiers pour décider."""
    n = img = vid = 0
    try:
        for e in os.scandir(d):
            if e.name.startswith(".") or not e.is_file(follow_symlinks=False): continue
            n += 1
            ext = e.name.rsplit(".", 1)[-1].lower() if "." in e.name else ""
            if ext in IMG: img += 1
            elif ext in VID: vid += 1
            if n > 4000: break
    except OSError:
        return None
    if os.path.realpath(d) == os.path.realpath(HOME + "/Téléchargements"):
        return ("ThunarDetailsView", None, "THUNAR_COLUMN_DATE_MODIFIED", "GTK_SORT_DESCENDING")
    if n < 3: return None
    if img / n >= 0.6: return ("ThunarIconView", "THUNAR_ZOOM_LEVEL_200_PERCENT", None, None)
    if vid / n >= 0.6: return ("ThunarIconView", "THUNAR_ZOOM_LEVEL_150_PERCENT", None, None)
    return ("ThunarDetailsView", None, None, None)


def views(state):
    seen = state.setdefault("views", {})
    if not DRY:
        subprocess.run(["xfconf-query", "-c", "thunar", "-p", "/misc-directory-specific-settings", "-n", "-t", "bool", "-s", "true"],
                       capture_output=True)
    done = set()
    for rel, depth in VIEW_ROOTS:
        for d in dirs_under(os.path.join(HOME, rel), depth):
            if d in done: continue
            done.add(d)
            want = classify(d)
            if not want: continue
            cur = gio_get(d, "thunar-view-type")
            mine = seen.get(d)
            # Vue déjà posée par quelqu'un d'autre (Thunar, à la main) : on n'y touche pas.
            if cur is not None and (mine is None or cur != mine.get("view")): continue
            if mine and mine.get("want") == list(want): continue
            view, zoom, col, order = want
            gio_set(d, "thunar-view-type", view)
            if zoom: gio_set(d, "thunar-zoom-level-" + view, zoom)
            if col: gio_set(d, "thunar-sort-column", col); gio_set(d, "thunar-sort-order", order)
            seen[d] = {"view": view, "want": list(want)}


# ── 2. Badges
def git_repos():
    out = {}
    for rel, depth in GIT_ROOTS:
        for d in dirs_under(os.path.join(HOME, rel), depth):
            if not os.path.exists(os.path.join(d, ".git")): continue
            try:
                r = subprocess.run(["git", "-C", d, "status", "--porcelain", "--untracked-files=no"], capture_output=True, text=True, timeout=8)
                dirty = r.returncode == 0 and r.stdout.strip() != ""
            except subprocess.TimeoutExpired:
                dirty = False
            out[d] = "emblem-ile-git-modif" if dirty else "emblem-ile-git"
    return out


def syncthing_dirs():
    for cfg in (HOME + "/.local/state/syncthing/config.xml", HOME + "/.config/syncthing/config.xml"):
        try:
            txt = open(cfg, encoding="utf-8").read()
        except OSError:
            continue
        return [os.path.expanduser(p) for p in re.findall(r'<folder [^>]*path="([^"]+)"', txt)]
    return []


def obsidian_vaults():
    out = []
    for rel, depth in OBSIDIAN_ROOTS:
        for d in dirs_under(os.path.join(HOME, rel), depth):
            if os.path.isdir(os.path.join(d, ".obsidian")): out.append(d)
    return out


def mounts():
    r = subprocess.run(["findmnt", "-rn", "-t", "cifs,smb3,nfs,nfs4,fuse.sshfs,fuse.rclone", "-o", "TARGET"], capture_output=True, text=True)
    out = [t.replace("\\x20", " ") for t in r.stdout.split()]
    g = "/run/user/%d/gvfs" % os.getuid()
    if os.path.isdir(g): out += [os.path.join(g, e) for e in os.listdir(g)]
    return out


def badges(state):
    cand = {}
    for d, e in git_repos().items(): cand.setdefault(d, set()).add(e)
    for d in syncthing_dirs(): cand.setdefault(d, set()).add("emblem-ile-sync")
    for d in obsidian_vaults(): cand.setdefault(d, set()).add("emblem-ile-obsidian")
    for d in mounts(): cand.setdefault(d, set()).add("emblem-ile-partage")
    # Un seul badge automatique par dossier (sinon un coffre synchronisé et versionné en avait trois) : le plus utile d'abord.
    prio = ["emblem-ile-git-modif", "emblem-ile-obsidian", "emblem-ile-sync", "emblem-ile-git", "emblem-ile-partage"]
    want = {d: {min(es, key=prio.index)} for d, es in cand.items()}
    added = {k: set(v) for k, v in state.get("emblems", {}).items()}
    for d in sorted(set(want) | set(added)):
        if not os.path.isdir(d): added.pop(d, None); continue
        raw = gio_get(d, "emblems")
        cur = re.findall(r"[\w.-]+", raw) if raw else []
        mine = added.get(d, set())
        goal = want.get(d, set())
        # On retire nos anciens badges devenus faux, on ajoute ceux qui manquent ; les autres badges ne bougent pas.
        new = [e for e in cur if not (e in mine and e not in goal)]
        for e in sorted(goal):
            if e not in new:
                new.append(e)
                mine = mine | {e}
        mine = {e for e in mine if e in goal}
        if new != cur: gio_set(d, "emblems", new, "stringv")
        if mine: added[d] = mine
        else: added.pop(d, None)
    state["emblems"] = {k: sorted(v) for k, v in added.items()}


def main():
    try:
        state = json.load(open(STATE, encoding="utf-8"))
    except (OSError, ValueError):
        state = {}
    views(state)
    badges(state)
    if not DRY:
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        tmp = STATE + ".tmp"
        json.dump(state, open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        os.replace(tmp, STATE)
    return 0


sys.exit(main())
