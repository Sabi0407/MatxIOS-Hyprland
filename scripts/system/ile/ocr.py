#!/usr/bin/env python3
"""OCR robuste d'une capture d'écran (tesseract fra+eng), commun à l'île.

  ocr.py text <image>      texte lu sur la sortie standard
  ocr.py tsv  <image>      mots + cadres (TSV tesseract), coordonnées ramenées à l'image d'origine
  ocr.py text -            image lue sur l'entrée standard (même chose pour tsv)

Pourquoi pas un simple `tesseract image` : une capture est petite (texte de 9 à 14 px), souvent claire sur fond
sombre, parfois sur un fond coloré. Chaque image est donc mise en niveaux de gris, remise à l'endroit (texte
sombre sur fond clair), agrandie jusqu'à ~30 px de haut par ligne, contrastée, entourée d'une marge blanche ;
trois variantes (nette, binarisée, binarisée plus dure) sont lues et la plus sûre (confiance moyenne par
caractère) est gardée. Sortie : code 0 = texte (peut être vide), 2 = tesseract / langues absents, 1 = image illisible.
"""

import csv
import io
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

LANGS_VOULUES = ("fra", "eng")
PSM = (6, 3, 11)  # bloc de texte uniforme ; puis mise en page automatique (colonnes) ; puis texte épars
CAP_LARGEUR = 7000
MEDIOCRE = 72.0  # note (confiance par caractère + petit bonus) en dessous de laquelle on essaie d'autres mises en page


def langues():
    try:
        sortie = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True, timeout=20).stdout
    except (OSError, subprocess.SubprocessError):
        return ""
    dispo = [l.strip() for l in sortie.splitlines()[1:]]
    choix = [l for l in LANGS_VOULUES if l in dispo]
    if not choix:  # repli : une langue latine installée suffit pour emails, IP, jetons
        choix = [l for l in dispo if l != "osd"][:1]
    return "+".join(choix)


def charger(chemin):
    from PIL import Image
    data = sys.stdin.buffer.read() if chemin == "-" else open(chemin, "rb").read()
    img = Image.open(io.BytesIO(data))
    img.load()
    if img.mode in ("I;16", "I;16L", "I;16B", "I", "F"):
        # Niveaux de gris 16 bits : convert("L") écraserait tout au blanc.
        import numpy as np
        a = np.asarray(img, dtype="float64")
        a = a / 257.0 if a.max() > 255 else a
        img = Image.fromarray(a.clip(0, 255).astype("uint8"), "L")
    if img.mode in ("RGBA", "LA", "P"):
        img = img.convert("RGBA")
        fond = Image.new("RGBA", img.size, (255, 255, 255, 255))
        # Transparence : on compose sur du blanc ou du noir selon ce qui domine, sinon le texte clair disparaît.
        import numpy as np
        lum = np.asarray(img.convert("L"), dtype="uint8")
        opaque = np.asarray(img.getchannel("A")) > 128
        if opaque.any() and lum[opaque].mean() > 128:
            fond = Image.new("RGBA", img.size, (0, 0, 0, 255))
        img = Image.alpha_composite(fond, img)
    return img.convert("L")


def facteur(l, h):
    pixels = l * h
    f = 3.0 if pixels < 500_000 else 2.0 if pixels < 2_000_000 else 1.5 if pixels < 5_000_000 else 1.0
    return min(f, CAP_LARGEUR / l) if l * f > CAP_LARGEUR else f


