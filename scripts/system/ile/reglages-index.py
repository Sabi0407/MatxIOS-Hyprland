#!/usr/bin/env python3
"""Index des lignes de la fenêtre Réglages (recherche par ligne) : lit components/Reglages*.qml et
écrit sur stdout un JSON [{page, tab, group, name, sub}]."""
import json, os, re, sys

D = os.path.expanduser("~/.config/quickshell/dynamique-island/components")
# Réorganisation du 22/12/2026 : page « Dynamic Island » (île, dock, centre de contrôle, notifications), Raccourcis
# fusionnés (aide et multi-appuis), Dock et Centre de contrôle enfin indexés.
PAGES = {"Notifications": "ile", "Dock": "ile", "Controle": "ile", "Apparence": "apparence", "Applications": "applications", "APropos": "maintenance", "Confidentialite": "verrouillage",
         "Disposition": "fenetres", "Ecrans": "ecrans", "Energie": "energie", "Fenetres": "fenetres", "Fond": "apparence",
         "Homelab": "homelab", "Meteo": "meteo", "MultiTap": "applications", "Nettoyage": "maintenance", "Outils": "outils",
         "Profils": "profils", "Raccourcis": "applications", "Reseau": "reseau", "Sauvegarde": "maintenance",
         "Scratchpad": "fenetres", "Son": "son", "AudioApps": "son", "Bureau": "ecrans", "Systeme": "maintenance", "Verrouillage": "verrouillage"}
# Sous-pages du 26/12/2026 : onglet d'origine → sous-page qui le contient maintenant.
REMAP = {("ecrans", "presentation"): ("ecrans", "externe"), ("fenetres", "disposition"): ("fenetres", "forme"),
         ("maintenance", "usb"): ("maintenance", "sauvegardes"), ("maintenance", "github"): ("maintenance", "sauvegardes")}
STR = r'"((?:[^"\\]|\\.)*)"'
out = []
for key, page in PAGES.items():
    try:
        lines = open(os.path.join(D, "Reglages%s.qml" % key), encoding="utf-8").read().split("\n")
    except OSError:
        continue
    group = tab = None
    row = None
    pg = page
    def flush():
        global row
        if row and row.get("name"):
            # Onglets fusionnés et pages rangées dans Maintenance (26/12/2026).
            row["page"], row["tab"] = REMAP.get((row["page"], row["tab"]), (row["page"], row["tab"]))
            if row["page"] in ("homelab", "outils"): row["page"], row["tab"] = "maintenance", row["page"]
            if row["page"] == "meteo": row["page"], row["tab"] = "ile", "meteo"   # Météo : onglet de Dynamic Island
            out.append(row)
        row = None
    for i, l in enumerate(lines):
        t = l.strip()
        if t.startswith("ReglagesGroupe {"):
            flush()
            group, tab, pg = "", "", page
            for j in range(i + 1, min(i + 8, len(lines))):
                u = lines[j].strip()
                m = re.match(r"title: " + STR, u)
                if m: group = m.group(1)
                if u.startswith(("visible:", "shown:")):   # « shown: » depuis les sous-pages du 26/12/2026
                    m = re.search(r'tab === "(\w+)"', u)
                    if m: tab = m.group(1)
                    if "showAspect" in u: pg, tab = "ile", "ile"
                    if 'only === "ile"' in u: pg = "ile"   # Activité, Espaces de travail : sous-pages de Dynamic Island
            if key == "Bureau": pg, tab = "ecrans", "externe"
            if key == "MultiTap":
                pg, tab = "applications", "liste"
            # Pages fusionnées : onglet de la nouvelle page qui contient ces lignes.
            if key == "Confidentialite": pg, tab = "verrouillage", "confidentialite"
            if key == "Nettoyage": pg, tab = "maintenance", "nettoyage"
            if key == "Systeme": pg, tab = "maintenance", "maj"
            if key == "Apparence" and not tab: tab = "theme"
            if key == "Scratchpad": pg, tab = "fenetres", "scratchpad"
            if key == "Fond": pg, tab = "apparence", "fond"
            if key == "APropos": pg, tab = "apropos", ""
            if key == "Son": pg, tab = "son", tab or "son"   # « test » : sous-page Tester le micro
            if key == "AudioApps": pg, tab = "son", "audioapps"
            if key == "Notifications": pg = "notifications"   # onglet lu : general, tri, applis
            if key == "Dock": pg, tab = "ile", "dock"
            if key == "Controle": pg, tab = "ile", "controle"
            if key == "Raccourcis" and not tab: tab = "liste"
            if key == "Disposition":
                tab = tab or "disposition"
            continue
        if t.startswith("SettingsRow {"):
            flush()
            row = {"page": pg, "tab": tab or "", "group": group or "", "name": "", "sub": ""}
            seg = t
        else:
            seg = t
        if row is not None:
            for f in ("name", "sub", "info"):
                m = re.search(r"(?:^|[{;]\s*)" + f + r": " + STR, seg)
                if m and not row.get(f if f != "info" else "sub"):
                    row[f if f != "info" else "sub"] = m.group(1).replace('\\"', '"')
            if t == "}" and l.startswith("        }") and not l.startswith("         "):
                flush()
    flush()
json.dump(out, sys.stdout, ensure_ascii=False)
