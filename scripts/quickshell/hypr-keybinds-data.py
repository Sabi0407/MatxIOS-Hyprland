#!/usr/bin/env python3
# Raccourcis Hyprland pour la carte de l'île et Réglages › Raccourcis (24/12/2026) : même JSON que l'ancien
# hypr-keybinds-data.sh (order, line, kind, kindLabel, section, subsection, combo, action, detail, raw), en ~0,1 s au lieu de ~4 s.
# Source : l'index écrit par Hyprland à chaque chargement de la config (hypr/configs/index-raccourcis.lua →
# $XDG_RUNTIME_DIR/hypr-raccourcis.json), croisé avec la liste réelle de `hyprctl -j binds`. Plus de faux hl : les raccourcis
# des modes à touches (submaps.lua) et des autres fichiers apparaissent aussi (champ « mode » ou « source », non modifiables).
# Libellés : mêmes règles que l'ancien extracteur ; une description explicite (option description de hl.bind) passe devant.
# Secours : sans index ou sans Hyprland, keybindings.lua est exécuté avec un faux hl (hypr-keybinds-faux-hl.lua), comme le
# faisait l'ancien extracteur bash (hypr-keybinds-data.sh, 918 lignes, remplacé le 25/12/2026 : mêmes données).
import fnmatch, json, os, re, shutil, subprocess, sys
from pathlib import Path

HOME = Path.home()
KEYBINDS = HOME / ".config/hypr/configs/keybindings.lua"
INDEX = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "hypr-raccourcis.json"
FAUX_HL = Path(__file__).resolve().with_name("hypr-keybinds-faux-hl.lua")

# ── Mise en forme des touches (reprise de hypr-keybinds-data.sh) ─────────────────────────────────────────
KEYS = {"RETURN": "Enter", "Return": "Enter", "TAB": "Tab", "SPACE": "Space", "Escape": "Esc", "Delete": "Delete", "Print": "Print",
        "apostrophe": "'", "equal": "=", "minus": "-", "left": "Left", "right": "Right", "up": "Up", "down": "Down",
        "slash": "/", "comma": ",", "period": ".", "mouse_down": "Wheel Down", "mouse_up": "Wheel Up",
        "mouse:272": "Mouse Left", "mouse:273": "Mouse Right", "KP_ADD": "Numpad +", "KP_SUBTRACT": "Numpad -",
        "KP_0": "Numpad 0", "XF86AudioRaiseVolume": "Volume +", "XF86AudioLowerVolume": "Volume -",
        "XF86AudioMute": "Mute", "XF86AudioMicMute": "Mic Mute", "XF86AudioNext": "Next Track",
        "XF86AudioPause": "Pause", "XF86AudioPlay": "Play", "XF86AudioPrev": "Previous Track",
        "XF86MonBrightnessUp": "Brightness +", "XF86MonBrightnessDown": "Brightness -",
        "XF86KbdBrightnessUp": "Keyboard Light +", "XF86KbdBrightnessDown": "Keyboard Light -",
        "XF86KbdLightOnOff": "Keyboard Light Toggle", "XF86TouchpadToggle": "Touchpad Toggle",
        "switch:on:Lid Switch": "Lid Close", "switch:off:Lid Switch": "Lid Open"}
KEYS.update({f"code:{10 + i}": str((i + 1) % 10) for i in range(10)})
MODS = {"SUPER": "Super", "SHIFT": "Shift", "CTRL": "Ctrl", "ALT": "Alt"}


def capitalize_words(s):
    return " ".join(w.lower()[:1].upper() + w.lower()[1:] for w in s.split())


def pretty_key(k):
    return KEYS.get(k, k)


def pretty_mods(mods):
    return " + ".join(MODS.get(t, capitalize_words(t.replace("_", " "))) for t in mods.split())


def format_combo(touches):
    combo = touches.strip()
    if not combo:
        return ""
    if " + " not in combo:
        return pretty_key(combo)
    parts = combo.split(" + ")
    key, mods = parts[-1].strip(), " ".join(p.strip() for p in parts[:-1])
    pm, pk = pretty_mods(mods), pretty_key(key)
    return f"{pm} + {pk}" if pm and pk else (pk or pm)


