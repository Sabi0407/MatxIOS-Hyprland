#!/usr/bin/env python3
"""wifi-qr.py <ssid> <WPA|WEP|nopass> — QR code de connexion Wi-Fi (format WIFI:T:…;S:…;P:…;;).
Le mot de passe arrive par stdin (jamais en argument, visible dans `ps`). Écrit un SVG dans $XDG_RUNTIME_DIR
(noir sur blanc, marge de 4 modules comme le veut la norme, pour que les téléphones le lisent) et affiche son chemin. segno est installé dans
~/.local/share/dynamique-island/pylib (pip --target, sans droits root)."""
import os, sys
sys.path.insert(0, os.path.expanduser("~/.local/share/dynamique-island/pylib"))
import segno


def esc(s):
    for ch in (chr(92), ";", ",", ":", '"'):
        s = s.replace(ch, chr(92) + ch)
    return s


ssid = sys.argv[1]
sec = sys.argv[2] if len(sys.argv) > 2 else "WPA"
pw = sys.stdin.readline().rstrip("\n")
payload = "WIFI:T:%s;S:%s;%sH:false;;" % (sec, esc(ssid), "" if sec == "nopass" else "P:%s;" % esc(pw))
out = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "qs-wifi-qr-%d.svg" % os.getpid())
segno.make(payload, error="m").save(out, kind="svg", scale=10, border=4, dark="#000000", light="#ffffff", xmldecl=False)
os.chmod(out, 0o600)
print(out)
