#!/usr/bin/env python3
# classer — range les médias téléchargés « <site>_<créateur>_<AAAA-MM-JJ>_<id>.<ext> » dans
# ~/Images/Perso/<créateur>/<AAAA-MM-JJ>_<id>.<ext>, sans jamais écraser ni créer de dossier en double.
#
#   classer              range ~/Téléchargements et ~/Téléchargements/localsend (aperçu, puis confirmation)
#   classer -n           simulation : montre ce qui serait fait, ne déplace rien, ne pose aucune question
#   classer -y           pas de confirmation finale (les questions sur les noms proches restent posées)
#   classer --annuler    remet en place les fichiers de la dernière exécution
#   classer DOSSIER...   d'autres dossiers sources (non récursif)
#
# Noms proches (himefoxx / himexfoxx, majuscules, tirets) : le script demande chaque fois s'il faut fusionner,
# garder séparé ou passer ; la réponse est mémorisée dans ~/.config/classer/memoire.json et n'est plus redemandée.
# Sans terminal (cron, script), un nom douteux est laissé en place : rien n'est jamais deviné.

import argparse
import difflib
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
DEST = Path(os.environ.get("CLASSER_DEST") or HOME / "Images/Perso")
SOURCES = [HOME / "Téléchargements", HOME / "Téléchargements/localsend"]
CONF = Path(os.environ.get("CLASSER_MEMOIRE") or HOME / ".config/classer/memoire.json")
JOURNAL = Path(os.environ.get("CLASSER_JOURNAL") or Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "classer.jsonl")
VERROU = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "classer.lock"

PREFIXES = ("prive",)
MOTIF = re.compile(r"^(?P<site>[A-Za-z]+)_(?P<createur>.+)_(?P<date>\d{4}-\d{2}-\d{2})_(?P<id>\d+)\.(?P<ext>[A-Za-z0-9]{2,5})$")
EXT_TEMPORAIRES = {"part", "crdownload", "tmp", "download", "aria2"}
NOM_SUR = re.compile(r"^[\w][\w.\-]*$")  # pas de « .. », pas de séparateur : le nom devient un dossier
SEUIL_PROCHE = 0.8
ATTENTE_ECRITURE = 10  # secondes : un fichier modifié plus récemment est peut-être encore en cours de téléchargement


def cle(nom):
    """Forme comparable : minuscules, sans - _ . et espaces."""
    return re.sub(r"[-_.\s]", "", nom.lower())


def sha256(chemin):
    h = hashlib.sha256()
    with open(chemin, "rb") as f:
        for bloc in iter(lambda: f.read(1 << 20), b""):
            h.update(bloc)
    return h.hexdigest()


def identiques(a, b):
    try:
        return a.stat().st_size == b.stat().st_size and sha256(a) == sha256(b)
    except OSError:
        return False


def charger():
    try:
        d = json.loads(CONF.read_text())
    except (OSError, ValueError):
        d = {}
    d.setdefault("alias", {})
    d.setdefault("distincts", [])
    return d


def sauver(d):
    CONF.parent.mkdir(parents=True, exist_ok=True)
    tmp = CONF.with_suffix(".tmp")
    tmp.write_text(json.dumps(d, indent=2, ensure_ascii=False, sort_keys=True))
    os.replace(tmp, CONF)


def paire(a, b):
    return sorted([a.lower(), b.lower()])


def scanner(sources):
    """(fichiers reconnus, noms à préfixe connu mais illisibles)."""
    trouves, illisibles = [], []
    for src in sources:
        if not src.is_dir():
            continue
        for p in sorted(src.iterdir()):
            if not p.is_file() or p.name.lower().split("_", 1)[0] not in PREFIXES:
                continue
            m = MOTIF.match(p.name)
            if not m or m["ext"].lower() in EXT_TEMPORAIRES or not NOM_SUR.match(m["createur"]):
                illisibles.append(p)
                continue
            if time.time() - p.stat().st_mtime < ATTENTE_ECRITURE:
                illisibles.append(p)
                continue
            trouves.append({"src": p, "createur": m["createur"], "date": m["date"],
                            "id": m["id"], "ext": m["ext"].lower()})
    return trouves, illisibles


def demander(question, choix):
    while True:
        try:
            r = input(question).strip().lower()
        except (EOFError, KeyboardInterrupt):
            print()
            sys.exit(130)
        if r in choix:
            return r
        print(f"  réponse attendue : {' / '.join(choix)}")


