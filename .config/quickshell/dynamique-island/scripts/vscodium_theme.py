# Thème VSCodium « Île » tiré de la palette du fond d'écran ; appelé par wallcolors.py à chaque changement de fond.
# Le thème est une petite extension locale (local.ile-palette) : VSCodium surveille son fichier et le recharge seul.
import colorsys
import glob
import json
import os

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
        regle(["keyword", "storage", "storage.type", "storage.modifier", "variable.language"], accent),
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


def ecrire(palette):
    """Réécrit le thème de l'extension installée ; sans effet si elle ne l'est pas."""
    for dossier in glob.glob(os.path.expanduser("~/.vscode-oss/extensions/local.ile-palette-*/themes")):
        with open(os.path.join(dossier, "ile.json"), "w", encoding="utf-8") as f:
            json.dump(theme(palette), f, ensure_ascii=False, indent=1)
            f.write("\n")
