#!/usr/bin/env python3
# Masque automatiquement un scratchpad (Spotify, Telegram, Signal, Notes,
# Terminal, Proton Pass, LocalSend, qBittorrent) dès que le focus le quitte :
# clic sur une autre fenêtre, changement de workspace ou de moniteur.
# Exceptions : le focus reste dans le même scratchpad (ex. boîte de dialogue
# d'une app), et Jellysync (special:jellyfin), qui s'affiche seul sans focus.
# Remplace l'ancienne version bash : elle dépendait de socat (absent) et de
# `hyprctl dispatch`, cassé sur cette config Lua.

import json
import os
import socket
import subprocess
import threading
import time

MANAGED = {"signal", "telegram", "spotify", "terminal",
           "protonpass", "localsend", "qbittorrent"}
DEBOUNCE = 0.25  # laisse le focus se stabiliser (ouverture d'un scratchpad)
GRACE = 1.0      # délai après l'affichage d'un scratchpad avant de pouvoir le masquer

lock = threading.Lock()
timer = None
shown_at = {}


def hctl_json(*args):
    try:
        out = subprocess.run(["hyprctl", "-j", *args], capture_output=True,
                             text=True, timeout=3).stdout
        return json.loads(out) if out.strip() else None
    except Exception:
        return None


def toggle(name):
    subprocess.run(["hyprctl", "eval",
                    f"local d = hl.dsp.workspace.toggle_special('{name}'); hl.dispatch(d)"],
                   capture_output=True, timeout=3)


def check():
    monitors = hctl_json("monitors") or []
    visible = {m.get("specialWorkspace", {}).get("name", "") for m in monitors}
    visible = {v[8:] for v in visible if v.startswith("special:")} & MANAGED
    now = time.time()
    for name in list(shown_at):
        if name not in visible:
            del shown_at[name]
    if not visible:
        return
    win = hctl_json("activewindow") or {}
    active_ws = (win.get("workspace") or {}).get("name", "")
    for name in visible:
        shown_at.setdefault(name, now)
        if active_ws == f"special:{name}":
            continue
        if now - shown_at[name] < GRACE:
            continue
        toggle(name)


# ── Fermeture des scratchpads oubliés (Réglages › Scratchpad) ────────────
# Une appli de scratchIdleApps cachée depuis scratchIdleMin minutes est
# fermée (SIGTERM) pour rendre sa RAM ; window-events-daemon.py note sa
# fermeture, Super+H la relance donc comme d'habitude. Jamais une appli
# préchargée (scratchPreload : elle doit rester prête), ni Spotify en lecture.
FLAGS = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                     "dynamique-island/flags.json")
SPECIAL = {"spotify": "spotify", "telegram": "telegram", "signal": "signal",
           "proton-pass": "protonpass", "localsend": "localsend", "terminal": "terminal"}
hidden_since = {}


def flag_list(flags, key, default):
    try:
        return json.loads(flags.get(key, default))
    except Exception:
        return json.loads(default)


def busy(app):
    if app != "spotify":
        return False
    out = subprocess.run(["playerctl", "-p", "spotify", "status"], capture_output=True, text=True).stdout
    return out.strip() == "Playing"


def reap():
    try:
        with open(FLAGS) as f:
            flags = json.load(f)
    except Exception:
        return
    minutes = int(flags.get("scratchIdleMin", 0) or 0)
    keep = set(flag_list(flags, "scratchPreload", '["signal","proton-pass"]'))
    apps = [a for a in flag_list(flags, "scratchIdleApps", "[]") if a in SPECIAL and a not in keep]
    monitors = hctl_json("monitors") or []
    visible = {(m.get("specialWorkspace") or {}).get("name", "") for m in monitors}
    clients = hctl_json("clients") or []
    now = time.time()
    for app in SPECIAL:
        ws = "special:" + SPECIAL[app]
        wins = [c for c in clients if (c.get("workspace") or {}).get("name") == ws]
        if not wins or ws in visible:
            hidden_since.pop(app, None)
            continue
        since = hidden_since.setdefault(app, now)
        if minutes <= 0 or app not in apps or now - since < minutes * 60 or busy(app):
            continue
        for pid in {c.get("pid") for c in wins if c.get("pid")}:
            try:
                os.kill(pid, 15)
            except OSError:
                pass
        hidden_since.pop(app, None)


def reaper():
    while True:
        try:
            reap()
        except Exception:
            pass
        time.sleep(60)


def schedule():
    global timer
    with lock:
        if timer:
            timer.cancel()
        timer = threading.Timer(DEBOUNCE, check)
        timer.daemon = True
        timer.start()


def main():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    rt = os.environ.get("XDG_RUNTIME_DIR")
    if not sig or not rt:
        return
    path = f"{rt}/hypr/{sig}/.socket2.sock"
    if not os.path.exists(path):
        return
    threading.Thread(target=reaper, daemon=True).start()
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.connect(path)
    buf = b""
    while True:
        data = s.recv(4096)
        if not data:
            return
        buf += data
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            ev = line.split(b">>", 1)[0]
            if ev in (b"activewindowv2", b"activewindow", b"focusedmon",
                      b"workspacev2", b"activespecialv2"):
                schedule()


if __name__ == "__main__":
    main()