def resoudre(createur, nb, connus, effectifs, mem, interactif, simulation):
    """Dossier cible pour ce créateur : nom, None (laisser en place) ou '?' (à décider, simulation)."""
    nom = createur.lower()
    alias = mem["alias"].get(nom)
    if alias and NOM_SUR.match(alias):
        return alias
    for k in connus:
        if k.lower() == nom:
            return k
    proches = []
    for k in connus:
        if paire(k, nom) in mem["distincts"]:
            continue
        r = difflib.SequenceMatcher(None, cle(k), cle(nom)).ratio()
        if r >= SEUIL_PROCHE:
            proches.append((r, k))
    if proches:
        if simulation or not interactif:
            return "?"
        _, k = max(proches)
        n_k = effectifs.get(k)
        detail = f"{n_k} fichier(s) dans ce lot" if n_k else "dossier existant"
        print(f"\n« {nom} » ({nb} fichier(s)) ressemble à « {k} » ({detail}).")
        r = demander("  [f] fusionner dans " + k + "   [n] garder séparé   [s] passer   [q] quitter : ", "fnsq")
        if r == "q":
            sys.exit(130)
        if r == "s":
            return None
        if r == "f":
            mem["alias"][nom] = k
            sauver(mem)
            return k
        for _, autre in proches:
            mem["distincts"].append(paire(autre, nom))
        sauver(mem)
    connus.append(nom)
    return nom


def planifier(fichiers, mem, interactif, simulation):
    groupes = {}
    for f in fichiers:
        groupes.setdefault(f["createur"], []).append(f)
    connus = [d.name for d in DEST.iterdir() if d.is_dir()] if DEST.is_dir() else []
    existants = set(connus)
    effectifs = {}
    dossier_de = {}
    for createur in sorted(groupes, key=lambda c: (-len(groupes[c]), c.lower())):
        d = resoudre(createur, len(groupes[createur]), connus, effectifs, mem, interactif, simulation)
        dossier_de[createur] = d
        if d and d != "?":
            effectifs[d] = effectifs.get(d, 0) + len(groupes[createur])

    plan, doublons, a_decider, retenus = [], [], [], {}
    for f in fichiers:
        d = dossier_de[f["createur"]]
        if d is None:
            continue
        if d == "?":
            a_decider.append(f)
            continue
        base = f"{f['date']}_{f['id']}"
        dst = DEST / d / f"{base}.{f['ext']}"
        n = 1
        while True:
            autre = retenus.get(dst) or (dst if dst.exists() else None)
            if autre is None:
                break
            if identiques(autre, f["src"]):
                doublons.append((f["src"], dst))
                dst = None
                break
            n += 1
            dst = DEST / d / f"{base}-{n}.{f['ext']}"
        if dst is None:
            continue
        retenus[dst] = f["src"]
        plan.append((f["src"], dst, d not in existants))
    return plan, doublons, a_decider


def journaliser(run, src, dst):
    JOURNAL.parent.mkdir(parents=True, exist_ok=True)
    with open(JOURNAL, "a") as j:
        j.write(json.dumps({"run": run, "t": time.strftime("%Y-%m-%d %H:%M:%S"),
                            "src": str(src), "dst": str(dst)}, ensure_ascii=False) + "\n")


