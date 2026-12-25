#!/usr/bin/env python3
# faux-greetd.py SOCKET [JOURNAL] — faux greetd pour essayer l'écran de connexion sans rien installer ni se connecter.
# Même protocole que greetd (socket UNIX ; longueur sur 4 octets dans l'ordre de la machine, puis JSON). Il imite la pile PAM
# prévue pour la vraie connexion :
#   mot de passe « test » → accepté ; un autre → refusé (après 1 s, comme pam_unix) ;
#   réponse vide (Entrée sur un champ vide) → « Touche ta YubiKey », puis toucher simulé au bout de 2,5 s → accepté.
# Le démarrage de session est noté dans le journal tel que greetd 0.10.3 le lancerait (cmd collé avec des espaces derrière un
# préfixe qui lit les profils, puis /bin/sh -c), avec une vérification de syntaxe. Rien n'est lancé, sauf avec
# FAUX_GREETD_EXECUTER=1 et une commande d'essai (jamais une ligne qui contient « hyprland ») : elle tourne alors dans un
# environnement réduit, proche de celui que greetd donne à la session.
import json
import os
import pwd
import shlex
import signal
import socket
import struct
import subprocess
import sys
import time

PROFIL = "[ -f /etc/profile ] && . /etc/profile; [ -f $HOME/.profile ] && . $HOME/.profile; exec "

CHEMIN = sys.argv[1]
JOURNAL = sys.argv[2] if len(sys.argv) > 2 else None


def note(texte):
    ligne = time.strftime("%H:%M:%S ") + texte
    print(ligne, flush=True)
    if JOURNAL:
        with open(JOURNAL, "a", encoding="utf-8") as f:
            f.write(ligne + "\n")


def recevoir(conn, n):
    data = b""
    while len(data) < n:
        bloc = conn.recv(n - len(data))
        if not bloc:
            return None
        data += bloc
    return data


def lire(conn):
    tete = recevoir(conn, 4)
    if tete is None:
        return None
    corps = recevoir(conn, struct.unpack("=I", tete)[0])
    return None if corps is None else json.loads(corps)


def ecrire(conn, obj):
    data = json.dumps(obj).encode()
    conn.sendall(struct.pack("=I", len(data)) + data)


def lancer(cmd, env):
    ligne = PROFIL + " ".join(cmd)
    note("LANCERAIT : /bin/sh -c " + shlex.quote(ligne) + "   avec " + " ".join(env))
    syntaxe = subprocess.run(["sh", "-n", "-c", ligne], capture_output=True, text=True)
    note("syntaxe : " + ("bonne" if syntaxe.returncode == 0 else "FAUSSE : " + syntaxe.stderr.strip()))
    if os.environ.get("FAUX_GREETD_EXECUTER") != "1" or "hyprland" in ligne.lower():
        return
    u = pwd.getpwuid(os.getuid())
    run = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{u.pw_uid}"
    base = {"HOME": u.pw_dir, "USER": u.pw_name, "LOGNAME": u.pw_name, "SHELL": u.pw_shell, "TERM": "linux",
            "PATH": "/usr/local/sbin:/usr/local/bin:/usr/bin", "XDG_SEAT": "seat0", "XDG_SESSION_CLASS": "user",
            "XDG_VTNR": "3", "XDG_RUNTIME_DIR": run, "DBUS_SESSION_BUS_ADDRESS": f"unix:path={run}/bus"}
    base.update(e.split("=", 1) for e in env if "=" in e)
    try:
        fin = subprocess.run(["/bin/sh", "-c", ligne], env=base, cwd=u.pw_dir, timeout=20, capture_output=True, text=True)
        note(f"essai exécuté : code {fin.returncode}" + (" ; " + fin.stderr.strip()[:300] if fin.stderr.strip() else ""))
    except subprocess.TimeoutExpired:
        note("essai exécuté : trop long (20 s), arrêté")


def servir(conn):
    etape = "aucune"
    while True:
        req = lire(conn)
        if req is None:
            return
        genre = req.get("type")
        if genre == "create_session":
            note(f"session demandée pour « {req.get('username')} »")
            etape = "mot de passe"
            ecrire(conn, {"type": "auth_message", "auth_message_type": "secret", "auth_message": "Mot de passe : "})
        elif genre == "post_auth_message_response":
            reponse = req.get("response")
            if etape == "mot de passe":
                if reponse == "test":
                    note("mot de passe accepté")
                    etape = "prête"
                    ecrire(conn, {"type": "success"})
                elif not reponse:
                    note("réponse vide : on passe à la YubiKey")
                    etape = "clé"
                    ecrire(conn, {"type": "auth_message", "auth_message_type": "info", "auth_message": "Please touch the FIDO authenticator."})
                else:
                    note("mot de passe refusé")
                    time.sleep(1.0)
                    etape = "aucune"
                    ecrire(conn, {"type": "error", "error_type": "auth_error", "description": "Authentification refusée"})
            elif etape == "clé":
                time.sleep(2.5)
                note("toucher de la YubiKey simulé : accepté")
                etape = "prête"
                ecrire(conn, {"type": "success"})
            else:
                ecrire(conn, {"type": "error", "error_type": "error", "description": "aucune question en attente"})
        elif genre == "start_session":
            lancer(req.get("cmd") or [], req.get("env") or [])
            ecrire(conn, {"type": "success"})
        elif genre == "cancel_session":
            note("session annulée")
            etape = "aucune"
            ecrire(conn, {"type": "success"})
        else:
            ecrire(conn, {"type": "error", "error_type": "error", "description": f"requête inconnue : {genre}"})


def main():
    if os.path.exists(CHEMIN):
        os.remove(CHEMIN)
    serveur = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    serveur.bind(CHEMIN)
    serveur.listen(2)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    note(f"faux greetd prêt sur {CHEMIN}")
    try:
        while True:
            conn, _ = serveur.accept()
            with conn:
                servir(conn)
    finally:
        serveur.close()
        if os.path.exists(CHEMIN):
            os.remove(CHEMIN)


if __name__ == "__main__":
    main()
