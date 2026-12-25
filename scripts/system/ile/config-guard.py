#!/usr/bin/env python3
"""config-guard.py — protège les fichiers d'état de l'île (~/.local/state/dynamique-island/*.json), lancé par launch.sh
(via config-guard.sh) avant chaque démarrage de l'île :
  - fichier valide  : instantané daté dans …/dynamique-island/sauvegardes/ (au plus un toutes les 6 h, seulement si le
                      contenu a changé), les 7 plus récents sont gardés par fichier ;
  - fichier corrompu : il est mis de côté (« .corrompu-DATE ») et remplacé par le dernier instantané valide ; sans
                      instantané, l'île repart des valeurs d'origine ; une notification critique le dit au démarrage de
                      l'île (via guard-alert.txt lu par DisplayWatch.qml).
Purge aussi, une fois par démarrage, les sauvegardes de ~/.config/.avant de plus de 30 jours (journal : guard.log).
Restaurer à la main : cp ~/.local/state/dynamique-island/sauvegardes/flags.json.<date> ~/.local/state/dynamique-island/flags.json

Un seul processus (25/12/2026) : l'ancienne version en bash lançait un python3 par fichier pour valider le JSON, plus
ls/stat/cmp à chaque fois, soit ~1,2 s avant chaque démarrage de l'île (13 fichiers) ; celle-ci prend quelques dizaines
de millisecondes, avec le même comportement.
"""
import filecmp, glob, json, os, shutil, subprocess, time

KEEP = 7
SIX_HEURES = 21600


def valide(chemin):
    try:
        with open(chemin, encoding="utf-8") as f:
            json.load(f)
        return True
    except (OSError, ValueError):
        return False


def par_date(motif):
    """Fichiers du motif, du plus récent au plus ancien (comme ls -1t)."""
    noms = []
    for p in glob.glob(motif):
        try:
            noms.append((os.stat(p).st_mtime, p))
        except OSError:
            pass
    noms.sort(key=lambda x: (-x[0], x[1]))
    return [p for _, p in noms]


def supprimer(p):
    try:
        if os.path.isdir(p) and not os.path.islink(p):
            shutil.rmtree(p, ignore_errors=True)
        else:
            os.unlink(p)
    except OSError:
        pass


def main():
    etat = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local/state")
    d = os.path.join(etat, "dynamique-island")
    b = os.path.join(d, "sauvegardes")
    if not os.path.isdir(d):
        return
    os.makedirs(b, exist_ok=True)
    maintenant = time.time()
    stamp = time.strftime("%Y%m%d-%H%M%S")
    restaures = []

    for f in sorted(glob.glob(os.path.join(d, "*.json"))):
        if not os.path.isfile(f):
            continue
        n = os.path.basename(f)
        try:
            if os.path.getsize(f) == 0:
                continue
        except OSError:
            continue
        motif = os.path.join(b, glob.escape(n) + ".*")
        if valide(f):
            copies = par_date(motif)
            dernier = copies[0] if copies else ""
            try:
                vieux = dernier and maintenant - os.stat(dernier).st_mtime > SIX_HEURES
                if not dernier or (vieux and not filecmp.cmp(f, dernier, shallow=False)):
                    shutil.copyfile(f, os.path.join(b, f"{n}.{stamp}"))
            except OSError:
                pass
            for vieux_fichier in par_date(motif)[KEEP:]:
                supprimer(vieux_fichier)
        else:
            try:
                os.replace(f, os.path.join(d, f"{n}.corrompu-{stamp}"))
            except OSError:
                pass
            for cand in par_date(motif):
                if valide(cand):
                    try:
                        shutil.copyfile(cand, f)
                        restaures.append(n)
                    except OSError:
                        pass
                    break
            if not os.path.isfile(f):
                restaures.append(f"{n} (valeurs d'origine)")

    # anciens fichiers « corrompu » : on n'en garde que 3
    for vieux_fichier in par_date(os.path.join(d, "*.corrompu-*"))[3:]:
        supprimer(vieux_fichier)

    # Sauvegardes manuelles « avant modification » (~/.config/.avant) : on ne garde que les 30 derniers jours
    # (demande du 14/11/2026). Même règle que « find -mtime +30 » : au moins 31 jours pleins.
    a = os.path.join(os.path.expanduser("~"), ".config/.avant")
    if os.path.isdir(a):
        try:
            entrees = sorted(os.scandir(a), key=lambda e: e.name)
        except OSError:
            entrees = []
        for e in entrees:
            try:
                age = (maintenant - e.stat(follow_symlinks=False).st_mtime) // 86400
            except OSError:
                continue
            if age > 30:
                try:
                    with open(os.path.join(d, "guard.log"), "a", encoding="utf-8") as j:
                        j.write(f"{time.strftime('%F')} purge {e.path}\n")
                except OSError:
                    pass
                supprimer(e.path)

    if restaures:
        liste = " ".join(restaures)
        # L'île (qui reçoit les notifications) n'est pas encore lancée : on laisse un mot que DisplayWatch.qml affichera
        # en critique au démarrage (guard-alert.txt, effacé après lecture) ; notify-send reste pour les autres démons.
        try:
            with open(os.path.join(d, "guard-alert.txt"), "a", encoding="utf-8") as j:
                j.write(f"{time.strftime('%d/%m %H:%M')} — {liste} corrompu : restauré depuis la dernière sauvegarde "
                        "valide (ou valeurs d'origine s'il n'y en avait pas).\n")
        except OSError:
            pass
        try:
            subprocess.Popen(["notify-send", "-u", "normal", "-a", "Île", "-i", "dialog-warning-symbolic",
                              "Réglage corrompu, restauré", liste],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=True)
        except OSError:
            pass


if __name__ == "__main__":
    main()
