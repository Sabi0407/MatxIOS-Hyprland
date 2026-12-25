# Thème VSCodium « Île » tiré de la palette du fond d'écran ; appelé par wallcolors.py à chaque changement de fond.
# Le thème est une petite extension locale (local.ile-palette) : VSCodium surveille son fichier et le recharge seul.
# 23/12/2026 : parenthèses aux couleurs de la palette, mots-clés en italique, couleur des dossiers du thème d'icônes Material
# = accent (settings.json), et ~/.config/VSCodium/ile-ui.css (panneaux flottants arrondis, filigrane de l'île) branché dans
# VSCodium par /usr/local/sbin/vscodium-ile-css (crochet pacman ; installation : Scripts/system/outils/vscodium-css-root.sh).
import colorsys
import glob
import json
import os
import re
import urllib.parse

NOM = "Île (fond d'écran)"


def _rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def _hex(r, g, b):
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def theme(p):
    """p : palette de l'île (mêmes clés que colors.json)."""
    teinte = colorsys.rgb_to_hls(*_rgb(p["primary"]))[0] * 360

    def ton(deg, l=0.76, s=0.62):
        return _hex(*colorsys.hls_to_rgb((deg % 360) / 360, l, s))

    accent, texte, doux, terne = p["primary"], p["cream"], p["subtle"], p["dim"]
    fond, fond2 = p["surface"], p["surface_container_low"]
    carte, champ = p["surface_container"], p["surface_container_high"]
    # Teintes de code réparties autour de celle de l'accent : le code reste coloré même sur un fond gris.
    chaine, nombre, fonction, classe = ton(teinte - 100, 0.74, 0.50), ton(teinte + 150), ton(teinte - 38), ton(teinte + 48, 0.80)

    couleurs = {
        "focusBorder": accent + "66", "foreground": texte, "descriptionForeground": doux, "disabledForeground": terne,
        "errorForeground": ton(5), "widget.shadow": "#00000080", "selection.background": accent + "55",
        "icon.foreground": p["icon_dim"], "textLink.foreground": accent, "textLink.activeForeground": accent,
        "button.background": accent, "button.foreground": p["surface"], "button.hoverBackground": accent + "dd",
        "button.secondaryBackground": champ, "button.secondaryForeground": texte,
        "checkbox.background": champ, "checkbox.border": p["outline_variant"],
        "input.background": champ, "input.foreground": texte, "input.border": "#00000000",
        "input.placeholderForeground": terne, "inputOption.activeBorder": accent, "inputOption.activeBackground": accent + "33",
        "dropdown.background": champ, "dropdown.border": "#00000000",
        "progressBar.background": accent, "badge.background": accent, "badge.foreground": p["surface"],
        "scrollbar.shadow": "#00000000", "scrollbarSlider.background": texte + "22",
        "scrollbarSlider.hoverBackground": texte + "3a", "scrollbarSlider.activeBackground": texte + "55",
        "list.activeSelectionBackground": accent + "33", "list.activeSelectionForeground": p["bright"],
        "list.inactiveSelectionBackground": accent + "22", "list.hoverBackground": texte + "10",
        "list.focusOutline": "#00000000", "list.highlightForeground": accent,
        "activityBar.background": fond, "activityBar.foreground": accent, "activityBar.inactiveForeground": terne,
        "activityBar.activeBorder": accent, "activityBar.border": "#00000000",
        "activityBarBadge.background": accent, "activityBarBadge.foreground": p["surface"],
        "sideBar.background": fond, "sideBar.foreground": doux, "sideBar.border": "#00000000",
        "sideBarTitle.foreground": texte, "sideBarSectionHeader.background": "#00000000",
        "sideBarSectionHeader.foreground": texte,
        "editorGroupHeader.tabsBackground": fond, "editorGroupHeader.noTabsBackground": fond,
        "editorGroupHeader.tabsBorder": "#00000000", "editorGroup.border": p["outline_variant"],
        "tab.activeBackground": carte, "tab.activeForeground": p["bright"], "tab.inactiveBackground": fond,
        "tab.inactiveForeground": terne, "tab.border": "#00000000", "tab.activeBorderTop": accent,
        "editor.background": fond2, "editor.foreground": texte, "editorCursor.foreground": accent,
        "editor.selectionBackground": accent + "40", "editor.inactiveSelectionBackground": accent + "22",
        "editor.selectionHighlightBackground": accent + "1e", "editor.wordHighlightBackground": texte + "18",
        "editor.findMatchBackground": nombre + "66", "editor.findMatchHighlightBackground": nombre + "33",
        "editor.lineHighlightBackground": texte + "0a", "editor.lineHighlightBorder": "#00000000",
        "editorLineNumber.foreground": p["faint"], "editorLineNumber.activeForeground": accent,
        "editorIndentGuide.background1": texte + "12", "editorIndentGuide.activeBackground1": accent + "55",
        "editorBracketMatch.background": accent + "22", "editorBracketMatch.border": accent + "88",
        # Paires de parenthèses : accent, puis deux teintes voisines de la palette ; guides de la paire courante assortis.
        "editorBracketHighlight.foreground1": accent, "editorBracketHighlight.foreground2": ton(teinte + 60, 0.78, 0.55),
        "editorBracketHighlight.foreground3": ton(teinte - 60, 0.76, 0.5), "editorBracketHighlight.foreground4": accent,
        "editorBracketHighlight.foreground5": ton(teinte + 60, 0.78, 0.55), "editorBracketHighlight.foreground6": ton(teinte - 60, 0.76, 0.5),
        "editorBracketHighlight.unexpectedBracket.foreground": ton(5, 0.65),
        "editorBracketPairGuide.activeBackground1": accent + "88", "editorBracketPairGuide.activeBackground2": ton(teinte + 60, 0.78, 0.55) + "88",
        "editorBracketPairGuide.activeBackground3": ton(teinte - 60, 0.76, 0.5) + "88",
        "editorWidget.background": carte, "editorWidget.border": p["outline_variant"],
        "editorSuggestWidget.selectedBackground": accent + "33", "editorOverviewRuler.border": "#00000000",
        "editorGutter.addedBackground": ton(130, 0.6, 0.5), "editorGutter.modifiedBackground": accent,
        "editorGutter.deletedBackground": ton(5, 0.65),
        "diffEditor.insertedTextBackground": ton(130, 0.5, 0.5) + "26", "diffEditor.removedTextBackground": ton(5, 0.5) + "26",
        "panel.background": fond, "panel.border": p["outline_variant"], "panelTitle.activeForeground": texte,
        "panelTitle.activeBorder": accent, "panelTitle.inactiveForeground": terne,
        "statusBar.background": fond, "statusBar.foreground": doux, "statusBar.border": "#00000000",
        "statusBar.noFolderBackground": fond,
        "titleBar.activeBackground": fond, "titleBar.activeForeground": texte, "titleBar.inactiveBackground": fond,
        "menu.background": carte, "menu.foreground": texte, "menu.selectionBackground": accent + "33",
        "menu.border": p["outline_variant"], "menu.separatorBackground": p["outline_variant"],
        "quickInput.background": carte, "quickInput.foreground": texte, "quickInputList.focusBackground": accent + "33",
        "notifications.background": carte, "notifications.foreground": texte, "peekView.border": accent,
        "peekViewEditor.background": carte, "peekViewResult.background": carte, "peekViewTitle.background": champ,
        "breadcrumb.foreground": terne, "breadcrumb.focusForeground": accent,
        "chat.requestBackground": carte, "textCodeBlock.background": champ, "textBlockQuote.background": carte,
        "textPreformat.foreground": fonction, "textPreformat.background": champ,
        "terminal.background": fond, "terminal.foreground": texte, "terminalCursor.foreground": accent,
        "terminal.ansiBlack": champ, "terminal.ansiBrightBlack": terne, "terminal.ansiWhite": doux,
        "terminal.ansiBrightWhite": p["bright"], "terminal.ansiBlue": accent, "terminal.ansiBrightBlue": accent,
    }
    for nom, deg in (("Red", 5), ("Green", 130), ("Yellow", 45), ("Magenta", 300), ("Cyan", 185)):
        couleurs["terminal.ansi" + nom] = ton(deg, 0.68)
        couleurs["terminal.ansiBright" + nom] = ton(deg, 0.78)

    def regle(portees, couleur=None, style=None):
        r = {}
        if couleur:
            r["foreground"] = couleur
        if style is not None:
            r["fontStyle"] = style
        return {"scope": portees, "settings": r}

    jetons = [
        regle(["comment", "punctuation.definition.comment"], terne, "italic"),
        regle(["keyword", "storage", "storage.type", "storage.modifier", "variable.language"], accent, "italic"),
        regle(["keyword.operator"], None, ""),
        regle(["keyword.operator", "punctuation", "meta.brace"], doux),
        regle(["string", "string.quoted", "string.template", "markup.inline.raw"], chaine),
        regle(["constant.numeric", "constant.language", "constant.character", "support.constant"], nombre),
        regle(["entity.name.function", "support.function", "meta.function-call.generic"], fonction),
        regle(["entity.name.type", "entity.name.class", "support.type", "support.class", "entity.other.inherited-class"], classe),
        regle(["variable", "meta.definition.variable.name", "entity.name.variable"], texte),
        regle(["variable.parameter"], p["bright"], "italic"),
        regle(["variable.other.property", "support.type.property-name", "entity.name.tag.yaml"], ton(teinte - 18, 0.84, 0.45)),
        regle(["entity.name.tag", "punctuation.definition.tag"], accent),
        regle(["entity.other.attribute-name"], fonction, "italic"),
        regle(["markup.heading", "entity.name.section"], accent, "bold"),
        regle(["markup.bold"], None, "bold"),
        regle(["markup.italic"], None, "italic"),
        regle(["markup.underline.link", "string.other.link"], fonction),
        regle(["markup.inserted"], ton(130)),
        regle(["markup.deleted"], ton(5)),
        regle(["invalid"], ton(5)),
    ]
    return {"name": NOM, "type": "dark", "semanticHighlighting": True, "colors": couleurs, "tokenColors": jetons}


