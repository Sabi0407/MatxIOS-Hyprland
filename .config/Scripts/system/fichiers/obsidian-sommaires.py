#!/usr/bin/env python3
"""Sommaires Obsidian automatiques (vaults Cours et Perso).

Pour chaque dossier qui contient des notes (.md) ou des sous-dossiers qui en contiennent :
  - crée « sommaire.md » s'il n'existe pas ;
  - remet à jour les sommaires qui portent le marqueur <!-- auto-sommaire --> (liste des notes et des sous-dossiers).

Les sommaires écrits à la main (sans marqueur) gardent leur contenu : le sommaire du homelab, par exemple, a des
annotations. Dans les vaults de BLOCK_VAULTS (Perso), ils reçoivent seulement, à la fin, un bloc entre
<!-- auto-debut --> et <!-- auto-fin --> : petit lien « + Nouvelle note » et liste des notes / sous-dossiers qui n'y sont pas
encore liés. Pour qu'un sommaire devienne entièrement automatique, ajoute le marqueur <!-- auto-sommaire -->.
La date « Mise à jour » ne change que si le contenu change (pas de bruit dans git).

Usage : obsidian-sommaires.py [--dry] [--vault Cours|Perso]
"""
import argparse
import os
import re
import sys
import time
from urllib.parse import quote

HOME = os.path.expanduser("~")
VAULTS = {"Cours": os.path.join(HOME, "Documents", "Cours"), "Perso": os.path.join(HOME, "Documents", "Perso")}
MARK = "<!-- auto-sommaire -->"
BEG = "<!-- auto-debut -->"
END = "<!-- auto-fin -->"
# Vaults où les sommaires écrits à la main reçoivent un bloc automatique (lien « Nouvelle note » + notes non listées),
# sans que leur contenu soit modifié.
BLOCK_VAULTS = {"Perso"}
IGNORE_DIRS = {"Images", "Ressources", "Modèles", "attachments", "node_modules"}
IGNORE_NOTES = {"sommaire.md", "00-Index-Global.md"}
ROOT_NAME = "Sommaire Vault"


def notes_of(path):
    try:
        names = os.listdir(path)
    except OSError:
        return []
    return sorted((n for n in names if n.endswith(".md") and n not in IGNORE_NOTES
                   and os.path.isfile(os.path.join(path, n))), key=str.casefold)


def subdirs_of(path):
    try:
        names = os.listdir(path)
    except OSError:
        return []
    return sorted((n for n in names if not n.startswith(".") and n not in IGNORE_DIRS
                   and os.path.isdir(os.path.join(path, n))), key=str.casefold)


_elig = {}


def eligible(path):
    """Vrai si le dossier contient des notes, ou un sous-dossier qui en contient."""
    if path in _elig:
        return _elig[path]
    ok = bool(notes_of(path)) or any(eligible(os.path.join(path, d)) for d in subdirs_of(path))
    _elig[path] = ok
    return ok


def link(rel, title):
    return "[[%s|%s]]" % (rel, title)


def build(vault, root, path, old):
    rel = os.path.relpath(path, root)
    name = os.path.basename(path)
    parent_rel = os.path.dirname(rel)
    if parent_rel in ("", "."):
        nav = "- [[%s|Sommaire global]]" % ROOT_NAME
    else:
        nav = "- " + link(parent_rel + "/sommaire", "Sommaire " + os.path.basename(parent_rel))
    # Une navigation déjà présente (écrite à la main ou par un ancien générateur) est conservée telle quelle.
    if old:
        m = re.search(r"## Navigation\n\n(.*?)\n\n## ", old, re.S)
        if m and m.group(1).strip() and "## " not in m.group(1):
            nav = m.group(1)
    new_url = "obsidian://new?vault=%s&file=%s" % (quote(vault), quote(rel + "/Nouvelle note"))
    lines = ["---", "cssclasses:", "  - sommaire", "---", "", "# Sommaire - " + name, "",
             "Mise à jour : @@DATE@@", "", "## Navigation", "", nav, "",
             ]
    # (24/11/2026) plus de section « Notes du dossier » : la liste des notes est dans l'explorateur de fichiers.
    subs = [d for d in subdirs_of(path) if eligible(os.path.join(path, d))]
    if subs:
        lines += ["## Sous-dossiers", ""]
        for d in subs:
            lines.append("- " + link((rel + "/" + d + "/sommaire").replace("\\", "/"), d))
    # Lien discret en fin de page (style .sommaire p > a.external-link:only-child), plus de section « Créer ».
    lines += ["", "[+ Nouvelle note](%s)" % new_url, "", MARK, ""]
    return "\n".join(lines)


