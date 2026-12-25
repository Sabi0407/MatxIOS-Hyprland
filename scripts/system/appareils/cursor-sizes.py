#!/usr/bin/env python3
"""cursor-sizes.py — ajoute aux thèmes de curseur les tailles 24, 32, 40, 48 et 64 qui leur manquent.

Sans argument : tous les thèmes de ~/.local/share/icons ; sinon les thèmes nommés. Chaque taille ajoutée est
redimensionnée depuis la première taille plus grande (à défaut la plus grande), animations et point de clic compris.
Les tailles d'origine ne sont pas touchées ; relancer le script ne change rien.
"""
import os
import struct
import sys

from PIL import Image

BASE = os.path.expanduser("~/.local/share/icons")
VOULUES = [24, 32, 40, 48, 64]
IMAGE = 0xFFFD0002


def lire(chemin):
    """Blocs du fichier XCursor : (type, sous-type, octets bruts du bloc)."""
    with open(chemin, "rb") as f:
        b = f.read()
    if b[:4] != b"Xcur":
        return None
    blocs = []
    for i in range(struct.unpack_from("<I", b, 12)[0]):
        typ, sous, pos = struct.unpack_from("<III", b, 16 + 12 * i)
        entete = struct.unpack_from("<I", b, pos)[0]
        if typ == IMAGE:
            larg, haut = struct.unpack_from("<II", b, pos + 16)
            longueur = entete + 4 * larg * haut
        else:
            longueur = entete + struct.unpack_from("<I", b, pos + 16)[0]
        blocs.append((typ, sous, b[pos:pos + longueur]))
    return blocs


def redimensionner(bloc, source, cible):
    entete, typ, _, version, larg, haut, xh, yh, delai = struct.unpack_from("<9I", bloc, 0)
    f = cible / source
    nl, nh = max(1, round(larg * f)), max(1, round(haut * f))
    # Pixels prémultipliés : chaque canal se redimensionne à part, puis la couleur reste bornée par l'alpha.
    image = Image.frombytes("RGBA", (larg, haut), bloc[entete:])
    canaux = [c.resize((nl, nh), Image.LANCZOS).tobytes() for c in image.split()]
    pixels = bytearray(4 * nl * nh)
    for n in range(3):
        pixels[n::4] = bytes(min(v, a) for v, a in zip(canaux[n], canaux[3]))
    pixels[3::4] = canaux[3]
    return struct.pack("<9I", 36, typ, cible, version, nl, nh,
                       min(nl - 1, round(xh * f)), min(nh - 1, round(yh * f)), delai) + bytes(pixels)


def ecrire(chemin, blocs):
    pos = 16 + 12 * len(blocs)
    table, corps = b"", b""
    for typ, sous, data in blocs:
        table += struct.pack("<III", typ, sous, pos)
        corps += data
        pos += len(data)
    tmp = chemin + ".tmp"
    with open(tmp, "wb") as f:
        f.write(struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(blocs)) + table + corps)
    os.chmod(tmp, os.stat(chemin).st_mode)
    os.replace(tmp, chemin)


def completer(chemin):
    blocs = lire(chemin)
    if blocs is None:
        return False
    presentes = sorted({s for t, s, _ in blocs if t == IMAGE})
    manquantes = [v for v in VOULUES if v not in presentes]
    if not presentes or not manquantes:
        return False
    for cible in manquantes:
        source = next((s for s in presentes if s > cible), presentes[-1])
        blocs += [(IMAGE, cible, redimensionner(d, source, cible)) for t, s, d in list(blocs) if t == IMAGE and s == source]
    ecrire(chemin, blocs)
    return True


def main():
    for theme in sys.argv[1:] or sorted(os.listdir(BASE)):
        dossier = os.path.join(BASE, theme, "cursors")
        if not os.path.isdir(dossier) or os.path.islink(os.path.join(BASE, theme)):
            continue
        faits = 0
        for nom in os.listdir(dossier):
            chemin = os.path.join(dossier, nom)
            if os.path.isfile(chemin) and not os.path.islink(chemin):
                faits += completer(chemin)
        print(f"{theme} : {faits} curseurs complétés")


if __name__ == "__main__":
    main()
