#!/usr/bin/env python3
"""media-exclusif.py — un seul média à la fois.

Dès qu'un lecteur MPRIS (Spotify, Jellyfin, mpv, Firefox, Brave…) passe en lecture, tous les autres
lecteurs qui jouent encore sont mis en pause. Rien n'est relancé ensuite : on reprend à la main.
Exception : un lecteur silencieux n'est jamais mis en pause et ne met rien en pause non plus : un Spotify muet
continue de tourner à côté d'une vidéo. Silencieux = volume 0, flux muet, pas de son du tout, ou bouton muet
du lecteur (détecté en écoutant le flux, qui ne sort alors que du silence).

Écoute `playerctl --all-players --follow status` (un évènement par changement d'état).
Service utilisateur : media-exclusif.service. Journal : ~/.local/state/media-exclusif.log
Test de la logique sans lecteur : media-exclusif.py --selftest
"""
import array
import os
import select
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

LOG = os.path.join(os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")), "media-exclusif.log")


def log(msg):
    with open(LOG, "a") as f:
        f.write(time.strftime("%F %T ") + msg + "\n")


def a_mettre_en_pause(declencheur, etats, silencieux=()):
    """Instances à pauser quand `declencheur` démarre. `etats` = {instance: statut}.
    Les lecteurs de `silencieux` (volume 0 ou muet) sont épargnés."""
    return [p for p, st in etats.items() if p != declencheur and st == "Playing" and p not in silencieux]


# Noms audio que prend chaque lecteur, et lecteurs dont l'absence de flux veut bien dire « aucun son »
ALIAS = {"brave": ("brave", "chromium")}
CONNUS = {"brave", "chromium", "firefox", "mpv", "spotify", "jellyfindesktop"}


def norm(s):
    return "".join(c for c in s.lower() if c.isalnum())


def lire_flux(texte):
    """Flux de lecture tirés de `pactl list sink-inputs` : index, noms, coupé (muet ou 0 %), en pause (corked)."""
    flux, f = [], None
    for ligne in texte.splitlines():
        l = ligne.strip()
        if l.startswith("Sink Input #"):
            f = {"idx": l.split("#")[1], "pid": "", "noms": [], "coupe": False, "corked": False}
            flux.append(f)
        elif f is None:
            continue
        elif l.startswith("Corked:"):
            f["corked"] = l.endswith("yes")
        elif l.startswith("Mute:"):
            f["coupe"] = f["coupe"] or l.endswith("yes")
        elif l.startswith("Volume:"):
            pcts = [int(x.split("%")[0].split("/")[-1]) for x in l.split(",") if "%" in x]
            f["coupe"] = f["coupe"] or (bool(pcts) and max(pcts) == 0)
        elif l.startswith("application.process.id ="):
            f["pid"] = l.split("=", 1)[1].strip().strip('"')
        elif l.startswith(("application.name =", "application.process.binary =")):
            f["noms"].append(norm(l.split("=", 1)[1]))
    return flux


def pid_mpris(inst):
    """Processus qui possède le nom MPRIS du lecteur."""
    out = subprocess.run(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                          "GetConnectionUnixProcessID", "s", f"org.mpris.MediaPlayer2.{inst}"], capture_output=True, text=True).stdout.split()
    return out[-1] if out else ""


def flux_de(base, pid=""):
    """Flux en cours de lecture du lecteur `base` (nom MPRIS normalisé), du processus `pid` s'il en a."""
    out = subprocess.run(["pactl", "list", "sink-inputs"], capture_output=True,
                         text=True, env={**os.environ, "LC_ALL": "C"}).stdout
    cles = ALIAS.get(base, (base,))
    memes = [f for f in lire_flux(out) if not f["corked"]
             and any(len(n) >= 3 and (c in n or n in c) for n in f["noms"] for c in cles)]
    siens = [f for f in memes if pid and f["pid"] == pid]
    # mpv joue depuis son propre processus : les flux des autres fenêtres mpv ne comptent pas.
    return siens if siens or base == "mpv" else memes


