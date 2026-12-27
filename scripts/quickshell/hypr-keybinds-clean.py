#!/usr/bin/env python3
# Réorganise proprement les raccourcis Hyprland pour le panneau Quickshell :
# le script d'extraction (hypr-keybinds-data.py) déduit sections et
# sous-sections des commentaires du fichier Lua, ce qui donne des libellés
# parasites (« NB: ... », « hl.dsp directement... »). Ici on classe chaque
# raccourci dans une section fixe, avec des sous-sections et des libellés
# propres, et on ajoute la carte des touches F1-F12 / Fn.
# Entrée : JSON du script d'extraction. Sortie : JSON nettoyé.
# Depuis le 24/12/2026, l'extraction passe par hypr-keybinds-data.py (index écrit par Hyprland + `hyprctl binds`, ~0,1 s ;
# son secours exécute keybindings.lua avec un faux hl, hypr-keybinds-faux-hl.lua) : il ajoute les modes à touches (champ « mode ») et les raccourcis
# d'autres fichiers (champ « source »), déjà rangés, qui passent ici tels quels.
import json, os, re, subprocess, sys
from pathlib import Path

RAW = Path.home() / ".config/Scripts/quickshell/hypr-keybinds-data.py"
data = json.loads(subprocess.run([sys.executable, "-I", str(RAW)], capture_output=True, text=True).stdout or "[]")

SECTIONS = ["Lancements rapides", "Fenêtres & layout", "Modes à touches", "Espaces de travail", "Scratchpads",
            "Touches Fn & multimédia", "Captures & vidéos", "Session & système",
            "Apparence & backups", "Zoom curseur", "Autres raccourcis"]

QS = {"page": "Réglages (page Apparence)", "launcher": "Lanceur d'applications", "wallpaper": "Fonds d'écran",
      "clipboard": "Presse-papiers", "power": "Menu d'alimentation",
      "wifiCard": "Centre de contrôle (carte Wi-Fi)", "note": "Note rapide",
      "recorder": "Enregistreur d'écran", "quickRecord": "Enregistrement rapide", "quickShot": "Capture rapide",
      "gitWindow": "GitHub (synchro des dépôts)",
      "archiveWindow": "Archiver (tar / zstd)",
      "overview": "Vue d'ensemble des fenêtres",
      "recordStop": "Arrêter l'enregistrement", "notifDismiss": "Fermer la notification",
      "notifOpen": "Ouvrir la notification", "wifiCardView": "Centre de contrôle → Apparence"}
SCRATCH = {"proton-pass": "Scratchpad Proton Pass", "qbittorrent": "Scratchpad qBittorrent",
           "localsend": "Scratchpad LocalSend", "jellyfin": "Scratchpad Jellysync",
           "spotify": "Scratchpad Spotify", "signal": "Scratchpad Signal",
           "telegram": "Scratchpad Telegram", "terminal": "Scratchpad Terminal", "veracrypt": "Scratchpad VeraCrypt"}
SUBS = [("Navigation clavier", "Navigation"), ("Déplacements (movewindoworgroup", "Déplacer (groupes)"),
        ("Déplacements (movewindow)", "Déplacer"), ("Redimensionnement", "Redimensionner"),
        ("Layout", "Disposition"), ("Défilement workspaces", "Défilement")]
FN_KEYS = {  # combo brut -> (combo lisible, sous-section, action)
    "Mute": ("F1", "Son", "Couper / remettre le son"),
    "Volume -": ("F2", "Son", "Volume −"),
    "Volume +": ("F3", "Son", "Volume +"),
    "Brightness -": ("F4", "Écran & clavier", "Luminosité −"),
    "Brightness +": ("F5", "Écran & clavier", "Luminosité +"),
    "Touchpad Toggle": ("F6", "Écran & clavier", "Verrouiller / déverrouiller le pavé tactile"),
    "Keyboard Light Toggle": ("F7", "Écran & clavier", "Rétroéclairage du clavier (cycle)"),
    "Keyboard Light +": ("Rétroéclairage +", "Écran & clavier", "Rétroéclairage du clavier +"),
    "Keyboard Light -": ("Rétroéclairage −", "Écran & clavier", "Rétroéclairage du clavier −"),
    "Mic Mute": ("F9", "Son", "Couper / activer le micro"),
    "XF86WebCam": ("F10", "Divers", "Activer / désactiver la caméra"),
    "XF86Fn_Esc": ("Fn + Échap", "Divers", "Verrouiller / déverrouiller la touche Fn (OSD)"),
    "XF86PowerOff": ("Bouton power", "Divers", "Menu d'alimentation"),
    "Next Track": ("Média suivant", "Lecture", "Titre suivant"),
    "Previous Track": ("Média précédent", "Lecture", "Titre précédent"),
}
SUPER_F = {"F1": "Couper / remettre le son", "F2": "Volume −", "F3": "Volume +", "F4": "Luminosité −",
           "F5": "Luminosité +", "F6": "Verrouiller / déverrouiller le pavé tactile",
           "F7": "Rétroéclairage du clavier (cycle)", "F9": "Couper / activer le micro",
           "F10": "Activer / désactiver la caméra", "F11": "Basculer Material ↔ verre liquide"}
