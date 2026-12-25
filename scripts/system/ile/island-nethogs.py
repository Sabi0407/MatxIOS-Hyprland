#!/usr/bin/env python3
"""island-nethogs.py — débit réseau total + applications qui consomment, sans root.

Toutes les 2 s, une ligne JSON sur stdout pour l'île (NetHogs.qml) :
  {"bps": total, "sat": bool, "top": [["Brave", bps], ...]}

- total : rx+tx de l'interface de la route par défaut (wg0 quand le VPN
  maison est actif), lu dans /sys/class/net/<if>/statistics ;
- par application : compteurs TCP par socket de `ss -tinpH` (bytes_acked /
  bytes_received), visibles sans root pour ses propres processus, relevés
  seulement quand le débit dépasse la moitié du seuil de saturation. L'UDP
  (QUIC, uTP des torrents) n'a pas de compteur : il tombe dans "Autres" ;
- "sat" (saturé) : débit au-dessus de 60 % du pic déjà observé (au moins
  1,5 Mo/s) pendant 3 mesures ; le pic est gardé dans ~/.local/state.
"""
import json
import os
import re
import subprocess
import sys
import time

_PARENT = os.getppid()


def parent_gone():
    """L'île (parent) a disparu : le script ne doit pas lui survivre."""
    return os.getppid() != _PARENT

INTERVAL = 2.0
STATE = os.path.join(os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")), "island-net-peak")
MIN_SAT = 1.5 * 1024 * 1024
NAMES = {
    "gvfsd-smb": "Samba", "smbclient": "Samba", "brave": "Brave", "firefox": "Firefox",
    "chromium": "Chromium", "qbittorrent": "qBittorrent", "spotify": "Spotify",
    "steam": "Steam", "steamwebhelper": "Steam", "code": "VS Code", "vesktop": "Vesktop",
    "discord": "Discord", "rsync": "rsync", "ssh": "SSH", "curl": "curl", "pacman": "pacman",
    "yay": "yay", "flatpak": "Flatpak", "mpv": "mpv", "node": "Node",
}
USERS_RE = re.compile(r'users:\(\("([^"]+)"')
BYTES_RE = re.compile(r'bytes_(acked|received):(\d+)')


def default_iface():
    try:
        out = subprocess.run(["ip", "route", "get", "1.1.1.1"], capture_output=True, text=True, timeout=2).stdout
        m = re.search(r"\bdev (\S+)", out)
        return m.group(1) if m else None
    except Exception:
        return None


def if_bytes(dev):
    try:
        base = f"/sys/class/net/{dev}/statistics/"
        with open(base + "rx_bytes") as a, open(base + "tx_bytes") as b:
            return int(a.read()) + int(b.read())
    except Exception:
        return None


def sockets():
    """{clé socket: (nom, octets envoyés+reçus)}"""
    try:
        out = subprocess.run(["/usr/bin/ss", "-tinpH"], capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return {}
    res, key, name = {}, None, None
    for line in out.splitlines():
        if line and not line[0].isspace():
            parts = line.split()
            key = " ".join(parts[3:5]) if len(parts) >= 5 else line
            m = USERS_RE.search(line)
            name = m.group(1) if m else None
        elif key and name:
            total = sum(int(v) for _, v in BYTES_RE.findall(line))
            res[key] = (name, total)
            key = None
    return res


def label(name):
    n = name.lower()
    return NAMES.get(n, name[:1].upper() + name[1:])


def load_peak():
    try:
        with open(STATE) as f:
            return float(f.read().strip() or 0)
    except Exception:
        return 0.0


def save_peak(p):
    try:
        with open(STATE + ".tmp", "w") as f:
            f.write(str(int(p)))
        os.replace(STATE + ".tmp", STATE)
    except Exception:
        pass


def main():
    peak = load_peak()
    dev, last_if, last_socks, last_t = None, None, None, None
    over = under = 0
    sat = False
    while True:
        if parent_gone():
            return
        t = time.monotonic()
        if dev is None or not os.path.exists(f"/sys/class/net/{dev}"):
            dev, last_if = default_iface(), None
        cur_if = if_bytes(dev) if dev else None
        bps, top, socks = 0.0, [], None
        if last_t is not None and cur_if is not None and last_if is not None:
            dt = max(0.5, t - last_t)
            bps = max(0, cur_if - last_if) / dt
            # `ss` (détail par appli) seulement quand le débit approche de la saturation (23/12/2026) : au
            # repos il était lancé toutes les 2 s pour rien. La saturation demande 3 mesures au-dessus du
            # seuil : la base des compteurs est prise dès la première, le détail est prêt avant la bulle.
            if sat or bps >= 0.5 * max(MIN_SAT, 0.6 * peak):
                socks = sockets()
            per = {}
            for k, (name, total) in (socks or {}).items():
                prev = last_socks.get(k) if last_socks else None
                d = total - prev[1] if prev else 0
                if d > 0:
                    per[label(name)] = per.get(label(name), 0) + d / dt
            top = sorted(per.items(), key=lambda kv: kv[1], reverse=True)[:3]
            rest = bps - sum(v for _, v in per.items())
            if rest > max(0.1 * bps, 64 * 1024) and bps > 0:
                top.append(("Autres", rest))
            if bps > peak:
                peak = bps
                save_peak(peak)
            threshold = max(MIN_SAT, 0.6 * peak)
            if bps >= threshold:
                over, under = over + 1, 0
            else:
                over, under = 0, under + 1
            if not sat and over >= 3:
                sat = True
            elif sat and under >= 4:
                sat = False
        last_if, last_socks, last_t = cur_if, socks, t
        print(json.dumps({"bps": round(bps), "sat": sat,
                          "top": [[n, round(v)] for n, v in top if v > 1024]}), flush=True)
        time.sleep(max(0.2, INTERVAL - (time.monotonic() - t)))


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
