#!/usr/bin/env python3
# auth-info.py — carte pkexec de l'île : commande lancée en root par la demande pkexec la plus récente, programme qui l'a
# demandée (parents remontés, shells et enveloppes sautés) et commande destructrice ou non. Une ligne JSON ; {} sans pkexec.
import json
import os
import re
import shlex
import subprocess

SAUTES = {"bash", "sh", "zsh", "dash", "fish", "sudo", "env", "timeout", "flock", "nohup", "setsid", "xargs",
          "systemd-run", "run-parts", "pkexec", "stdbuf", "nice", "ionice"}
INTERPRETES = {"bash", "sh", "zsh", "dash", "python3", "python", "perl"}
DANGER_PROG = re.compile(r"^(mkfs(\..+)?|mke2fs|mkswap|mkntfs|mkexfatfs|dd|wipefs|sfdisk|fdisk|gdisk|sgdisk|parted|shred|blkdiscard|nvme)$")
DANGER_CRYPT = {"luksFormat", "erase", "reencrypt", "luksKillSlot", "luksRemoveKey", "luksErase", "convert"}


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
    danger = bool(DANGER_PROG.match(prog))
    if prog == "cryptsetup" and any(x in DANGER_CRYPT for x in cmd[1:]):
        danger = True
    if prog == "rm" and any(re.match(r"^-[a-zA-Z]*[rRf]", x) or x in ("--recursive", "--force") for x in cmd[1:]):
        danger = True
    affiche = " ".join([prog] + [shlex.quote(x) for x in cmd[1:]])
    print(json.dumps({"cmd": affiche[:300], "prog": prog, "by": demandeur(pid), "danger": danger}, ensure_ascii=False))


if __name__ == "__main__":
    main()
