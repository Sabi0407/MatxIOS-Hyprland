#!/usr/bin/env python3
# Trois automatisations sur le flux d'evenements Hyprland (meme mecanisme que
# scratchpad-autohide.py, un seul demon pour eviter deux connexions socket) :
#
# 1) "Annuler fermeture" (Super+H / Super+<) : retient le nom de la derniere
#    app de scratchpad fermee (classe -> nom cote scratchpad-comms.sh) dans
#    un fichier d'etat. `scratchpad-comms.sh restore` le relit et rappelle
#    toggle_or_launch, qui relance l'app comme si elle n'avait jamais ete
#    fermee (meme mecanisme que le lancement normal).
#
# 2) Meme touche, pour une fenetre NORMALE (pas scratchpad) : Hyprland ne
#    permet pas de "rouvrir" une fenetre fermee (aucune notion d'undo), donc
#    on relance simplement la meme commande — a l'ouverture, la ligne de
#    commande reelle du process est lue dans /proc/PID/cmdline et gardee en
#    memoire ; a la fermeture, si ce n'etait pas une app de scratchpad
#    (dej a geree par le point 1), cette ligne de commande est ecrite dans
#    LAST_CLOSED_WINDOW_FILE (NUL-separee, un nom de fichier peut contenir
#    a peu pres n'importe quoi) pour que scratchpad-comms.sh restore la
#    relance en secours si rien n'attendait cote scratchpad.
#
# 3) Disposition "code + doc" : quand Firefox et VSCodium se retrouvent tuiles
#    cote a cote sur le meme bureau, VSCodium est redimensionne a 60% de la
#    largeur du moniteur (au lieu du 50/50 par defaut dwindle) — repete a
#    chaque changement de composition du bureau, pas seulement l'ouverture,
#    pour survivre a un deplacement manuel des fenetres.
import json
import shutil
import re
import os
import socket
import subprocess
import threading

# classe (regex simplifiee en set de classes reelles) -> nom cote scratchpad-comms.sh
CLASS_TO_APP = {
    "telegram-desktop": "telegram", "telegramdesktop": "telegram",
    "TelegramDesktop": "telegram", "org.telegram.desktop": "telegram", "Telegram": "telegram",
    "signal": "signal", "Signal": "signal", "org.signal.Signal": "signal",
    "spotify": "spotify", "Spotify": "spotify", "com.spotify.Client": "spotify",
    "kitty-scratch": "terminal",
    "Proton Pass": "proton-pass", "proton-pass": "proton-pass",
    "protonpass": "proton-pass", "ProtonPass": "proton-pass", "me.proton.Pass": "proton-pass",
    "localsend": "localsend", "LocalSend": "localsend", "org.localsend.localsend_app": "localsend",
    "org.qbittorrent.qBittorrent": "qbittorrent", "qBittorrent": "qbittorrent", "qbittorrent": "qbittorrent",
}

LAST_CLOSED_FILE = os.path.expanduser("~/.local/state/dynamique-island-last-closed-scratchpad")
LAST_CLOSED_WINDOW_FILE = os.path.expanduser("~/.local/state/dynamique-island-last-closed-window")


addr_class = {}     # address -> class, construit au fil des openwindow
addr_cmdline = {}   # address -> argv (/proc/PID/cmdline), pour le point 2) ci-dessus
addr_pid = {}       # address -> PID de la fenetre (verifier qu'une app a vraiment quitte)


def get_pid_for_address(addr):
    for c in hctl_json("clients") or []:
        if c.get("address") == addr:
            return c.get("pid")
    return None


