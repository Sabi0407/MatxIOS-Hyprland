#!/usr/bin/env python3
"""island-disques.py — espace libre des disques du serveur (partages Samba montés dans /mnt/jelly) pour la carte
« Disques » de l'île (Super+Alt+H). Sortie : un JSON [{key, label, ok, total_gb, avail_gb, pct}]. Un partage non monté
ou qui ne répond pas en 4 s est renvoyé avec ok=false (jamais de blocage : df tourne sous timeout)."""
import json, subprocess

DISQUES = [("jellyfinmedia", "Média"), ("ssd", "SSD")]
GO = 1000 ** 3


def lire(cle, nom):
    d = {"key": cle, "label": nom, "ok": False, "total_gb": 0, "avail_gb": 0, "pct": 0}
    try:
        r = subprocess.run(["timeout", "4", "df", "-B1", "--output=size,avail", "/mnt/jelly/" + cle],
                           capture_output=True, text=True, timeout=6)
        total, avail = (int(x) for x in r.stdout.strip().splitlines()[-1].split())
        if total > 0:
            d.update(ok=True, total_gb=round(total / GO, 1), avail_gb=round(avail / GO, 1),
                     pct=round(100 - avail * 100 / total))
    except Exception:
        pass
    return d


print(json.dumps([lire(c, n) for c, n in DISQUES], ensure_ascii=False))
