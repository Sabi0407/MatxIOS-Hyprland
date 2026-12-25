#!/usr/bin/env python3
# auth-info.py — carte pkexec de l'île : commande lancée en root par la demande pkexec la plus récente, programme qui l'a
# demandée (parents remontés, shells et enveloppes sautés) et commande destructrice ou non. Une ligne JSON ; {} sans pkexec.
import json, os, re, shlex, subprocess

SAUTES = {"bash", "sh", "zsh", "dash", "fish", "sudo", "env", "timeout", "flock", "nohup", "setsid", "xargs",
          "systemd-run", "run-parts", "pkexec", "stdbuf", "nice", "ionice"}
INTERPRETES = {"bash", "sh", "zsh", "dash", "python3", "python", "perl"}
DANGER_PROG = re.compile(r"^(mkfs(\..+)?|mke2fs|mkswap|mkntfs|mkexfatfs|dd|wipefs|sfdisk|fdisk|gdisk|sgdisk|parted|shred|blkdiscard|nvme)$")
DANGER_CRYPT = {"luksFormat", "erase", "reencrypt", "luksKillSlot", "luksRemoveKey", "luksErase", "convert"}
SHELLS = {"bash", "sh", "zsh", "dash"}
# Script « sh -c » : mots du shell qui laissent la place à une commande après eux, ceux qui sont suivis d'autre chose
# qu'une commande, et programmes sans intérêt dans le résumé (messages, contrôle).
MOTS_PUIS_CMD = {"if", "then", "else", "elif", "fi", "do", "done", "while", "until", "esac", "!", "{", "}", "time",
                 "exec", "command", "builtin"}
MOTS_SANS_CMD = {"for", "case", "select", "[", "[[", "test"}
SANS_INTERET = {"echo", "printf", "true", "false", ":", "set", "export", "local", "return", "exit", "shift", "read",
                "cd", "sleep", "unset", "trap", "wait"}
PONCT = set("();<>|&")


def lire(pid, f):
    try:
        with open(f"/proc/{pid}/{f}", "rb") as h:
            return h.read()
    except OSError:
        return b""


def args(pid):
    return [a.decode("utf-8", "replace") for a in lire(pid, "cmdline").split(b"\0") if a]


def parent(pid):
    s = lire(pid, "stat").decode(errors="replace")
    try:
        return int(s.rsplit(")", 1)[1].split()[1])
    except (IndexError, ValueError):
        return 0


def comm(pid):
    return lire(pid, "comm").decode(errors="replace").strip()


def commande(a):
    """Arguments de pkexec → vraie commande (options de pkexec et « env VAR=… » retirées)."""
    a = a[1:]
    while a and a[0].startswith("-"):
        a = a[2:] if a[0] in ("--user", "-u") else a[1:]
    if a and os.path.basename(a[0]) == "env":
        a = a[1:]
        while a and ("=" in a[0] or a[0].startswith("-")):
            a = a[1:]
    return a


def demandeur(pid):
    p = parent(pid)
    for _ in range(10):
        if p <= 1:
            return "système"
        c, a = comm(p), args(p)
        if c in ("quickshell", "qs", ".quickshell-wra"):
            return "l'île"
        if c in INTERPRETES and len(a) > 1:
            script = next((x for x in a[1:] if not x.startswith("-")), "")
            if script and "/" in script and a[1] != "-c":
                return os.path.basename(script)
        if c not in SAUTES and c not in INTERPRETES:
            return {"kitty": "le terminal (kitty)", "codium": "VSCodium", "code": "VSCodium"}.get(c, c)
        p = parent(p)
    return ""


def une_ligne(s):
    return re.sub(r"\s+", " ", s).strip()


def jetons(ligne):
    """Mots d'une ligne de shell, opérateurs (; && | > …) à part ; découpage simple si les guillemets sont déséquilibrés."""
    lx = shlex.shlex(ligne, posix=True, punctuation_chars=True)
    lx.whitespace_split = True
    lx.commenters = ""
    try:
        return list(lx)
    except ValueError:
        return ligne.split()


def deballer(t):
    """« script -qefc 'X' /dev/null » (pseudo-terminal pour les barres de progression) → mots de X."""
    if t and os.path.basename(t[0]) == "script":
        for i, x in enumerate(t[1:], 1):
            if (x in ("-c", "--command") or re.match(r"^-[a-zA-Z]*c$", x)) and i + 1 < len(t):
                return jetons(t[i + 1])
    return t