# ── Libellés (reprise de describe_exec / describe_dispatch) ──────────────────────────────────────────────
EXEC = [("*dynamique-island modeNext*", "Mode suivant (Normal, Travail, Film, Nuit)"),
        ("firefox --private-window*", "Firefox privé"), ("firefox*", "Firefox"), ("kitty", "Terminal Kitty"),
        ("thunar", "Gestionnaire de fichiers"), ("obsidian */Documents/Cours/*", "Obsidian Cours"),
        ("obsidian */Documents/Perso/*", "Obsidian Perso"), ("copyq menu*", "Historique presse-papiers (CopyQ)"),
        ("copyq eval*", "Effacer historique presse-papiers"), ("proton-pass*", "Proton Pass"),
        ("pavucontrol*", "Panneau audio"), ("zathura*", "Zathura"),
        ("*scratchpad-comms.sh toggle spotify*", "Scratchpad Spotify"),
        ("*scratchpad-comms.sh toggle signal*", "Scratchpad Signal"),
        ("*scratchpad-comms.sh toggle telegram*", "Scratchpad Telegram"),
        ("*scratchpad-comms.sh toggle notes*", "Scratchpad Notes (micro)"),
        ("*scratchpad-comms.sh toggle terminal*", "Scratchpad Terminal"),
        ("*scratchpad-comms.sh escape*", "Fermer scratchpad actif"),
        ("*snap-window.sh left*", "Snap gauche (½ écran)"), ("*snap-window.sh right*", "Snap droite (½ écran)"),
        ("*snap-window.sh up*", "Snap haut (½ écran)"), ("*snap-window.sh down*", "Snap bas (½ écran)"),
        ("*wal-backend-selector.sh*", "Backend Pywal"), ("*toggle-layout.sh*", "Changer le layout"),
        ("*lock-start.sh*", "Verrouiller la session"), ("*reload-all.sh*", "Recharger Hyprland"),
        ("*change-catppuccin-theme.sh*", "Changer le thème Catppuccin"), ("*uv run hyprmod*", "HyprMod"),
        ("*espace-travail-hyprland.sh*", "Espace de travail Hyprland"),
        ("*gestion-capot-ecrans.sh fermer*", "Mode capot fermé"), ("*gestion-capot-ecrans.sh ouvrir*", "Mode capot ouvert"),
        ("*island-shot.sh ocr*", "Lire le texte d'une zone"), ("*hyprquickshot-launch.sh*", "Capture rapide"),
        ("*quickshell -p *HyprQuickShot.qml*", "Capture rapide"),
        ("*ipc call dynamique-island quickRecord*", "Enregistrer l'écran"),
        ("*ipc call dynamique-island recordStop*", "Arrêter l'enregistrement"),
        ("*liens-rapides.sh*", "Liens rapides web"), ("*backup-usb.sh*", "Sauvegarde USB"),
        ("*toggle_output_mute.sh*", "Couper ou remettre le son"),
        ("playerctl next*", "Titre suivant"), ("playerctl previous*", "Titre précédent"),
        ("playerctl play-pause*", "Lecture ou pause"), ("*auto-backlight.sh cycle*", "Cycle rétroéclairage clavier"),
        ("*auto-backlight.sh up*", "Augmenter rétroéclairage clavier"),
        ("*auto-backlight.sh down*", "Baisser rétroéclairage clavier"), ("*toggle-touchpad.sh*", "Basculer le touchpad"),
        ("hyprctl -q keyword cursor:zoom_factor 1*", "Réinitialiser zoom curseur"),
        ("hyprctl -q keyword cursor:zoom_factor*", "Ajuster zoom curseur")]
DIRECTIONS = {"l": "Gauche", "left": "Gauche", "r": "Droite", "right": "Droite", "u": "Haut", "up": "Haut",
              "d": "Bas", "down": "Bas", "b": "Précédent", "f": "Suivant", "toggle": "Toggle"}


def humanize(command):
    token = command.split(" ", 1)[0].rsplit("/", 1)[-1]
    if token.endswith(".sh"):
        token = token[:-3]
    return capitalize_words(token.replace("-", " ").replace("_", " "))


