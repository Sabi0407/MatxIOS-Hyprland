#!/usr/bin/env python3
"""cursor-list.py — thèmes de curseur installés, avec miniature et tailles (JSON, pour Réglages › Apparence).

Cherche dans ~/.local/share/icons et ~/.icons les dossiers qui contiennent « cursors/ ». La miniature
(flèche, main, texte, attente) est dessinée depuis les fichiers XCursor dans ~/.cache/cursor-previews/.
"""
import collections
import json
import os
import struct
import zlib

HOME = os.path.expanduser("~")
DOSSIERS = [os.path.join(HOME, ".local/share/icons"), os.path.join(HOME, ".icons")]
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache")), "cursor-previews")
CASE = 56
EXEMPLES = [("left_ptr", "default"), ("pointer", "hand2"), ("text", "xterm"), ("wait", "watch")]


def images(chemin):
    """(taille nominale, largeur, hauteur, pixels) par taille. Curseur animé : l'image du milieu (la première est
    souvent la simple flèche)."""
    with open(chemin, "rb") as f:
        b = f.read()
    if b[:4] != b"Xcur":
        return []
    par_taille = collections.defaultdict(list)
    for i in range(struct.unpack_from("<I", b, 12)[0]):
        typ, taille, pos = struct.unpack_from("<III", b, 16 + 12 * i)
        if typ != 0xFFFD0002:
            continue
        larg, haut = struct.unpack_from("<II", b, pos + 16)
        par_taille[taille].append((taille, larg, haut, b[pos + 36:pos + 36 + 4 * larg * haut]))
    return [a[len(a) // 2] for a in par_taille.values()]


def tailles(dossier):
    """Tailles présentes dans au moins 80 % des curseurs du thème."""
    compte, total = collections.Counter(), 0
    for nom in os.listdir(dossier):
        chemin = os.path.join(dossier, nom)
        if os.path.islink(chemin) or not os.path.isfile(chemin):
            continue
        t = [i[0] for i in images(chemin)]
        if t:
            total += 1
            compte.update(t)
    return sorted(t for t, n in compte.items() if n >= 0.8 * total)


def png(larg, haut, rgba):
    def bloc(nom, data):
        return struct.pack(">I", len(data)) + nom + data + struct.pack(">I", zlib.crc32(nom + data))
    lignes = b"".join(b"\0" + bytes(rgba[y * larg * 4:(y + 1) * larg * 4]) for y in range(haut))
    return (b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", larg, haut, 8, 6, 0, 0, 0))
            + bloc(b"IDAT", zlib.compress(lignes)) + bloc(b"IEND", b""))


def miniature(dossier, sortie):
    larg = CASE * len(EXEMPLES)
    toile = bytearray(larg * CASE * 4)
    for case, noms in enumerate(EXEMPLES):
        chemin = next((os.path.join(dossier, n) for n in noms if os.path.exists(os.path.join(dossier, n))), None)
        dispo = images(chemin) if chemin else []
        if not dispo:
            continue
        dedans = [i for i in dispo if i[1] <= 48 and i[2] <= 48]
        _, l, h, px = max(dedans, key=lambda i: i[0]) if dedans else min(dispo, key=lambda i: i[0])
        x0, y0 = case * CASE + (CASE - l) // 2, (CASE - h) // 2
        for y in range(h):
            for x in range(l):
                if not (0 <= x0 + x < larg and 0 <= y0 + y < CASE):
                    continue
                bleu, vert, rouge, a = px[4 * (y * l + x):4 * (y * l + x) + 4]
                if a:  # pixels XCursor prémultipliés : on retire la prémultiplication
                    o = 4 * ((y0 + y) * larg + x0 + x)
                    toile[o:o + 4] = bytes((min(255, rouge * 255 // a), min(255, vert * 255 // a), min(255, bleu * 255 // a), a))
    with open(sortie, "wb") as f:
        f.write(png(larg, CASE, toile))


def main():
    os.makedirs(CACHE, exist_ok=True)
    themes = {}
    for base in DOSSIERS:
        if not os.path.isdir(base):
            continue
        for nom in os.listdir(base):
            curseurs = os.path.join(base, nom, "cursors")
            # Pas d'espace dans le nom : ~/.cache/current-cursor (relu par env.lua) les sépare par des espaces.
            if nom == "default" or " " in nom or nom in themes or not os.path.isdir(curseurs):
                continue
            apercu = os.path.join(CACHE, nom + ".png")
            if not os.path.exists(apercu) or os.path.getmtime(apercu) < os.path.getmtime(curseurs):
                miniature(curseurs, apercu)
            themes[nom] = {"name": nom, "label": nom.replace("_", " ").replace("-", " ").removesuffix(" cursors"), "preview": apercu, "sizes": tailles(curseurs)}
    print(json.dumps([themes[n] for n in sorted(themes, key=str.lower)], ensure_ascii=False))


if __name__ == "__main__":
    main()
