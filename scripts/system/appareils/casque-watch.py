#!/usr/bin/env python3
"""casque-watch.py — casque filaire (prise jack de la carte son interne).

  * branché / débranché : lu dans ALSA (« Headphone Jack », « Headset Mic Phantom Jack » = casque AVEC micro), donc valable quelle que
    soit la sortie active (le profil HDMI n'a aucune sortie analogique et PulseAudio garde le port casque « unknown ») ;
  * à chaque branchement / débranchement : audio-hdmi-auto-switch.sh auto choisit la sortie (casque du PC, écran HDMI ou
    haut-parleurs) et le micro (casque ou intégré) et envoie la notification ;
  * micro : activé au branchement, coupé au débranchement (toutes les sources, rnnoise compris) ;
  * débranché : pause de tous les lecteurs MPRIS (Spotify, mpv, Firefox…) ;
  * LIMIT % : seuil d'alerte (curseur de volume rouge dans l'île au-delà) ;
  * état pour l'île : ~/.cache/dynamique-island/casque.json
    { "plugged": bool, "mic": bool, "vol": int, "limit": int }

Service utilisateur : casque-watch.service.
"""
import json
import os
import select
import subprocess
import time

LIMIT = 80
STATE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")),
                     "dynamique-island", "casque.json")
LOG = os.path.join(os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")), "casque-watch.log")
ENV = dict(os.environ, LC_ALL="C")


def log(msg):
    with open(LOG, "a") as f:
        f.write(time.strftime("%F %T ") + msg + "\n")


def pactl_json(what):
    try:
        out = subprocess.run(["pactl", "-f", "json", "list", what], capture_output=True, text=True, env=ENV).stdout
        return json.loads(out)
    except Exception:
        return []


def internal(nodes):
    return [n for n in nodes if "pci-" in n.get("name", "") and not n["name"].endswith(".monitor")]


def avail(node, port):
    for p in node.get("ports", []):
        if p["name"] == port:
            return p.get("availability", "")
    return None


SWITCH = os.path.expanduser("~/.config/Scripts/system/appareils/audio-hdmi-auto-switch.sh")
TEST_LOCK = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "test-micro.lock")
_card = None


def jacks():
    """(casque dans la prise, micro du casque) lus dans ALSA ; None si la carte n'a pas de prise détectable."""
    global _card
    cards = [_card] if _card is not None else range(4)
    for n in cards:
        try:
            out = subprocess.run(["amixer", "-c", str(n), "contents"], capture_output=True, text=True, env=ENV).stdout
        except Exception:
            return None
        if "Headphone Jack" not in out:
            continue
        _card = n
        state, name = {}, None
        for line in out.splitlines():
            if "name='" in line:
                name = line.split("name='", 1)[1].split("'", 1)[0]
            elif name and ": values=" in line:
                state[name] = line.strip().endswith("=on")
        hp = state.get("Headphone Jack", False)
        return hp, hp and state.get("Headset Mic Phantom Jack", False)
    return None


def read_state():
    sinks, sources = internal(pactl_json("sinks")), internal(pactl_json("sources"))
    sink = sinks[0] if sinks else None
    src = sources[0] if sources else None
    plugged = False
    vol = 0
    jk = jacks()
    if jk is not None:
        plugged, jack_mic = jk
    else:
        jack_mic = False
        if sink:
            spk = avail(sink, "analog-output-speaker")
            plugged = spk == "not available" or (spk is None and sink.get("active_port", "").endswith("headphones"))
    if sink:
        vals = [int(v["value_percent"].rstrip("%")) for v in sink.get("volume", {}).values()]
        vol = max(vals) if vals else 0
    mic = jack_mic if jk is not None else (bool(src) and avail(src, "analog-input-headset-mic") == "available")
    return sink, src, plugged, mic, vol


def mismatch(sink, src, plugged, mic):
    """Vrai si la sortie ou le micro actifs ne vont pas avec ce qui est branché."""
    if sink:
        port = sink.get("active_port", "")
        if plugged and port != "analog-output-headphones":
            return True
        if not plugged and port == "analog-output-headphones":
            return True
    if src:
        want = "analog-input-headset-mic" if mic else "analog-input-internal-mic"
        if src.get("active_port") != want and avail(src, want) is not None:
            return True
    return False


def route():
    log("routage audio (casque=%s)" % ("oui" if _card is not None else "?"))
    try:
        subprocess.run([SWITCH, "auto"], capture_output=True, env=dict(os.environ, LC_ALL="C"), timeout=30)
    except Exception as e:
        log("routage : " + str(e))


def sources_micro():
    """Noms de toutes les sources de micro (matériel + filtre rnnoise), sans les « monitor »."""
    out = subprocess.run(["pactl", "list", "short", "sources"], capture_output=True, text=True, env=ENV).stdout
    return [l.split("\t")[1] for l in out.splitlines() if "\t" in l and not l.split("\t")[1].endswith(".monitor")]