def describe_exec(command):
    for pattern, label in EXEC:
        if fnmatch.fnmatchcase(command, pattern):
            return label
    return humanize(command)


def describe_dispatch(d, args):
    args = (args or "").strip()
    direc = DIRECTIONS.get(args, args)
    table = {
        "killactive": ("Fermer fenêtre active", "Ferme la fenêtre courante"),
        "togglefloating": ("Basculer fenêtre flottante", f"Mode {args}" if args else ""),
        "fullscreen": ("Basculer plein écran", f"Mode {args}" if args else ""),
        "togglegroup": ("Basculer groupe", "Ouvre ou ferme le groupage"),
        "lockactivegroup": ("Verrouiller groupe actif", args or "Toggle"),
        "moveoutofgroup": ("Sortir du groupe", "Retire la fenêtre du groupe"),
        "moveintogroup": ("Entrer dans un groupe", direc),
        "changegroupactive": ("Changer d'onglet", direc),
        "togglesplit": ("Basculer split", "Change l'orientation du split"),
        "layoutmsg": ("Commande layout", args),
        "movefocus": ("Déplacer le focus", direc),
        "movewindoworgroup": ("Déplacer fenêtre ou groupe", direc),
        "movewindow": ("Déplacer fenêtre", direc),
        "resizeactive": ("Redimensionner la fenêtre", args),
        "togglespecialworkspace": ("Afficher ou masquer scratchpad", args or "special"),
        "exit": ("Quitter Hyprland", "Fermer la session graphique"),
    }
    if d == "exec":
        return describe_exec(args), args
    if d == "workspace":
        if args == "e+1":
            return "Workspace suivant", "Défilement avant"
        if args == "e-1":
            return "Workspace précédent", "Défilement arrière"
        return f"Aller au workspace {args}", "Navigation workspace"
    if d == "movetoworkspace":
        if args == "special":
            return "Envoyer au scratchpad", "Workspace spécial"
        return f"Envoyer vers workspace {args}", "Déplacement de fenêtre"
    if d in table:
        return table[d]
    return capitalize_words(d.replace("_", " ")), args


def table_args(a):
    if isinstance(a, dict):
        return " ".join(f"{k}={a[k]}" for k in sorted(a))
    return "" if a is None else str(a)


def legacy(action):
    """Action notée par l'index → (genre, commande ou dispatcher, arguments), comme l'ancien faux hl."""
    nom, a = action.get("nom", ""), action.get("args")
    d = a if isinstance(a, dict) else {}
    if nom == "exec_cmd":
        return "exec", str(a or ""), ""
    if nom == "event" and isinstance(a, str) and a.startswith("ile "):
        # keybindings.lua convertit « qs … ipc call dynamique-island X » en événement « ile X » : on rend la commande d'origine.
        return "exec", "qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island " + a[4:], ""
    if nom in ("fonction", "inconnu"):
        return nom, "", ""
    simple = {
        "layout": lambda: ("togglesplit", "") if a == "togglesplit" else ("layoutmsg", table_args(a)),
        "focus": lambda: ("movefocus", d["direction"]) if "direction" in d else
                         (("workspace", d["workspace"]) if "workspace" in d else ("movefocus", "")),
        "exit": lambda: ("exit", ""),
        "workspace.toggle_special": lambda: ("togglespecialworkspace", table_args(a) or "special"),
        "group.toggle": lambda: ("togglegroup", ""),
        "group.lock": lambda: ("lockactivegroup", d.get("action") or (a if isinstance(a, str) else "") or "toggle"),
        "group.prev": lambda: ("changegroupactive", "b"),
        "group.next": lambda: ("changegroupactive", "f"),
        "group.move_window": lambda: ("movewindoworgroup", table_args(a)),
        "window.close": lambda: ("killactive", ""),
        "window.float": lambda: ("togglefloating", d.get("action", "")),
        "window.fullscreen": lambda: ("fullscreen", d.get("mode", "")),
        "window.move": lambda: ("movetoworkspace", d["workspace"]) if "workspace" in d else
                               ("movewindow", d.get("direction", "")),
        "window.resize": lambda: ("resizeactive", table_args(a)),
        "window.drag": lambda: ("movewindow", "drag"),
    }
    if nom in simple:
        disp, args = simple[nom]()
        return "dispatch", disp, args
    return "dispatch", nom.rsplit(".", 1)[-1], table_args(a)