def targets_of(text):
    """Cibles des liens [[…]] d'un texte : chemins complets et noms de notes."""
    full, base = set(), set()
    for m in re.finditer(r"\[\[([^\]|#]+)", text):
        t = m.group(1).strip()
        full.add(t)
        base.add(t.rsplit("/", 1)[-1])
    return full, base


def block(vault, root, path, curated):
    """Bloc automatique d'un sommaire écrit à la main."""
    rel = os.path.relpath(path, root).replace("\\", "/")
    full, base = targets_of(curated)
    lines = [BEG, ""]
    miss = [n[:-3] for n in notes_of(path) if (rel + "/" + n[:-3]) not in full and n[:-3] not in base]
    if miss:
        lines += ["## Notes non listées plus haut", ""]
        lines += ["- " + link(rel + "/" + n, n) for n in miss]
        lines.append("")
    subs = [d for d in subdirs_of(path) if eligible(os.path.join(path, d))
            and not any(t.startswith(rel + "/" + d + "/") for t in full)]
    if subs:
        lines += ["## Sous-dossiers non listés plus haut", ""]
        lines += ["- " + link(rel + "/" + d + "/sommaire", d) for d in subs]
        lines.append("")
    lines += ["[+ Nouvelle note](obsidian://new?vault=%s&file=%s)" % (quote(vault), quote(rel + "/Nouvelle note")), "", END]
    return "\n".join(lines)


def strip_date(s):
    return re.sub(r"^Mise à jour : .*$", "Mise à jour : @@DATE@@", s, flags=re.M)


def run(vault, dry):
    root = VAULTS[vault]
    created, updated = [], []
    for cur, dirs, _files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in IGNORE_DIRS)
        target = os.path.join(cur, "sommaire.md")
        if cur == root:
            continue
        if not eligible(cur):
            # Dossier vidé : un sommaire automatique existant est quand même remis à jour (« Aucune note »).
            try:
                if MARK not in open(target, encoding="utf-8").read():
                    continue
            except OSError:
                continue
        old = None
        if os.path.exists(target):
            old = open(target, encoding="utf-8").read()
            if MARK not in old:
                if vault not in BLOCK_VAULTS:
                    continue  # sommaire écrit à la main : on n'y touche pas
                if BEG in old and END in old:
                    head = old[:old.index(BEG)].rstrip("\n")
                    tail = old[old.index(END) + len(END):].lstrip("\n")
                else:
                    head, tail = old.rstrip("\n"), ""
                new = head + "\n\n" + block(vault, root, cur, head + "\n" + tail) + "\n"
                if tail:
                    new += "\n" + tail
                if new == old:
                    continue
                updated.append(os.path.relpath(target, root))
                if not dry:
                    tmp = target + ".tmp"
                    with open(tmp, "w", encoding="utf-8") as f:
                        f.write(new)
                    os.replace(tmp, target)
                continue
        content = build(vault, root, cur, old)
        if old is not None and strip_date(old) == content.replace(
                "Mise à jour : @@DATE@@", "Mise à jour : @@DATE@@"):
            continue
        content = content.replace("@@DATE@@", time.strftime("%Y-%m-%d %H:%M:%S"))
        (updated if old is not None else created).append(os.path.relpath(target, root))
        if not dry:
            tmp = target + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                f.write(content)
            os.replace(tmp, target)
    return created, updated


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry", action="store_true")
    ap.add_argument("--vault", choices=sorted(VAULTS))
    a = ap.parse_args()
    for v in ([a.vault] if a.vault else sorted(VAULTS)):
        if not os.path.isdir(VAULTS[v]):
            continue
        c, u = run(v, a.dry)
        for f in c:
            print("%s: créé    %s" % (v, f))
        for f in u:
            print("%s: mis à jour %s" % (v, f))
    return 0


if __name__ == "__main__":
    sys.exit(main())
