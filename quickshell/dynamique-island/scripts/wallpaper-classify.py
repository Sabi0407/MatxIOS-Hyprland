#!/usr/bin/env python3
"""Classe chaque fond d'ecran en "light"/"dark" selon sa
luminosite moyenne, avec un cache par (mtime, taille) pour ne jamais retraiter
un fichier inchange. Utilise par wallpaper.sh (list_pics) pour exclure les
fonds clairs entre 10h et 20h."""
import json
import os
import sys

EXTS = (".jpg", ".jpeg", ".png", ".webp")
LIGHT_THRESHOLD = 140  # sur 255 ; au-dessus -> "light"

def cache_path():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    d = os.path.join(base, "dynamique-island")
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, "wallpaper-brightness.json")

def load_cache(path):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return {}

def save_cache(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f)
    os.replace(tmp, path)

def mean_brightness_image(path):
    from PIL import Image
    im = Image.open(path).convert("L")
    im = im.resize((32, 32))
    pixels = list(im.getdata())
    return sum(pixels) / len(pixels)

def classify(path):
    try:
        b = mean_brightness_image(path)
        return "light" if b > LIGHT_THRESHOLD else "dark"
    except Exception:
        return "dark"  # echec -> pas exclu par defaut, on ne bloque pas le tirage

def main():
    if len(sys.argv) < 2:
        print("usage: wallpaper-classify.py <wpdir>", file=sys.stderr)
        sys.exit(1)
    wpdir = sys.argv[1]

    files = []
    for root, dirs, names in os.walk(wpdir, followlinks=True):
        for name in names:
            if name.lower().endswith(EXTS):
                files.append(os.path.join(root, name))

    cpath = cache_path()
    cache = load_cache(cpath)
    seen = set()
    changed = False

    for f in files:
        try:
            st = os.stat(f)
        except OSError:
            continue
        key = f
        seen.add(key)
        sig = f"{st.st_mtime_ns}:{st.st_size}"
        entry = cache.get(key)
        if entry and entry.get("sig") == sig:
            continue
        cls = classify(f)
        cache[key] = {"sig": sig, "class": cls}
        changed = True

    # purge les entrees dont le fichier n'existe plus
    for key in list(cache.keys()):
        if key not in seen:
            del cache[key]
            changed = True

    if changed:
        save_cache(cpath, cache)

if __name__ == "__main__":
    main()