def kind_of(e):
    if e.get("souris"):
        return "bindm"
    if e.get("verrou") and e.get("repete"):
        return "bindel"
    if e.get("repete"):
        return "binde"
    if e.get("verrou"):
        return "bindl"
    return "bind"


KIND_LABEL = {"bindm": "Souris", "binde": "Répétition", "bindel": "Média", "bindl": "Événement"}


def raccourcir(texte):
    """Premier morceau d'un commentaire, pour un libellé court."""
    for sep in (" : ", " ; ", ". "):
        texte = texte.split(sep, 1)[0]
    texte = texte.rstrip(" .")
    return texte if len(texte) <= 70 else texte[:67].rsplit(" ", 1)[0] + "…"


# ── Sections et sous-sections déduites des commentaires (reprise de load_line_context) ───────────────────
def contexte_lignes(path):
    sections, subsections, raws = {}, {}, {}
    section = subsection = ""
    after = False
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError:
        lines = []
    norm = {"Espaces de travail & scratchpad": "Espaces & scratchpad",
            "Captures & enregistrements": "Captures & vidéos",
            "Snap fenêtre (CTRL+SHIFT+Arrow)": "Fenêtres & layout"}
    for n, raw in enumerate(lines, 1):
        line = raw.strip()
        if line.startswith("-- ─"):
            after = True
        elif line.startswith("--"):
            payload = line[2:].strip()
            if payload:
                if after:
                    section, subsection = norm.get(payload, payload), ""
                else:
                    subsection = payload
            after = False
        elif line:
            after = False
        sections[n], subsections[n], raws[n] = section, subsection, line
    return sections, subsections, raws


MODE_LABELS = {"redimension": "Redimensionner (après Super+R)",
               "reglages-son": "Volume et luminosité (après Super+Ctrl+V)",
               "marque-poser": "Mémoriser une fenêtre (après Super+Maj+A)",
               "marque-aller": "Revenir à une fenêtre (après Super+A)",
               "lanceur": "Lanceur par lettre (après Super+Maj+Entrée)"}


def variables(path):
    """Variables d'env.lua (« local nom = "valeur" » ou « $nom = valeur »), remplacées dans les commandes affichées."""
    vals = {}
    try:
        lignes = path.read_text(encoding="utf-8").splitlines()
    except OSError:
        return vals
    for l in lignes:
        m = (re.match(r"^\$([A-Za-z0-9_]+)\s*=\s*(.+)$", l) or re.match(r'^local\s+([A-Za-z0-9_]+)\s*=\s*"(.*)"\s*$', l)
             or re.match(r"^local\s+([A-Za-z0-9_]+)\s*=\s*'(.*)'\s*$", l))
        if m and m.group(2).split("#", 1)[0].strip():
            vals[m.group(1)] = m.group(2).split("#", 1)[0].strip()
    return vals


def secours():
    fichier = Path(os.environ.get("HYPR_KEYBIND_FILE") or KEYBINDS)
    lua = next((b for b in ("lua5.4", "lua", "luajit") if shutil.which(b)), None)
    out = []
    if lua and fichier.is_file():
        r = subprocess.run([lua, str(FAUX_HL), str(fichier)], capture_output=True, text=True)
        sys.stderr.write(r.stderr)
        vals = variables(Path(os.environ.get("HYPR_ENV_FILE") or HOME / ".config/hypr/configs/env.lua"))
        sections, subsections, raws = contexte_lignes(fichier)
        for ligne in r.stdout.split("\n"):
            f = ligne.split("\x1f", 5)
            if not f[0]:
                continue
            f += [""] * (6 - len(f))
            n, kind, combo, genre, p1, p2 = int(f[0]), f[1], f[2], f[3], f[4], f[5]
            deplie = p1
            for nom, val in vals.items():
                deplie = deplie.replace("$" + nom, val)
            if genre == "exec":
                action, detail = describe_exec(p1), deplie
            elif genre == "dispatch":
                action, detail = describe_dispatch(p1, p2)
            else:
                action, detail = capitalize_words(genre.replace("-", " ")), deplie
            out.append({"order": len(out) + 1, "line": n, "kind": kind, "kindLabel": KIND_LABEL.get(kind, "Clavier"),
                        "section": sections.get(n, ""), "subsection": subsections.get(n, ""), "combo": format_combo(combo),
                        "action": action, "detail": detail, "raw": raws.get(n, "")})
    json.dump(out, sys.stdout, ensure_ascii=False)