def get_cmdline(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            raw = f.read()
    except Exception:
        return None
    if not raw:
        return None
    parts = raw.split(b"\x00")
    if parts and parts[-1] == b"":
        parts.pop()
    return [p.decode(errors="replace") for p in parts] if parts else None

def launch_cmd(pid, cls):
    """Commande qui ROUVRE vraiment une fenetre de cette appli :
    - Flatpak : la cmdline pointe dans le bac a sable (/app/...), inutilisable
      depuis l'hote -> `flatpak run <id>` (id lu dans le cgroup du process) ;
    - service en fond (thunar --daemon, --gapplication-service...) ou
      executable introuvable -> lancement par le .desktop (gtk-launch <classe>) ;
    - sinon la cmdline reelle (/proc/PID/cmdline)."""
    try:
        with open(f"/proc/{pid}/cgroup") as f:
            m = re.search(r"app-flatpak-([A-Za-z0-9._-]+?)-\d+\.scope", f.read())
        if m:
            return ["flatpak", "run", m.group(1)]
    except Exception:
        pass
    cmd = get_cmdline(pid)
    service = cmd and any(a in ("--daemon", "--gapplication-service") for a in cmd)
    runnable = cmd and (os.path.exists(cmd[0]) or shutil.which(cmd[0]))
    if (service or not runnable) and cls:
        for name in (cls, cls.lower()):
            for d in ("/usr/share/applications", os.path.expanduser("~/.local/share/applications"),
                      "/var/lib/flatpak/exports/share/applications"):
                if os.path.exists(f"{d}/{name}.desktop"):
                    return ["gtk-launch", name]
        if service:
            return [cmd[0]] if shutil.which(cmd[0]) else None
    return cmd


# Fenetres qui restent dans le scratchpad meme si leur classe n'est pas une
# appli de scratchpad : selecteurs de fichiers, demandes de mot de passe.
KEEP_IN_SCRATCH = ("xdg-desktop-portal", "Xdg-desktop-portal", "pinentry", "gcr-prompter",
                   "polkit", "zenity")


def eject_from_scratchpad(addr, ws, cls):
    """Une appli ordinaire lancee pendant qu'un scratchpad est affiche y
    atterrit (Hyprland ouvre dans l'espace focalise). On la renvoie sur le
    bureau normal du meme ecran et on referme le scratchpad. Restent dans le
    scratchpad : ses propres applis, leurs fenetres secondaires (meme PID
    qu'une fenetre deja la) et les dialogues systeme (KEEP_IN_SCRATCH)."""
    if not ws.startswith("special:") or ws == "special:minimized":
        return
    if not cls or cls in CLASS_TO_APP or any(cls.startswith(k) for k in KEEP_IN_SCRATCH):
        return
    clients = hctl_json("clients") or []
    me = next((c for c in clients if c.get("address") == addr), None)
    if not me:
        return
    if any(c.get("pid") == me.get("pid") and c.get("address") != addr
           and (c.get("workspace") or {}).get("name") == ws for c in clients):
        return
    mon = next((m for m in hctl_json("monitors") or []
                if (m.get("specialWorkspace") or {}).get("name") == ws), None)
    target = (mon or {}).get("activeWorkspace", {}).get("id") or 1
    name = ws.split(":", 1)[1]
    hctl_eval(f'hl.dispatch(hl.dsp.window.move({{ workspace = "{target}", follow = false, window = "address:{addr}" }}))')
    hctl_eval(f'hl.dispatch(hl.dsp.workspace.toggle_special("{name}"))')
    hctl_eval(f'hl.dispatch(hl.dsp.focus({{ window = "address:{addr}" }}))')


BROWSERS = ("firefox", "brave-origin", "brave-browser", "Brave-browser", "librewolf",
            "chromium", "Chromium")


def browser_activated(addr):
    """Un lien ouvert depuis une appli de scratchpad (Telegram, Signal...)
    arrive dans le navigateur DEJA ouvert sous forme d'onglet : Hyprland ne
    lui donne pas le focus (misc:focus_on_activate = false), il emet juste
    « urgent ». On referme alors le scratchpad affiche et on amene la fenetre
    du navigateur au premier plan, pour voir le lien tout de suite."""
    clients = hctl_json("clients") or []
    me = next((c for c in clients if c.get("address") == addr), None)
    if not me or me.get("class") not in BROWSERS:
        return
    shown = [(m.get("specialWorkspace") or {}).get("name") or "" for m in hctl_json("monitors") or []]
    shown = [s for s in shown if s.startswith("special:") and s != "special:minimized"]
    if not shown:
        return
    for s in shown:
        hctl_eval(f'hl.dispatch(hl.dsp.workspace.toggle_special("{s.split(":", 1)[1]}"))')
    hctl_eval(f'hl.dispatch(hl.dsp.focus({{ window = "address:{addr}" }}))')


lock = threading.Lock()


def hctl_json(*args):
    try:
        out = subprocess.run(["hyprctl", "-j", *args], capture_output=True,
                              text=True, timeout=3).stdout
        return json.loads(out) if out.strip() else None
    except Exception:
        return None


def hctl_eval(expr):
    try:
        subprocess.run(["hyprctl", "eval", expr], capture_output=True, timeout=3)
    except Exception:
        pass


def handle_close(address):
    """Retourne True si c'etait une app de scratchpad connue (dej a geree),
    False sinon — le careur (closewindow ci-dessous) s'en sert pour decider
    s'il doit ecrire le repli "fenetre normale" (point 2) ou pas."""
    cls = addr_class.pop(address, None)
    pid = addr_pid.pop(address, None)
    app = CLASS_TO_APP.get(cls or "")
    if not app:
        return False

    # Une appli de scratchpad qui se reduit dans la zone de notification
    # (Telegram, Signal...) ou qui ferme une fenetre secondaire (visionneuse,
    # popup) emet aussi closewindow alors qu'elle tourne toujours : ce n'est
    # pas une fermeture. On n'enregistre que si le process a vraiment quitte.
    def record():
        if pid and os.path.exists(f"/proc/{pid}"):
            return
        try:
            with open(LAST_CLOSED_FILE, "w") as f:
                f.write(app)
        except Exception:
            pass
    threading.Timer(2.0, record).start()
    return True


def write_last_closed_window(cmdline):
    try:
        with open(LAST_CLOSED_WINDOW_FILE, "wb") as f:
            f.write(b"\x00".join(p.encode() for p in cmdline) + b"\x00")
    except Exception:
        pass


def main():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    rt = os.environ.get("XDG_RUNTIME_DIR")
    if not sig or not rt:
        return
    path = f"{rt}/hypr/{sig}/.socket2.sock"
    if not os.path.exists(path):
        return

    # Pre-remplit les maps depuis les fenetres deja ouvertes au demarrage du
    # demon (sinon une fenetre ouverte avant lui ne serait jamais relancable
    # a sa fermeture, ni classee ni sa ligne de commande connue).
    for c in hctl_json("clients") or []:
        addr = c.get("address")
        cls = c.get("class")
        pid = c.get("pid")
        if addr and cls:
            addr_class[addr] = cls
        if addr and pid:
            addr_pid[addr] = pid
            cmdline = launch_cmd(pid, cls)
            if cmdline:
                addr_cmdline[addr] = cmdline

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
            if b">>" not in line:
                continue
            ev, rest = line.split(b">>", 1)
            ev = ev.decode(errors="replace")
            rest = rest.decode(errors="replace")

            if ev == "openwindow":
                # address,workspace,class,title
                parts = rest.split(",", 3)
                if len(parts) >= 3:
                    addr = "0x" + parts[0]
                    addr_class[addr] = parts[2]
                    threading.Timer(0.15, eject_from_scratchpad, (addr, parts[1], parts[2])).start()
                    pid = get_pid_for_address(addr)
                    if pid:
                        addr_pid[addr] = pid
                        cmdline = launch_cmd(pid, parts[2])
                        if cmdline:
                            addr_cmdline[addr] = cmdline
            elif ev == "urgent":
                threading.Thread(target=browser_activated, args=("0x" + rest,), daemon=True).start()
            elif ev == "closewindow":
                addr = "0x" + rest
                was_scratchpad = handle_close(addr)
                cmdline = addr_cmdline.pop(addr, None)
                if not was_scratchpad and cmdline:
                    write_last_closed_window(cmdline)


if __name__ == "__main__":
    main()