def variantes(gris):
    """[(nom, image PIL 'L' texte sombre sur fond clair, agrandie, avec marge)] + facteur d'agrandissement."""
    from PIL import Image, ImageFilter, ImageOps, ImageStat
    l, h = gris.size
    # Bord de l'image (fond probable) plus fiable que la moyenne : un texte clair mince sur fond sombre garde une moyenne basse.
    bande = max(1, min(l, h) // 20)
    bords = [gris.crop((0, 0, l, bande)), gris.crop((0, h - bande, l, h)), gris.crop((0, 0, bande, h)), gris.crop((l - bande, 0, l, h))]
    fond = sum(ImageStat.Stat(b).mean[0] for b in bords) / 4
    if fond < 128:
        gris = ImageOps.invert(gris)
    f = facteur(l, h)
    if f != 1.0:
        gris = gris.resize((max(1, int(l * f)), max(1, int(h * f))), Image.LANCZOS)
    gris = ImageOps.autocontrast(gris, cutoff=1)

    def marge(i):
        return ImageOps.expand(i, border=int(20 * max(f, 1)), fill=255)

    nette = marge(gris.filter(ImageFilter.UnsharpMask(radius=2, percent=120, threshold=2)))
    # Seuil à mi-chemin entre fond et encre (autocontrast a étiré l'histogramme sur 0-255).
    bin_ = marge(gris.point(lambda v: 255 if v > 140 else 0))
    dur = marge(gris.point(lambda v: 255 if v > 110 else 0))
    return [("nette", nette), ("bin", bin_), ("dur", dur)], f


def lire(image, langs, psm, dossier, nom, env_plus=None):
    """Une lecture : renvoie (texte, mots[(texte, conf, x, y, w, h)], note)."""
    chemin = os.path.join(dossier, nom + ".png")
    image.save(chemin)
    base = os.path.join(dossier, nom)
    subprocess.run(["tesseract", chemin, base, "-l", langs, "--oem", "1", "--psm", str(psm), "--dpi", "300",
                    "-c", "preserve_interword_spaces=1", "txt", "tsv"],
                   capture_output=True, timeout=120, env={**os.environ, **(env_plus or {})})
    try:
        texte = open(base + ".txt", encoding="utf-8").read()
        lignes = list(csv.reader(open(base + ".tsv", encoding="utf-8", newline=""), delimiter="\t", quoting=csv.QUOTE_NONE))
    except OSError:
        return "", [], 0.0
    mots = []
    for r in lignes[1:]:
        if len(r) < 12 or not r[11].strip():
            continue
        try:
            mots.append((r[11], float(r[10]), int(r[6]), int(r[7]), int(r[8]), int(r[9])))
        except ValueError:
            continue
    total = sum(len(m[0]) for m in mots)
    # Note = confiance moyenne par caractère, avec un léger bonus aux lectures qui trouvent plus de texte.
    note = sum(m[1] * len(m[0]) for m in mots) / total if total else 0.0
    return texte, mots, note + min(total, 400) * 0.01


def nettoyer(texte):
    lignes = [l.rstrip() for l in texte.replace("\f", "").splitlines()]
    sortie, vide = [], 0
    for l in lignes:
        if not l.strip():
            vide += 1
            if vide > 1:
                continue
        else:
            vide = 0
        sortie.append(l)
    while sortie and not sortie[0].strip():
        sortie.pop(0)
    while sortie and not sortie[-1].strip():
        sortie.pop()
    return "\n".join(sortie)


def meilleure_lecture(chemin, epars=False):
    langs = langues()
    if not langs or not shutil.which("tesseract"):
        raise SystemExit(2)
    try:
        gris = charger(chemin)
    except Exception:
        raise SystemExit(1)
    vars_, f = variantes(gris)
    meilleur = None
    with tempfile.TemporaryDirectory(prefix="ocr-") as d:
        # Les trois variantes en parallèle (un seul fil chacune : plus rapide que trois fils sur une seule), bloc uniforme ;
        # la mise en page automatique (colonnes, plusieurs blocs) n'est tentée que si la meilleure lecture reste médiocre.
        env_fil = {"OMP_THREAD_LIMIT": "1"}
        with ThreadPoolExecutor(max_workers=len(vars_)) as pool:
            futurs = [(nom, img, pool.submit(lire, img, langs, PSM[0], d, f"{nom}{PSM[0]}", env_fil)) for nom, img in vars_]
            for nom, img, fut in futurs:
                texte, mots, note = fut.result()
                if meilleur is None or note > meilleur[0]:
                    meilleur = (note, texte, mots, nom, img)
        if meilleur[0] < MEDIOCRE:
            for psm in PSM[1:]:
                texte, mots, note = lire(meilleur[4], langs, psm, d, f"{meilleur[3]}{psm}")
                if note > meilleur[0]:
                    meilleur = (note, texte, mots, meilleur[3], meilleur[4])
        if epars:
            # Floutage de données sensibles : on préfère trop de mots (même cadre lu deux fois) que d'en rater un ;
            # le texte épars (psm 11) retrouve les jetons isolés (clé, IP dans un coin) que le bloc uniforme ignore.
            _, mots_e, _ = lire(meilleur[4], langs, 11, d, "epars")
            meilleur = (meilleur[0], meilleur[1], meilleur[2] + mots_e, meilleur[3], meilleur[4])
        if os.environ.get("OCR_DEBUG"):
            print(f"[ocr] note {meilleur[0]:.1f} variante {meilleur[3]}", file=sys.stderr)
    if meilleur is None:
        return "", [], f
    _, texte, mots = meilleur[:3]
    return nettoyer(texte), mots, f


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("text", "tsv"):
        print(__doc__)
        return 2
    texte, mots, f = meilleure_lecture(sys.argv[2], epars=sys.argv[1] == "tsv")
    if sys.argv[1] == "text":
        sys.stdout.write(texte)
        return 0
    marge = int(20 * max(f, 1))
    # Même format que `tesseract ... tsv` pour les colonnes utilisées (7 à 10 = cadre, 11 = confiance, 12 = mot).
    print("level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext")
    for t, c, x, y, w, h in mots:
        print(f"5\t1\t0\t0\t0\t0\t{max(0, round((x - marge) / f))}\t{max(0, round((y - marge) / f))}\t{max(1, round(w / f))}\t{max(1, round(h / f))}\t{c:.0f}\t{t}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
