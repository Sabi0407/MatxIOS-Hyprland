#!/usr/bin/env python3
"""default-apps.py — applis par défaut (Réglages › Applications › Par défaut).

    default-apps.py get              → JSON : pour chaque catégorie, l'appli
                                       actuelle et les applis capables de l'ouvrir
    default-apps.py set CAT ID       → ID.desktop devient l'appli par défaut de CAT

Les associations passent par xdg-mime (écrit ~/.config/mimeapps.list) ; le
terminal par ~/.config/xdg-terminals.list (lu par xdg-terminal-exec).
"""
import configparser
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
APP_DIRS = [os.path.join(HOME, ".local/share/applications"), "/usr/share/applications",
            os.path.join(HOME, ".local/share/flatpak/exports/share/applications"),
            "/var/lib/flatpak/exports/share/applications"]
TERM_FILES = [os.path.join(HOME, ".config/xdg-terminals.list"),
              os.path.join(HOME, ".config/hyprland-xdg-terminals.list")]

# catégorie → (libellé, types MIME ; le premier sert à lire l'appli actuelle)
CATS = [
    ("web", "Navigateur", ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"]),
    ("fichiers", "Fichiers", ["inode/directory"]),
    ("video", "Vidéos", ["video/mp4", "video/x-matroska", "video/webm", "video/x-msvideo", "video/quicktime"]),
    ("audio", "Musique", ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4"]),
    ("image", "Images", ["image/png", "image/jpeg", "image/webp", "image/gif"]),
    ("pdf", "PDF", ["application/pdf"]),
    ("texte", "Texte", ["text/plain", "text/markdown"]),
    ("archive", "Archives", ["application/zip", "application/x-7z-compressed", "application/x-tar",
                             "application/gzip", "application/vnd.rar"]),
    ("mail", "E-mail", ["x-scheme-handler/mailto"]),
    ("terminal", "Terminal", []),
]


def apps():
    """id → {name, icon, mimes, terminal} (le premier dossier trouvé gagne)."""
    out = {}
    for d in APP_DIRS:
        if not os.path.isdir(d):
            continue
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".desktop") or fn in out:
                continue
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(os.path.join(d, fn), encoding="utf-8")
                e = cp["Desktop Entry"]
            except Exception:
                continue
            if e.get("NoDisplay", "false").lower() == "true" or e.get("Hidden", "false").lower() == "true":
                continue
            out[fn] = {
                "name": e.get("Name[fr]") or e.get("Name", fn[:-8]),
                "icon": e.get("Icon", ""),
                "mimes": [m for m in e.get("MimeType", "").split(";") if m],
                "terminal": "TerminalEmulator" in e.get("Categories", ""),
            }
    return out


def current(mime):
    try:
        return subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True,
                              text=True, timeout=5).stdout.strip()
    except Exception:
        return ""


def current_terminal():
    for p in TERM_FILES:
        try:
            with open(p) as f:
                for l in f:
                    l = l.strip()
                    if l and not l.startswith("#"):
                        return l if l.endswith(".desktop") else l + ".desktop"
        except OSError:
            pass
    return ""


def get():
    a = apps()
    res = []
    for cid, label, mimes in CATS:
        if cid == "terminal":
            cands = [k for k, v in a.items() if v["terminal"]]
            cur = current_terminal()
        else:
            cands = [k for k, v in a.items() if any(m in v["mimes"] for m in mimes)]
            cur = current(mimes[0])
        if cur and cur not in cands and cur in a:
            cands.insert(0, cur)
        res.append({
            "id": cid, "label": label, "current": cur,
            "currentName": a[cur]["name"] if cur in a
                           else (cur.removesuffix(".desktop") + " (pas installé)" if cur else "Aucune"),
            "apps": sorted(({"id": k, "name": a[k]["name"], "icon": a[k]["icon"]} for k in cands),
                           key=lambda x: x["name"].lower()),
        })
    print(json.dumps(res, ensure_ascii=False))


def set_default(cid, did):
    if not did.endswith(".desktop"):
        did += ".desktop"
    if did not in apps():
        sys.exit("appli introuvable : " + did)
    for c, _, mimes in CATS:
        if c != cid:
            continue
        if c == "terminal":
            for p in TERM_FILES:
                with open(p, "w") as f:
                    f.write(did + "\n")
        else:
            subprocess.run(["xdg-mime", "default", did] + mimes, check=True)
        print("OK")
        return
    sys.exit("catégorie inconnue : " + cid)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["get"]:
        get()
    elif a[:1] == ["set"] and len(a) == 3:
        set_default(a[1], a[2])
    else:
        print(__doc__)
        sys.exit(1)