def sync_micro(plugged, handled, only_new=False):
    """Micro actif quand le casque est branché, coupé quand il est débranché. Une source apparue plus tard (rnnoise au
    démarrage) reçoit aussi l'état courant ; entre deux changements de prise, le réglage manuel de l'utilisateur est respecté."""
    try:
        for name in sources_micro():
            if only_new and name in handled:
                continue
            subprocess.run(["pactl", "set-source-mute", name, "0" if plugged else "1"], capture_output=True, env=ENV)
            handled.add(name)
        log("micro %s (casque %s)" % ("activé" if plugged else "coupé", "branché" if plugged else "débranché"))
    except Exception as e:
        log("micro : " + str(e))


def pause_players():
    try:
        names = subprocess.run(["busctl", "--user", "--json=short", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                                "org.freedesktop.DBus", "ListNames"], capture_output=True, text=True).stdout
        for n in json.loads(names)["data"][0]:
            if n.startswith("org.mpris.MediaPlayer2."):
                subprocess.run(["busctl", "--user", "call", n, "/org/mpris/MediaPlayer2",
                                "org.mpris.MediaPlayer2.Player", "Pause"], capture_output=True)
                log("pause " + n)
    except Exception as e:
        log("pause : " + str(e))


def write_state(st):
    # Écriture EN PLACE (pas de remplacement par renommage) : le fichier
    # garde le même inode, sinon le watcher de l'île (inotify sur l'inode)
    # perd le fichier après le premier changement et n'affiche plus les
    # mises à jour suivantes (logo casque resté affiché après débranchement
    # jusqu'à un redémarrage de l'île — corrigé le 15/10/2026).
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    data = json.dumps(st).encode()
    with open(STATE, "r+b") if os.path.exists(STATE) else open(STATE, "wb") as f:
        f.seek(0)
        f.write(data)
        f.truncate()
        f.flush()
        os.fsync(f.fileno())


def main():
    prev = None
    last_route = 0.0
    backoff = 2.0
    proc = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, env=ENV)
    fd = proc.stdout.fileno()
    first = True
    handled = set()
    while True:
        if not first:
            # Attend un évènement PulseAudio, au plus 1,5 s : la prise jack ne déclenche pas toujours d'évènement (port « unknown »),
            # on relit donc la prise (un seul appel amixer, quelques ms) à chaque tour.
            ready, _, _ = select.select([fd], [], [], 1.5)
            if ready:
                data = os.read(fd, 65536)
                if not data:
                    break
                text = data.decode("utf-8", "replace")
                # Pas « 'new' on » tout court : chaque `pactl list` de read_state crée un client PipeWire (« 'new' on client »),
                # ce qui relançait read_state en boucle (~8 % d'un cœur en continu, wireplumber et pipewire-pulse saturés).
                if not any(k in text for k in ("'change' on sink", "'change' on source", "'change' on card",
                                               "'new' on sink", "'new' on source", "'new' on card")):
                    continue
                time.sleep(0.15)
            else:
                jk = jacks()
                if jk is None or (prev is not None and jk == (prev["plugged"], prev["mic"])):
                    continue
        first = False
        sink, src, plugged, mic, vol = read_state()
        if prev is not None and prev["plugged"] and not plugged:
            log("casque débranché")
            pause_players()
        if plugged and prev is not None and not prev["plugged"]:
            log("casque branché")
        # Sortie et micro : le script choisit selon la prise (casque du PC, écran HDMI ou haut-parleurs). Relancé quand la prise change,
        # ou quand la sortie / le micro actifs ne correspondent plus à la prise (au démarrage, après une mise en veille…).
        # Pendant « Tester le micro » (verrou) on ne touche à rien : le test change lui-même le port du micro.
        if not os.path.exists(TEST_LOCK):
            changed = prev is not None and (prev["plugged"] != plugged or prev["mic"] != mic)
            wrong = mismatch(sink, src, plugged, mic)
            if changed or wrong:
                now = time.time()
                if changed or now - last_route > backoff:
                    # Un écart qui persiste après un routage (profil indisponible…) : on ne réessaie que toutes les 30 s.
                    backoff = 30.0 if (wrong and not changed and now - last_route < 60) else 2.0
                    last_route = now
                    route()
                    sink, src, plugged, mic, vol = read_state()
        if not os.path.exists(TEST_LOCK):
            if prev is None or prev["plugged"] != plugged:
                sync_micro(plugged, handled)
            elif any(n not in handled for n in sources_micro()):
                sync_micro(plugged, handled, only_new=True)
        st = {"plugged": plugged, "mic": mic, "vol": vol, "limit": LIMIT}
        if st != prev:
            write_state(st)
        prev = st


if __name__ == "__main__":
    main()