def main():
    try:
        index = json.loads(INDEX.read_text(encoding="utf-8"))
        entrees = index.get("raccourcis") or []
        if not isinstance(entrees, list) or not entrees:
            raise ValueError("index vide")
    except (OSError, ValueError):
        return secours()

    # Liste réelle : ne garder que les raccourcis encore actifs (un rechargement raté laisserait un index périmé).
    vivants = None
    try:
        live = json.loads(subprocess.run(["hyprctl", "-j", "binds"], capture_output=True, text=True, timeout=3).stdout)
        vivants = {}
        for b in live:
            k = (b.get("submap", ""), b.get("modmask"), str(b.get("key", "")))
            vivants[k] = vivants.get(k, 0) + 1
    except (OSError, ValueError, subprocess.SubprocessError):
        pass

    sections, subsections, raws = contexte_lignes(KEYBINDS)
    out, extra, order = [], [], 0
    for e in entrees:
        cle = (e.get("submap", ""), e.get("modmask"), str(e.get("touche", "")))
        if vivants is not None:
            if not vivants.get(cle):
                continue
            vivants[cle] -= 1
        genre, cmd, args = legacy(e.get("action") or {})
        kind = kind_of(e)
        combo = format_combo(e.get("touches", ""))
        if e.get("long"):
            combo += " (maintenir)"
        desc = e.get("description")
        if desc:
            action, detail = desc, ""
        elif genre == "exec":
            action, detail = describe_exec(cmd), cmd
        elif genre == "dispatch":
            action, detail = describe_dispatch(cmd, args)
        elif e.get("commentaire"):
            action, detail = raccourcir(e["commentaire"]), ""
        else:
            action, detail = "Fonction", ""
        fichier = e.get("fichier", "")
        principal = not e.get("submap") and Path(fichier).name == "keybindings.lua"
        if principal:
            n = int(e.get("ligne") or 0)
            order += 1
            out.append({"order": order, "line": n, "kind": kind, "kindLabel": KIND_LABEL.get(kind, "Clavier"),
                        "section": sections.get(n, ""), "subsection": subsections.get(n, ""), "combo": combo,
                        "action": action, "detail": detail, "raw": raws.get(n, "")})
        else:
            mode = e.get("submap", "")
            rec = {"order": 0, "line": 0, "kind": kind, "kindLabel": KIND_LABEL.get(kind, "Clavier"),
                   "section": "Modes à touches" if mode else "Autres raccourcis",
                   "subsection": MODE_LABELS.get(mode, f"Mode « {mode} »") if mode else Path(fichier).name,
                   "combo": combo, "action": action, "detail": detail, "raw": ""}
            rec["mode" if mode else "source"] = mode or Path(fichier).name
            extra.append(rec)

    # Lettres d'un même mode avec la même action (marques a…z) : une seule ligne « A … Z ».
    regroupes = []
    for rec in extra:
        prev = regroupes[-1] if regroupes else None
        lettre = len(rec["combo"]) == 1 and rec["combo"].isalpha()
        if prev and lettre and prev.get("mode") == rec.get("mode") and prev["action"] == rec["action"] \
                and prev.get("_lettres"):
            prev["_lettres"].append(rec["combo"])
            prev["combo"] = f"{prev['_lettres'][0].upper()} … {prev['_lettres'][-1].upper()}"
            continue
        if lettre:
            rec["_lettres"] = [rec["combo"]]
            rec["combo"] = rec["combo"].upper()
        regroupes.append(rec)
    for rec in regroupes:
        rec.pop("_lettres", None)
        order += 1
        rec["order"] = order
        out.append(rec)
    json.dump(out, sys.stdout, ensure_ascii=False)


if __name__ == "__main__":
    main()