def a_du_signal(idx, duree=2.0):
    """Écoute le flux (jamais enregistré) : False seulement s'il n'envoie que du silence pendant `duree`.
    Si la mesure est impossible, le flux est considéré audible."""
    proc = subprocess.Popen(
        ["parec", f"--monitor-stream={idx}", "--raw", "--format=float32le", "--rate=8000", "--channels=1",
         "--latency-msec=100", "--property=stream.capture.sink=true", "--property=media.name=media-exclusif"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    reste, recu, fin = b"", False, time.monotonic() + duree
    try:
        while (delai := fin - time.monotonic()) > 0:
            if not select.select([proc.stdout], [], [], delai)[0]:
                break
            bloc = os.read(proc.stdout.fileno(), 65536)
            if not bloc:
                break
            reste += bloc
            n = len(reste) // 4 * 4
            ech, reste = array.array("f", reste[:n]), reste[n:]
            recu = recu or len(ech) > 0
            if any(abs(x) > 1e-7 for x in ech):
                return True
    finally:
        proc.kill()
        proc.wait()
    return not recu


def est_silencieux(inst):
    """Volume MPRIS à 0, flux muet ou à 0 %, aucun flux, ou flux qui ne sort que du silence (bouton muet du lecteur)."""
    vol = subprocess.run(["playerctl", "-p", inst, "volume"], capture_output=True, text=True).stdout.strip()
    try:
        if float(vol) <= 0.001:
            return True
    except ValueError:
        pass
    base, pid = norm(inst.split(".")[0]), pid_mpris(inst)
    fin = time.monotonic() + 1.5                  # le flux peut apparaître après le passage en lecture
    while not (flux := flux_de(base, pid)) and time.monotonic() < fin:
        time.sleep(0.2)
    if not flux:
        return base in CONNUS
    return not any(a_du_signal(f["idx"]) for f in flux if not f["coupe"])


def silencieux_actuels(etats):
    """Instances en lecture qui ne produisent aucun son."""
    joue = [i for i, st in etats.items() if st == "Playing"]
    with ThreadPoolExecutor(max_workers=8) as ex:
        return {i for i, muet in zip(joue, ex.map(est_silencieux, joue)) if muet}


def etats_actuels():
    out = subprocess.run(["playerctl", "-a", "status", "--format", "{{playerInstance}}|{{status}}"],
                         capture_output=True, text=True).stdout
    etats = {}
    for ligne in out.splitlines():
        if "|" in ligne:
            p, st = ligne.rsplit("|", 1)
            etats[p] = st
    return etats


def main():
    proc = subprocess.Popen(["playerctl", "-a", "--follow", "status", "--format", "{{playerInstance}}|{{status}}"],
                            stdout=subprocess.PIPE, text=True, bufsize=1)
    for ligne in proc.stdout:
        ligne = ligne.strip()
        if "|" not in ligne:
            continue
        inst, st = ligne.rsplit("|", 1)
        if st != "Playing":
            continue
        etats = etats_actuels()
        muets = silencieux_actuels(etats)
        if inst in muets or etats.get(inst) != "Playing":
            continue
        for autre in a_mettre_en_pause(inst, etats, muets):
            subprocess.run(["playerctl", "-p", autre, "pause"], capture_output=True)
            log(f"{inst} joue : pause de {autre}")
    return proc.wait()


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        assert a_mettre_en_pause("jellyfin", {"spotify": "Playing", "jellyfin": "Playing", "mpv": "Paused"}) == ["spotify"]
        assert a_mettre_en_pause("spotify", {"spotify": "Playing"}) == []
        assert a_mettre_en_pause("mpv", {"firefox.instance1": "Playing", "spotify": "Playing", "mpv": "Playing"}) == ["firefox.instance1", "spotify"]
        assert a_mettre_en_pause("jellyfin", {"spotify": "Playing", "jellyfin": "Playing"}, {"spotify"}) == []
        assert a_mettre_en_pause("mpv", {"firefox": "Playing", "spotify": "Playing", "mpv": "Playing"}, {"spotify"}) == ["firefox"]
        f = lire_flux("Sink Input #7\n Corked: no\n Mute: no\n Volume: a: 0 / 0% / -inf dB\n application.name = \"Spotify\"\n")
        assert f == [{"idx": "7", "pid": "", "noms": ["spotify"], "coupe": True, "corked": False}]
        print("selftest ok")
        sys.exit(0)
    sys.exit(main())