SUPER_F_SUB = {"F1": "Son", "F2": "Son", "F3": "Son", "F9": "Son"}

# Commandes que l'extraction ne sait pas nommer (« Qs », « Sh », nom du script) : morceau de la commande → ce qu'elle fait.
NOMS = [
    (r"thunar ~/Téléchargements", "Thunar sur Téléchargements"),
    (r"dynamique-island launcher", "Lanceur d'applications"),
    (r"focus-last\.sh", "Revenir à la fenêtre précédente"),
    (r"call dock homelab", "Homelab (dock)"), (r"call dock clavier", "Parcourir le dock au clavier"),
    (r"call dock ecrans", "Mode des écrans (dock)"), (r"call son toggle", "Volume et luminosité"),
    (r"ouvrir-service\.sh .*'(.+?)'", r"\1"),
    (r"tidy-desktop\.sh", "Ranger les fenêtres flottantes"), (r"clipboardWipe", "Vider le presse-papiers"),
    (r'page \\?"\\?" disques', "Disques du serveur"), (r'page \\?"\\?" raccourcis', "Raccourcis"),
    (r"videoMergeWindow", "Fusionner des vidéos"), (r"renameSeries", "Renommer une série"), (r"archiveWindow", "Archiver ou extraire"),
    (r"dynamique-island settings", "Réglages"), (r"unplugScreen", "Débrancher l'écran externe"),
    (r"wifiCardView .*homepage", "Services du homelab"), (r"notifCenter", "Notifications"),
    (r"dynamique-island overview", "Vue d'ensemble"), (r"dynamique-island windows .* 1\b", "Choisir une fenêtre"),
    (r"dynamique-island windows .* -1\b", "Choisir une fenêtre (sens inverse)"), (r"dynamique-island calendar", "Calendrier"),
    (r"dynamique-island sysmon", "Système"), (r"dynamique-island presentation", "Mode présentation"),
    (r"toggle_show_desktop\.sh", "Montrer le bureau"), (r"hypr-annuler\.sh", "Annuler le dernier réglage des fenêtres"),
    (r'layout\("togglesplit"\)', "Changer le sens de la séparation"), (r'layout\("equalize"\)', "Égaliser les fenêtres"),
    (r"xdg-open https?://([\w.-]+)", r"Ouvrir \1"), (r"video-externe\.sh", "Vidéo sur l'écran externe"),
    (r"scratchpad-comms\.sh restore", "Rouvrir la dernière appli fermée"), (r"toggle-sleep-inhibit\.sh --force-off", "Autoriser la mise en veille"),
    (r"sos-affichage\.sh", "Réparer l'affichage"), (r"restart-island\.sh", "Redémarrer l'île"),
    (r"gestion-capot-ecrans\.sh toggle", "Basculer le mode capot"),
    (r"flou-variante\.sh suivante", "Variante de flou suivante"), (r"flou-variante\.sh precedente", "Variante de flou précédente"),
]
TAPS = {"superb": ["firefox", "brave"], "superaltb": ["firefox-private", "brave-tor"], "superesc": ["menu", "lock", "sleep", "reboot", "off"]}
TAP_NOMS = {"firefox": "Firefox", "firefox-private": "Firefox privé", "brave": "Brave", "brave-tor": "Brave Tor", "terminal": "Terminal",
            "files": "Thunar", "launcher": "Lanceur", "settings": "Réglages", "menu": "Alimentation", "lock": "verrouiller",
            "sleep": "veille", "reboot": "redémarrer", "off": "éteindre"}


