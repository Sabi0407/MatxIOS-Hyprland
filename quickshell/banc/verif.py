#!/usr/bin/env python3
# Garde-fou du banc d'essai : dit si un composant de l'île peut s'afficher dans le banc sans démarrer une 2e copie d'un
# service actif de l'île (agent polkit, notifications, raccourcis globaux, filtre de nuit, écrans, montages…).
#   verif.py ILE FICHIER.qml [--quiet]   → code 0 = sûr, 1 = refusé (raison et chaîne de dépendances affichées)
#   verif.py ILE --tout                  → liste des composants et surfaces sûrs / refusés
# Méthode : on suit les types utilisés (`Nom {`) et les singletons lus (`Nom.`) de fichier en fichier, commentaires et
# chaînes retirés. Un singleton n'est accepté que s'il est dans SURS (relus à la main : ils ne lancent rien tout seuls).
# Un composant qui lance lui-même un processus au chargement (`running: true`) est refusé ; un composant qui lance des
# commandes au clic (execDetached) est signalé : dans le banc, ces boutons agissent pour de vrai.
import os
import re
import sys

SURS = {
    # purs (aucun processus, aucune écriture) — vérifiés le 23/12/2026
    "Activity", "AudioApps", "Beat", "CcLayout", "Config", "DndHold", "DockPins", "Dyn", "KbdBacklight", "LauncherCtl",
    "LockKeys", "MaterialGlyphs", "MicUse", "Modes", "Motion", "NetSpeed", "OsdMsg", "Presentation", "SettingsHint",
    "Surfaces", "Theme", "WindowActivity",
    # actifs seulement sur action (réglages au clic), lecture seule sinon ; Flags écrit dans la copie d'état du banc
    "Flags", "Ui", "Walls",
    # relais IPC interne (24/12/2026) : n'agit qu'au clic ; sans île branchée il retombe sur qs ipc, comme avant
    "IleBus",
}
# Remplacés dans la copie du banc par une version inerte (bouchons/<Nom>.qml) : ils comptent donc comme sûrs.
BOUCHONS = {"AlbumAccent"}
DOSSIERS = ["components", "surfaces", "."]


def nettoyer(t):
    t = re.sub(r"/\*.*?\*/", "", t, flags=re.S)
    t = re.sub(r"//[^\n]*", "", t)
    t = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', t)
    t = re.sub(r"'(?:[^'\\\n]|\\.)*'", "''", t)
    return t


def index(ile):
    types, singletons = {}, {}
    for d in DOSSIERS:
        p = os.path.join(ile, d)
        for f in os.listdir(p):
            if f.endswith(".qml") and f[0].isupper():
                types[f[:-4]] = os.path.join(p, f)
    sp = os.path.join(ile, "Singletons")
    for f in os.listdir(sp):
        if f.endswith(".qml"):
            singletons[f[:-4]] = os.path.join(sp, f)
    return types, singletons


def analyser(ile, depart):
    types, singletons = index(ile)
    vus, pile = {}, [(depart, [os.path.basename(depart)[:-4]])]
    refus, alertes = [], []
    while pile:
        f, chaine = pile.pop()
        if f in vus:
            continue
        vus[f] = chaine
        t = nettoyer(open(f, encoding="utf-8").read())
        nom = os.path.basename(f)[:-4]
        est_singleton = os.path.dirname(f).endswith("Singletons")
        if est_singleton and nom in BOUCHONS:
            continue
        if est_singleton and nom not in SURS:
            refus.append((nom, chaine))
            continue
        if re.search(r"\bProcess\s*\{[^{}]*?\brunning\s*:\s*true", t, flags=re.S) and not est_singleton:
            refus.append((nom + " (lance un processus au chargement)", chaine))
        if "execDetached" in t and not est_singleton:
            alertes.append((nom, chaine))
        for n in set(re.findall(r"\b([A-Z]\w*)\s*\{", t)):
            if n in types and types[n] != f:
                pile.append((types[n], chaine + [n]))
        for n in set(re.findall(r"\b([A-Z]\w*)\.", t)):
            if n in singletons:
                pile.append((singletons[n], chaine + [n]))
    return refus, alertes


def main():
    if len(sys.argv) < 3:
        print(__doc__ if __doc__ else "usage : verif.py ILE FICHIER.qml | --tout")
        return 2
    ile = os.path.abspath(sys.argv[1])
    if sys.argv[2] == "--tout":
        types, _ = index(ile)
        ok, ko = [], []
        for n, f in sorted(types.items()):
            r, _ = analyser(ile, f)
            (ko if r else ok).append(n)
        print(f"Sûrs ({len(ok)}) : " + " ".join(ok))
        print(f"\nRefusés ({len(ko)}) : " + " ".join(ko))
        if "--causes" in sys.argv:
            from collections import Counter
            c = Counter()
            for n in ko:
                r, _ = analyser(ile, types[n])
                for nom in {x for x, _ in r}:
                    c[nom] += 1
            print("\nCauses de refus les plus fréquentes : " + ", ".join(f"{k} ({v})" for k, v in c.most_common(15)))
        return 0
    f = os.path.abspath(sys.argv[2])
    refus, alertes = analyser(ile, f)
    quiet = "--quiet" in sys.argv
    if refus:
        print("Refusé : ce composant démarrerait un service actif de l'île en double.")
        for nom, chaine in refus[:6]:
            print(f"  {nom}  ←  " + " → ".join(chaine))
        return 1
    if alertes and not quiet:
        noms = sorted({n for n, _ in alertes})
        print("Attention : dans le banc, ces éléments lancent de vraies commandes au clic : " + ", ".join(noms))
    return 0


if __name__ == "__main__":
    sys.exit(main())