def deplacer(src, dst):
    """Déplace sans jamais écraser ; copie vérifiée puis suppression si les systèmes de fichiers diffèrent."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists():
        raise FileExistsError(dst)
    try:
        os.link(src, dst)  # même système de fichiers : échoue si dst existe, jamais d'écrasement
        os.unlink(src)
        return
    except OSError:
        pass
    tmp = dst.with_name(dst.name + ".classer-tmp")
    shutil.copy2(src, tmp)
    if tmp.stat().st_size != src.stat().st_size:
        tmp.unlink()
        raise OSError("copie incomplète")
    if dst.exists():
        tmp.unlink()
        raise FileExistsError(dst)
    os.replace(tmp, dst)
    os.unlink(src)


def afficher_plan(plan, doublons, a_decider, illisibles):
    par_dossier = {}
    for _, dst, nouveau in plan:
        e = par_dossier.setdefault(dst.parent.name, [0, nouveau])
        e[0] += 1
    if par_dossier:
        print("\nÀ ranger :")
        for d in sorted(par_dossier):
            n, nouveau = par_dossier[d]
            print(f"  {n:4}  {d}/{'   (nouveau dossier)' if nouveau else ''}")
    suffixes = [d for _, d, _ in plan if re.search(r"-\d+\.\w+$", d.name)]
    if suffixes:
        print(f"\n{len(suffixes)} fichier(s) portent déjà un nom pris par un fichier différent : suffixe -2, -3 ajouté.")
    if doublons:
        print(f"\n{len(doublons)} fichier(s) identiques à un fichier déjà rangé (ils ne seront pas déplacés).")
    if a_decider:
        print(f"\n{len(a_decider)} fichier(s) dont le dossier est à décider (nom proche d'un autre) : relance sans -n.")
    if illisibles:
        print(f"\n{len(illisibles)} fichier(s) ignorés (nom non reconnu, en cours de téléchargement ou temporaire) :")
        for p in illisibles[:8]:
            print(f"  {p.name}")
        if len(illisibles) > 8:
            print(f"  … et {len(illisibles) - 8} autre(s)")


def annuler():
    if not JOURNAL.exists():
        print("Rien à annuler.")
        return 0
    lignes = [json.loads(x) for x in JOURNAL.read_text().splitlines() if x.strip()]
    if not lignes:
        print("Rien à annuler.")
        return 0
    run = lignes[-1]["run"]
    derniere = [x for x in lignes if x["run"] == run]
    faisables = [x for x in derniere if Path(x["dst"]).exists() and not Path(x["src"]).exists()]
    print(f"Dernière exécution : {len(derniere)} fichier(s), {len(faisables)} remis en place possible(s).")
    if not faisables:
        return 0
    if demander("Remettre en place ? [o/n] : ", "on") != "o":
        return 1
    for x in reversed(faisables):
        try:
            deplacer(Path(x["dst"]), Path(x["src"]))
        except OSError as e:
            print(f"  échec : {x['dst']} ({e})")
    autres = [x for x in lignes if x["run"] != run]
    JOURNAL.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in autres))
    for dossier in {Path(x["dst"]).parent for x in faisables}:
        try:
            dossier.rmdir()  # seulement s'il est vide
        except OSError:
            pass
    print("Fait.")
    return 0


def main():
    ap = argparse.ArgumentParser(description="Range les médias téléchargés par créateur.")
    ap.add_argument("sources", nargs="*", type=Path)
    ap.add_argument("-n", "--simuler", action="store_true")
    ap.add_argument("-y", "--oui", action="store_true")
    ap.add_argument("--annuler", action="store_true")
    a = ap.parse_args()

    VERROU.parent.mkdir(parents=True, exist_ok=True)
    verrou = open(VERROU, "w")
    try:
        fcntl.flock(verrou, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("Une autre exécution est en cours.", file=sys.stderr)
        return 1

    if a.annuler:
        return annuler()

    interactif = sys.stdin.isatty()
    sources = [s.expanduser() for s in a.sources] or SOURCES
    fichiers, illisibles = scanner(sources)
    if not fichiers and not illisibles:
        print("Rien à ranger.")
        return 0

    mem = charger()
    plan, doublons, a_decider = planifier(fichiers, mem, interactif, a.simuler)
    afficher_plan(plan, doublons, a_decider, illisibles)
    if a.simuler:
        print("\nSimulation : rien n'a été déplacé.")
        return 0
    if not plan:
        if doublons and interactif:
            return proposer_corbeille(doublons)
        return 0
    if not a.oui:
        if not interactif:
            print("\nSans terminal : ajoute -y pour ranger sans confirmation.")
            return 1
        if demander(f"\nRanger {len(plan)} fichier(s) dans {DEST} ? [o/n] : ", "on") != "o":
            return 1

    run = time.strftime("%Y%m%d-%H%M%S")
    faits = 0
    for src, dst, _ in plan:
        try:
            deplacer(src, dst)
            journaliser(run, src, dst)
            faits += 1
        except OSError as e:
            print(f"  échec : {src.name} ({e})", file=sys.stderr)
    print(f"\n{faits} fichier(s) rangé(s) dans {DEST}. Annuler : classer --annuler")
    if doublons and interactif:
        return proposer_corbeille(doublons)
    return 0 if faits == len(plan) else 1


def proposer_corbeille(doublons):
    print(f"\n{len(doublons)} fichier(s) sont des copies exactes de fichiers déjà rangés :")
    for src, dst in doublons[:8]:
        print(f"  {src.name}  =  {dst.parent.name}/{dst.name}")
    if demander("Les mettre à la corbeille ? [o/n] : ", "on") == "o":
        for src, _ in doublons:
            subprocess.run(["gio", "trash", str(src)], check=False)
        print("Mis à la corbeille (récupérables).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