def multi_appui(ident):
    """« Firefox · ×2 Brave » : les actions choisies dans Réglages, sinon celles de multi-tap.sh."""
    try:
        etat = os.environ.get("XDG_STATE_HOME") or str(Path.home() / ".local/state")
        choix = json.loads(json.loads(Path(etat, "dynamique-island/flags.json").read_text()).get("multiTap") or "{}").get(ident) or []
    except Exception:
        choix = []
    defaut = TAPS.get(ident, [])
    faits = [(choix[i] if i < len(choix) and choix[i] else defaut[i] if i < len(defaut) else "none") for i in range(5)]
    return " · ".join((f"×{i + 1} " if i else "") + TAP_NOMS[a] for i, a in enumerate(faits) if a in TAP_NOMS)


def nommer(raw, action):
    m = re.search(r"multi-tap\.sh (\w+)", raw)
    if m:
        return multi_appui(m.group(1)) or action
    for motif, nom in NOMS:
        m = re.search(motif, raw)
        if m:
            return m.expand(nom)
    for a, b in (("workspace r+1", "le bureau suivant"), ("workspace r-1", "le bureau précédent"), ("Aller au workspace", "Aller au bureau"),
                 ("Envoyer vers workspace", "Envoyer vers le bureau"), ("Workspace ", "Bureau ")):
        action = action.replace(a, b)
    return action


out = []
for e in data:
    if e.get("mode") or e.get("source"):   # modes à touches et autres fichiers : déjà rangés par hypr-keybinds-data.py
        out.append(dict(e))
        continue
    combo, raw = e.get("combo", ""), e.get("raw", "")
    action, sec = e.get("action", ""), e.get("section", "")
    sub = ""
    if combo in ("Pause", "Play"):   # neutralisés (parasites) : inutile à l'écran
        continue
    if combo.startswith("Lid "):
        sec, sub = "Session & système", "Capot"
    elif combo in FN_KEYS:
        combo, sub, action = FN_KEYS[combo]
        sec = "Touches Fn & multimédia"
    elif re.fullmatch(r"Super \+ (F\d+)", combo):
        k = combo.split(" + ")[1]
        if k in SUPER_F:
            action, sub, sec = SUPER_F[k], SUPER_F_SUB.get(k, "Écran & clavier" if k in ("F4", "F5", "F6", "F7") else "Divers"), "Touches Fn & multimédia"
            sub = "Avec Super (même schéma que les touches média)"
    elif "scratchpad-comms.sh" in raw:
        m = re.search(r"(toggle|detach|reveal|restore)\s*([\w-]*)", raw)
        if m and m.group(1) == "restore":
            action = "Rouvrir la dernière app fermée"
        elif m and m.group(1) == "detach":
            action = "Sortir / remettre la fenêtre du scratchpad"
        elif m:
            action = SCRATCH.get(m.group(2), action)
        sec = "Scratchpads"
    elif combo in ("Super + I", "Super + Shift + I", "Esc"):
        sec = "Scratchpads"
        if combo == "Esc":
            action = "Masquer le scratchpad affiché"
    elif "ipc call dynamique-island" in raw:
        m = re.search(r"ipc call dynamique-island\s+(\w+)", raw)
        if m and m.group(1) in QS:
            action = QS[m.group(1)]
        if m and m.group(1) == "wifiCard":
            sec = "Session & système"
        elif m and m.group(1) == "wallpaper":
            sec = "Apparence & backups"
        elif m and m.group(1) == "power":
            sec = "Session & système"
        else:
            sec = "Lancements rapides"
    elif re.search(r"workspace|Aller au|Envoyer vers|Wheel", action + combo) and sec.startswith("Espaces"):
        sec = "Espaces de travail"
        sub = "Défilement" if "Wheel" in combo else ("Envoyer vers" if "Shift" in combo else "Aller à")
    elif sec.startswith("Espaces"):
        sec = "Scratchpads"
    elif sec.startswith("Fenêtres"):
        sec = "Fenêtres & layout"
    elif sec.startswith("Session"):
        sec = "Session & système"
    elif sec.startswith("Zoom"):
        sec, sub = "Zoom curseur", ""
        if "Shift" in combo:
            action = "Réinitialiser le zoom"
        elif "Wheel Up" in combo:
            action = "Zoom −"
        elif "Wheel Down" in combo:
            action = "Zoom +"
        else:
            action = "Zoom −" if ("parenright" in combo or "Numpad -" in combo) else "Zoom +"
    elif sec not in SECTIONS:
        sec = "Session & système"
    if not sub:
        s = e.get("subsection", "")
        for prefix, clean in SUBS:
            if s.startswith(prefix):
                sub = clean
                break
    if combo == "Super + Shift + P":
        sec, sub = "Lancements rapides", ""
    if combo == "Super + Ctrl + P":
        sec, sub = "Apparence & backups", ""
    if combo in ("Super + Shift + O",):
        sec = "Apparence & backups"
    if combo in ("Super + Shift + B", "Super + Alt + W"):
        sec = "Apparence & backups"
    if combo in ("Super + K", "Super + Alt + Delete", "Super + Z"):
        sec = "Lancements rapides"
        if combo == "Super + K":
            action = "Éteindre le rétroéclairage du clavier"
    if combo == "Super + Space":
        sec, sub, action = "Touches Fn & multimédia", "Écran & clavier", "Rétroéclairage du clavier (cycle)"
    if combo in ("Caps_Lock", "Num_Lock"):
        sec, sub = "Touches Fn & multimédia", "Divers"
        combo, action = ("Verr Maj", "Afficher l'OSD Verr Maj") if combo == "Caps_Lock" else ("Verr Num", "Afficher l'OSD Verr Num")
    if combo == "Super + F8":
        sec, sub, action = "Touches Fn & multimédia", "Avec Super (même schéma que les touches média)", "Lecture / pause (marche aussi écran verrouillé)"
    if combo == "Super + Alt + N":
        sec = "Session & système"
    if "lancer-ou-focus.sh" in raw:
        sec, sub = "Lancements rapides", ""
        action = "Vesktop (focus ou lancement)" if "vesktop" in raw else "VSCodium (focus ou lancement)"
    if "thunar-ici.sh --cote" in raw:
        action = "Nouveau Thunar à côté du précédent"
    elif "thunar-ici.sh" in raw:
        action = "Thunar (ramener au premier plan)"
    if combo in ("Super + Alt + Enter", "Super + Y", "Super + Shift + Y", "Super + J"):
        sec, sub = "Fenêtres & layout", "Disposition"
    if combo.startswith("Super + Ctrl + Shift +") and combo.split()[-1] in ("Left", "Right", "Up", "Down"):
        sub = "Snap (½ écran)"
    if combo in ("Super + G", "Super + Shift + G", "Alt + H", "Alt + L"):
        sub = "Groupes / onglets"
    e = dict(e, section=sec, subsection=sub, combo=combo, action=nommer(raw, action))
    out.append(e)

