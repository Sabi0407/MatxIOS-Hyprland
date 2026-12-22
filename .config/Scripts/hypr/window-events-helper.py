#!/usr/bin/env python3
# Assistant « une action à la fois » appelé par l'île (Singletons/WindowEvents.qml), qui remplace les deux démons
# window-events-daemon.py et scratchpad-autohide.py : c'est maintenant Quickshell qui écoute les événements Hyprland
# et lance ce script pour chaque action. La logique reste celle des anciens démons (importés tels quels).
#
#   opened ADRESSE ESPACE CLASSE   fenêtre ouverte : retient sa commande de relance, sort une appli ordinaire d'un scratchpad
#   closed ADRESSE                 fenêtre fermée : mémorise « annuler fermeture » (scratchpad ou fenêtre normale)
#   urgent ADRESSE                 lien ouvert dans un navigateur déjà ouvert : ferme le scratchpad et amène le navigateur
#   autohide                       masque un scratchpad dès que le focus le quitte
#   reap                           ferme les scratchpads oubliés (Réglages › Scratchpad)
#   prime                          retient les fenêtres déjà ouvertes (au démarrage de l'île)
import glob
import importlib.util
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, filename))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


wed = load("window_events_daemon", "window-events-daemon.py")
sah = load("scratchpad_autohide", "scratchpad-autohide.py")

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "hypr")
# Mémoire temporaire (tmpfs, vidée à la déconnexion) : hors du cache, qu'un nettoyage peut vider en cours de session.
MEM = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or CACHE, "winmem")
SHOWN = os.path.join(CACHE, "scratch-shown.json")
HIDDEN = os.path.join(CACHE, "scratch-hidden.json")
os.makedirs(MEM, exist_ok=True)


def mem_path(addr):
    return os.path.join(MEM, addr.replace("/", "_") + ".json")


def mem_save(addr, cls, pid, cmd):
    try:
        with open(mem_path(addr), "w") as f:
            json.dump({"cls": cls, "pid": pid, "cmd": cmd}, f)
    except Exception:
        pass


def mem_load(addr):
    try:
        with open(mem_path(addr)) as f:
            return json.load(f)
    except Exception:
        return {}


def remember(addr, cls):
    pid = wed.get_pid_for_address(addr)
    cmd = wed.launch_cmd(pid, cls) if pid else None
    mem_save(addr, cls, pid, cmd)


def ensure_entries():
    """Complète la mémoire des fenêtres déjà ouvertes qui n'en ont pas (jamais de suppression : une fenêtre qui vient de
    se fermer doit garder son entrée jusqu'à ce que cmd_closed l'ait lue)."""
    for c in wed.hctl_json("clients") or []:
        addr, pid, cls = c.get("address"), c.get("pid"), c.get("class")
        if addr and cls and pid and not os.path.exists(mem_path(addr)):
            mem_save(addr, cls, pid, wed.launch_cmd(pid, cls))


def cmd_opened(addr, ws, cls):
    remember(addr, cls)
    ensure_entries()
    time.sleep(0.15)
    wed.eject_from_scratchpad(addr, ws, cls)


def cmd_closed(addr):
    m = mem_load(addr)
    try:
        os.remove(mem_path(addr))
    except OSError:
        pass
    cls, pid, cmd = m.get("cls"), m.get("pid"), m.get("cmd")
    ensure_entries()
    app = wed.CLASS_TO_APP.get(cls or "")
    if app:
        # Une appli de scratchpad réduite dans la zone de notification ferme aussi une fenêtre sans quitter : on
        # n'enregistre que si le processus a vraiment disparu.
        time.sleep(2.0)
        if pid and os.path.exists(f"/proc/{pid}"):
            return
        try:
            with open(wed.LAST_CLOSED_FILE, "w") as f:
                f.write(app)
        except Exception:
            pass
    elif cmd:
        wed.write_last_closed_window(cmd)


def load_json(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return default


def save_json(path, data):
    try:
        with open(path, "w") as f:
            json.dump(data, f)
    except Exception:
        pass


def cmd_autohide():
    sah.shown_at.update(load_json(SHOWN, {}))
    sah.check()
    save_json(SHOWN, sah.shown_at)


def cmd_reap():
    sah.hidden_since.update(load_json(HIDDEN, {}))
    sah.reap()
    save_json(HIDDEN, sah.hidden_since)


def cmd_prime():
    clients = wed.hctl_json("clients") or []
    live = set()
    for c in clients:
        addr = c.get("address")
        if not addr:
            continue
        live.add(mem_path(addr))
        if not os.path.exists(mem_path(addr)):
            pid, cls = c.get("pid"), c.get("class")
            mem_save(addr, cls, pid, wed.launch_cmd(pid, cls) if pid else None)
    for p in glob.glob(os.path.join(MEM, "*.json")):
        if p not in live:
            try:
                os.remove(p)
            except OSError:
                pass


def main():
    a = sys.argv[1:]
    if not a:
        return
    c = a[0]
    if c == "opened" and len(a) >= 4:
        cmd_opened(a[1], a[2], a[3])
    elif c == "closed" and len(a) >= 2:
        cmd_closed(a[1])
    elif c == "urgent" and len(a) >= 2:
        wed.browser_activated(a[1])
    elif c == "autohide":
        cmd_autohide()
    elif c == "reap":
        cmd_reap()
    elif c == "prime":
        cmd_prime()


if __name__ == "__main__":
    main()
