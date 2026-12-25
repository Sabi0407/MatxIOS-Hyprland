#!/usr/bin/env python3
"""mpv-reprendre — rouvre la vidéo à reprendre, sans jamais en ouvrir une au hasard.

Ordre de décision :
  1. la dernière vidéo fermée (mpv-reprise.json, écrit par marque-episodes.lua) si elle n'était pas finie ;
  2. sinon, si elle était finie : l'épisode SUIVANT DE LA MÊME SÉRIE (même nom, même saison, numéro supérieur) ;
     un dossier en vrac (Téléchargements…) n'est jamais parcouru « par ordre alphabétique » ;
  3. sinon, la dernière vidéo commencée et pas finie (dossier watch_later de mpv) ;
  4. sinon : une notification « Rien à reprendre ».
Une vidéo déjà ouverte dans un mpv n'est pas rouverte en double. La position est restaurée par mpv lui-même.
"""
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "mpv-reprise.json")
WATCH_LATER = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "mpv", "watch_later")
EXTS = (".mkv", ".mp4", ".avi", ".m4v", ".webm", ".mov")
MIN_START = 30


def notify(title, body=""):
    subprocess.run(["notify-send", "-a", "mpv", "-i", "mpv", title, body],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def clock(sec):
    sec = int(sec)
    h, m, s = sec // 3600, sec % 3600 // 60, sec % 60
    return f"{h}:{m:02d}:{s:02d}" if h else f"{m}:{s:02d}"


def norm(text):
    return re.sub(r"[\s._\-]+", " ", text).strip().lower()


EP_PATTERNS = [
    re.compile(r"[Ss](\d{1,3})[Ee](\d{1,4})"),      # S05E08
    re.compile(r"(?<!\d)(\d{1,2})x(\d{2,3})(?!\d)"),  # 5x08
    re.compile(r"[Ee][Pp]?[ ._\-]?(\d{1,4})(?!\d)"),  # E08, EP08, Ep.08  (sans saison)
]


def episode_of(name):
    """(préfixe normalisé, saison ou None, numéro) d'un nom de fichier d'épisode, sinon None."""
    base = os.path.splitext(name)[0]
    m = EP_PATTERNS[0].search(base) or EP_PATTERNS[1].search(base)
    if m:
        return norm(base[:m.start()]), int(m.group(1)), int(m.group(2))
    m = EP_PATTERNS[2].search(base)
    # un « E » collé à un mot (« HOMEWORK »…) n'est pas un épisode : il faut un séparateur ou le début avant
    if m and (m.start() == 0 or base[m.start() - 1] in " ._-([") :
        return norm(base[:m.start()]), None, int(m.group(1))
    return None


def next_episode(path):
    cur = episode_of(os.path.basename(path))
    if not cur:
        return None
    prefix, season, num = cur
    folder = os.path.dirname(path)
    best = None
    try:
        names = os.listdir(folder)
    except OSError:
        return None
    for n in names:
        if not n.lower().endswith(EXTS) or n == os.path.basename(path):
            continue
        e = episode_of(n)
        if not e or e[0] != prefix or not prefix:
            continue
        if e[1] == season and e[2] > num and (best is None or e[2] < best[0]):
            best = (e[2], n)
    if best:
        return os.path.join(folder, best[1])
    if season is not None:  # saison suivante, épisode 1 (si elle existe, même nom de série)
        for n in names:
            e = episode_of(n) if n.lower().endswith(EXTS) else None
            if e and e[0] == prefix and e[1] == season + 1 and e[2] == 1:
                return os.path.join(folder, n)
    return None


def unfinished_entries():
    """Vidéos commencées (watch_later), les plus récentes d'abord : [(chemin, seconde)]."""
    out = []
    try:
        files = sorted((e for e in os.scandir(WATCH_LATER) if e.is_file()),
                       key=lambda e: e.stat().st_mtime, reverse=True)[:150]
    except OSError:
        return out
    seen = set()
    for e in files:
        try:
            with open(e.path, encoding="utf-8", errors="replace") as f:
                first = f.readline().strip()
                body = f.read()
        except OSError:
            continue
        if not first.startswith("#"):
            continue
        path = first.lstrip("# ").strip()
        m = re.search(r"^start=([\d.]+)", first + "\n" + body, re.M)
        if not m or path in seen or not os.path.isfile(path):
            continue
        start = float(m.group(1))
        if start >= MIN_START:
            seen.add(path)
            out.append((path, start))
    return out


def already_open(path):
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                args = f.read().split(b"\0")
        except OSError:
            continue
        if args and os.path.basename(args[0].decode(errors="replace")) == "mpv" and path.encode() in args:
            return True
    return False


def launch(path, title, body):
    if already_open(path):
        notify("Déjà ouverte", os.path.basename(path))
        return
    notify(title, body)
    subprocess.Popen(["mpv", "--", path], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)


def main():
    last = None
    try:
        with open(STATE, encoding="utf-8") as f:
            last = json.load(f)
    except (OSError, ValueError):
        pass
    last_path = last.get("path") if last else None

    if last and not last.get("watched") and last_path and os.path.isfile(last_path):
        launch(last_path, "Reprise", f"{os.path.basename(last_path)} à {clock(last.get('pos', 0))}")
        return 0

    if last and last.get("watched") and last_path:
        nxt = next_episode(last_path)
        if nxt:
            launch(nxt, "Épisode suivant", os.path.basename(nxt))
            return 0

    for path, start in unfinished_entries():
        if path != last_path:
            launch(path, "Reprise", f"{os.path.basename(path)} à {clock(start)}")
            return 0

    if last_path:
        notify("Rien à reprendre", f"Plus d'épisode après {os.path.basename(last_path)}")
    else:
        notify("Rien à reprendre", "Aucune vidéo regardée récemment.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