# Touches sans affectation, pour que la carte F1-F12 soit complète
for k in ("F8", "F11", "F12"):
    out.append({"order": 0, "line": 0, "kind": "bind", "kindLabel": "Clavier",
                "section": "Touches Fn & multimédia", "subsection": "Libres (non assignées)",
                "combo": k, "action": "Libre — aucune action", "detail": "", "raw": ""})

sub_order = ["Son", "Écran & clavier", "Lecture", "Divers",
             "Avec Super (même schéma que les touches média)", "Libres (non assignées)"]
first_seen = {}
for e in out:
    first_seen.setdefault((e["section"], e["subsection"]), len(first_seen))

def key(e):
    si = SECTIONS.index(e["section"]) if e["section"] in SECTIONS else 99
    sub = e["subsection"]
    if e["section"] == "Touches Fn & multimédia" and sub in sub_order:
        sj = sub_order.index(sub)
    elif e["section"] == "Espaces de travail":
        sj = ["Aller à", "Envoyer vers", "Défilement"].index(sub) if sub in ("Aller à", "Envoyer vers", "Défilement") else 9
    else:
        sj = 0 if sub == "" else 1 + first_seen[(e["section"], sub)]
    return (si, sj)
out = sorted(out, key=key)  # tri stable : l'ordre d'origine est conservé dans chaque groupe
# Noms courts pour la barre latérale du panneau (les longs y étaient tronqués)
SHORT = {"Lancements rapides": "Lancements", "Fenêtres & layout": "Fenêtres",
         "Espaces de travail": "Workspaces", "Touches Fn & multimédia": "Touches Fn",
         "Captures & vidéos": "Captures", "Session & système": "Session",
         "Apparence & backups": "Apparence", "Zoom curseur": "Zoom",
         "Modes à touches": "Modes", "Autres raccourcis": "Autres"}
for i, e in enumerate(out, 1):
    e["order"] = i
    e["section"] = SHORT.get(e["section"], e["section"])
json.dump(out, sys.stdout, ensure_ascii=False)