def css(p):
    """Feuille de style ajoutée à VSCodium : panneaux flottants (coins arrondis découpés, écart couleur du fond) et
    filigrane de l'île sur l'éditeur vide. Sans effet tant que vscodium-ile-css ne l'a pas branchée."""
    accent, fond = p["primary"], p["surface"]
    r, g, b = _rgb(fond)
    # Écart plus sombre que les panneaux ; sur un fond noir (noir profond), légèrement teinté d'accent sinon il serait invisible.
    if max(r, g, b) < 0.06:
        ar, ag, ab = _rgb(accent)
        ecart = _hex(r + (ar - r) * 0.09, g + (ag - g) * 0.09, b + (ab - b) * 0.09)
    else:
        ecart = _hex(r * 0.55, g * 0.55, b * 0.55)
    logo = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 80"><rect x="20" y="22" width="160" height="36" rx="18" '
            'fill="%s" fill-opacity="0.10" stroke="%s" stroke-opacity="0.55" stroke-width="2"/><circle cx="148" cy="40" r="7" '
            'fill="%s" fill-opacity="0.8"/><rect x="44" y="37" width="70" height="6" rx="3" fill="%s" fill-opacity="0.45"/></svg>'
            % (accent, accent, accent, accent))
    uri = "data:image/svg+xml;utf8," + urllib.parse.quote(logo)
    return """/* Généré par vscodium_theme.py (thème Île) : ne pas modifier à la main. */
/* Panneaux flottants : chaque partie est découpée en carte arrondie, l'écart laisse voir le fond, plus sombre. */
.monaco-workbench { background-color: %(ecart)s !important; }
.monaco-workbench .part.sidebar, .monaco-workbench .part.auxiliarybar, .monaco-workbench .part.panel,
.monaco-workbench .part.activitybar, .monaco-workbench .part.editor > .content { clip-path: inset(4px round 14px); }
/* Palette de commandes, suggestions, survols, recherche, notifications et menus : arrondis et ombre douce. */
.monaco-workbench .quick-input-widget { border-radius: 16px !important; overflow: hidden; box-shadow: 0 14px 40px rgba(0, 0, 0, 0.5) !important; }
.monaco-workbench .suggest-widget, .monaco-workbench .monaco-hover, .monaco-workbench .find-widget,
.monaco-workbench .notification-toast, .monaco-workbench .notifications-center { border-radius: 12px !important; overflow: hidden; }
.monaco-menu-container .monaco-menu, .context-view .monaco-menu { border-radius: 12px !important; overflow: hidden; }
/* Filigrane de l'éditeur vide : l'île à la couleur de l'accent à la place du logo. */
.monaco-workbench .part.editor > .content .editor-group-watermark .letterpress {
    background-image: url("%(uri)s") !important; background-size: contain !important; background-position: center !important;
    background-repeat: no-repeat !important; opacity: 0.7; }
""" % {"ecart": ecart, "uri": uri}