def programmes(t):
    """Programmes appelés dans une ligne : mots en position de commande, sans les affectations ni les fichiers de
    redirection."""
    progs, attend, fichier = [], True, False
    for x in t:
        if fichier:
            fichier = False
            continue
        if x and set(x) <= PONCT:
            if "<" in x or ">" in x:
                fichier = True
            else:
                attend = True
            continue
        if not attend:
            continue
        if x in MOTS_PUIS_CMD or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", x):
            continue
        attend = False
        if x not in MOTS_SANS_CMD:
            progs.append(os.path.basename(x))
    return progs


def dangereux(prog, mots):
    if DANGER_PROG.match(prog):
        return True
    if prog == "cryptsetup" and any(x in DANGER_CRYPT for x in mots):
        return True
    return prog == "rm" and any(re.match(r"^-[a-zA-Z]*[rRf]", x) or x in ("--recursive", "--force") for x in mots)


def script_shell(cmd):
    """Script de « sh -c SCRIPT » (options groupées comme -ec comprises), sinon None."""
    if os.path.basename(cmd[0]) not in SHELLS:
        return None
    for i, x in enumerate(cmd[1:], 1):
        if re.match(r"^-[a-zA-Z]*c[a-zA-Z]*$", x):
            return cmd[i + 1] if i + 1 < len(cmd) else None
        if not x.startswith("-"):
            return None
    return None


def decouper(script):
    """Commandes d'un script : coupé aux retours à la ligne et aux « ; » hors guillemets et hors parenthèses, sans les
    commentaires. Guillemets non refermés : le reste du script forme le dernier morceau."""
    morceaux, cur, q, prof, i, n = [], [], "", 0, 0, len(script)
    while i < n:
        c = script[i]
        if q:
            cur.append(c)
            if c == q:
                q = ""
        elif c in "'\"":
            q = c
            cur.append(c)
        elif c == "#" and (not cur or cur[-1] in " \t"):
            while i < n and script[i] != "\n":
                i += 1
            continue
        elif c in ";\n" and prof == 0:
            morceaux.append("".join(cur))
            cur = []
        else:
            if c == "(":
                prof += 1
            elif c == ")" and prof > 0:
                prof -= 1
            cur.append(c)
        i += 1
    morceaux.append("".join(cur))
    return [m.strip() for m in morceaux if m.strip()]


def resume_script(script):
    """Résumé sur une ligne : première vraie commande telle qu'écrite, puis les autres programmes appelés.
    Commentaires, « set -e », mots du shell seuls (then, fi, done…) et messages (echo sans redirection) sont retirés."""
    lignes, progs_tous, danger = [], [], False
    for morceau in decouper(script):
        if re.match(r"^set\s+[-+][a-zA-Z]+$", morceau):
            continue
        brut = jetons(morceau)
        t = deballer(brut)
        progs = programmes(t)
        danger = danger or any(dangereux(p, t) for p in progs)
        redirige = any(x and set(x) <= PONCT and ">" in x for x in t)
        if not redirige and all(p in SANS_INTERET for p in progs):
            continue
        lignes.append((morceau if t is brut else " ".join(shlex.quote(x) for x in t), progs))
        progs_tous += [p for p in progs if p not in SANS_INTERET]
    if not lignes:
        return une_ligne(" ; ".join(decouper(script))) or "(script vide)", "", danger
    tete, progs = lignes[0]
    tete = une_ligne(tete)
    vus, autres = set(progs), []
    for p in progs_tous:
        if p not in vus:
            vus.add(p)
            autres.append(p)
    prog = next((p for p in progs if p not in SANS_INTERET), progs[0] if progs else "")
    return tete + (" · puis " + ", ".join(autres) if autres else ""), prog, danger


def main():
    r = subprocess.run(["pgrep", "-n", "-x", "pkexec"], capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout.strip():
        print("{}")
        return
    pid = int(r.stdout.split()[0])
    cmd = commande(args(pid))
    if not cmd:
        print("{}")
        return
    prog = os.path.basename(cmd[0])
    danger = dangereux(prog, cmd[1:])
    script = script_shell(cmd)
    if script is not None:
        affiche, prog_script, danger_script = resume_script(script)
        prog = prog_script or prog
        danger = danger or danger_script
    else:
        affiche = une_ligne(" ".join([prog] + [shlex.quote(x) for x in cmd[1:]]))
    if len(affiche) > 300:
        affiche = affiche[:299] + "…"
    print(json.dumps({"cmd": affiche, "prog": prog, "by": demandeur(pid), "danger": danger}, ensure_ascii=False))


if __name__ == "__main__":
    main()