def icones(accent):
    """Couleur des dossiers du thème d'icônes Material = accent (settings.json de VSCodium, relu à chaud)."""
    p = os.path.expanduser("~/.config/VSCodium/User/settings.json")
    try:
        s = open(p, encoding="utf-8").read()
    except OSError:
        return
    ligne = '    "material-icon-theme.folders.color": "%s",' % accent
    if '"material-icon-theme.folders.color"' in s:
        s2 = re.sub(r'(?m)^\s*"material-icon-theme\.folders\.color"\s*:\s*"[^"]*",?', ligne, s, count=1)
    else:
        s2 = re.sub(r'(?m)^(\s*"workbench\.iconTheme"\s*:.*)$', lambda m: m.group(1) + "\n" + ligne, s, count=1)
    if s2 != s:
        tmp = p + ".tmp"
        open(tmp, "w", encoding="utf-8").write(s2)
        os.replace(tmp, p)


def ecrire(palette):
    """Réécrit le thème de l'extension installée ; sans effet si elle ne l'est pas."""
    try:
        cible = os.path.expanduser("~/.config/VSCodium/ile-ui.css")
        open(cible + ".tmp", "w", encoding="utf-8").write(css(palette))
        os.replace(cible + ".tmp", cible)
        icones(palette["primary"])
    except Exception:
        pass
    for dossier in glob.glob(os.path.expanduser("~/.vscode-oss/extensions/local.ile-palette-*/themes")):
        with open(os.path.join(dossier, "ile.json"), "w", encoding="utf-8") as f:
            json.dump(theme(palette), f, ensure_ascii=False, indent=1)
            f.write("\n")
