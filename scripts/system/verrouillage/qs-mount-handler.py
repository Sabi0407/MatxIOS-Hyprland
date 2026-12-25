#!/usr/bin/env python3
# qs-mount-handler.py — service D-Bus org.gtk.MountOperationHandler : les demandes de mot de passe des opérations de montage GTK (Thunar : clic sur une clé chiffrée, partage réseau…) s'affichent dans la carte de l'île au lieu de la fenêtre GTK par défaut.
# Clé LUKS reconnue : si elle est dans le coffre YubiKey (deverrouiller ajouter-usb) → PIN dans l'île + toucher (yubi-unlock.py usb), sinon carte de phrase de passe puis usb-unlock.sh (même chemin que le branchement). Autre mot de passe : carte de l'île, la réponse repart à GTK.
# Repli : île absente ou qui ne répond pas → réponse « non gérée » (2), GTK affiche alors sa propre fenêtre. Questions et listes de processus : toujours non gérées.
# Service utilisateur systemd (qs-mount-handler.service, graphical-session.target) : GTK n'active pas le nom D-Bus tout seul, le service doit déjà tourner quand la demande arrive.
import json
import os
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

HOME = Path.home()
RT = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
ILE = HOME / ".config/quickshell/dynamique-island"
SCRIPTS = HOME / ".config/Scripts/system"
USB_UNLOCK = SCRIPTS / "sauvegarde/usb-unlock.sh"
YUBI = SCRIPTS / "verrouillage/yubi-unlock.py"
COFFRE = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "yubi-unlock/coffre.json"
DOSSIER = RT / "qs-keyring"
ATTENTE = 600  # secondes laissées pour répondre à la carte

XML = """
<node>
  <interface name='org.Gtk.MountOperationHandler'>
    <method name='AskPassword'>
      <arg type='s' name='object_id' direction='in'/>
      <arg type='s' name='message' direction='in'/>
      <arg type='s' name='icon_name' direction='in'/>
      <arg type='s' name='default_user' direction='in'/>
      <arg type='s' name='default_domain' direction='in'/>
      <arg type='u' name='flags' direction='in'/>
      <arg type='u' name='response' direction='out'/>
      <arg type='a{sv}' name='response_details' direction='out'/>
    </method>
    <method name='AskQuestion'>
      <arg type='s' name='object_id' direction='in'/>
      <arg type='s' name='message' direction='in'/>
      <arg type='s' name='icon_name' direction='in'/>
      <arg type='as' name='choices' direction='in'/>
      <arg type='u' name='response' direction='out'/>
      <arg type='a{sv}' name='response_details' direction='out'/>
    </method>
    <method name='ShowProcesses'>
      <arg type='s' name='object_id' direction='in'/>
      <arg type='s' name='message' direction='in'/>
      <arg type='s' name='icon_name' direction='in'/>
      <arg type='ai' name='application_pids' direction='in'/>
      <arg type='as' name='choices' direction='in'/>
      <arg type='u' name='response' direction='out'/>
      <arg type='a{sv}' name='response_details' direction='out'/>
    </method>
    <method name='Close'/>
  </interface>
</node>
"""

HANDLED, ABORTED, UNHANDLED = 0, 1, 2
# GMountOperationAskPasswordFlags
NEED_PASSWORD, NEED_USERNAME, NEED_DOMAIN, SAVING_SUPPORTED, ANONYMOUS_SUPPORTED = 1, 2, 4, 8, 16

actives = 0
verrou = threading.Lock()
boucle = None
carte_courante = {"id": None}


def log(*a):
    print("[mount-handler]", *a, file=sys.stderr, flush=True)


# ─── Carte de l'île (même protocole que Keyring.qml) ───

def ile_repond():
    try:
        return subprocess.run(["qs", "-p", str(ILE), "ipc", "show"], capture_output=True, timeout=5).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def demander(titre, message, description="", avertissement="", valider="Déverrouiller", annuler="Annuler"):
    """Carte de mot de passe. Renvoie le texte saisi, ou None (annulé / île absente / sans réponse)."""
    DOSSIER.mkdir(mode=0o700, parents=True, exist_ok=True)
    ident = f"mount-{os.getpid()}-{int(time.time() * 1000)}"
    req, rep = DOSSIER / f"req-{ident}.json", DOSSIER / f"rep-{ident}"
    tmp = DOSSIER / f"req-{ident}.json.tmp"
    tmp.write_text(json.dumps({"id": ident, "kind": "password", "title": titre, "message": message,
                               "description": description, "warning": avertissement,
                               "continueLabel": valider, "cancelLabel": annuler, "passwordNew": False}))
    os.replace(tmp, req)
    carte_courante["id"] = ident
    try:
        if subprocess.run(["qs", "-p", str(ILE), "ipc", "call", "dynamique-island", "keyringPrompt", ident],
                          capture_output=True, timeout=10).returncode != 0:
            return None
        for _ in range(ATTENTE * 4):
            if rep.exists():
                break
            time.sleep(0.25)
        if not rep.exists():
            return None
        lignes = rep.read_text().split("\n", 2)
        return lignes[2].rstrip("\n") if len(lignes) == 3 and lignes[0] == "ok" else None
    finally:
        carte_courante["id"] = None
        req.unlink(missing_ok=True)
        rep.unlink(missing_ok=True)


def fermer_carte():
    if carte_courante["id"]:
        try:
            subprocess.run(["qs", "-p", str(ILE), "ipc", "call", "dynamique-island", "keyringClose"],
                           capture_output=True, timeout=5)
        except (OSError, subprocess.SubprocessError):
            pass


# ─── Clés LUKS ───

def luks_verrouillees():
    r = subprocess.run(["lsblk", "-J", "-o", "NAME,PATH,PKNAME,FSTYPE,LABEL,UUID"], capture_output=True, text=True)
    try:
        arbre = json.loads(r.stdout)["blockdevices"]
    except (ValueError, KeyError):
        return []
    tous = []

    def aplatir(noeuds):
        for n in noeuds or []:
            tous.append(n)
            aplatir(n.get("children"))

    aplatir(arbre)
    parents = {n["pkname"] for n in tous if n.get("pkname")}
    sortie = []
    for n in tous:
        base = str(n.get("path") or "").split("/")[-1]
        if n.get("fstype") == "crypto_LUKS" and n.get("uuid") and not n.get("children") and base not in parents:
            sortie.append({"path": n["path"], "uuid": n["uuid"], "label": n.get("label") or ""})
    return sortie


def cle_visee(message):
    """La clé LUKS verrouillée dont le nom figure dans le message de gvfs (sinon l'unique clé verrouillée)."""
    if not re.search(r"passphrase|encrypted|chiffr|phrase de passe", message, re.I):
        return None
    cles = luks_verrouillees()
    nommees = [c for c in cles if c["label"] and c["label"] in message]
    if len(nommees) == 1:
        return nommees[0]
    return cles[0] if len(cles) == 1 else None


def dans_coffre(uuid):
    try:
        d = json.loads(COFFRE.read_text())
    except (OSError, ValueError):
        return False
    return bool(d.get("teste")) and uuid in d.get("usb", [])


def ouvrir_cle(cle):
    """Renvoie True si la clé a été déverrouillée par nos soins (YubiKey ou phrase saisie dans l'île)."""
    nom = cle["label"] or cle["uuid"][:8]
    if dans_coffre(cle["uuid"]):
        r = subprocess.run([sys.executable, str(YUBI), "usb", cle["path"], cle["uuid"]], capture_output=True, text=True)
        if r.returncode == 0:
            return True
        # 1 = échec ou « Phrase de passe » choisi : on enchaîne sur la carte de phrase
    avertissement = ""
    for _ in range(3):
        phrase = demander("Clé chiffrée", nom, "Phrase de passe de la clé USB.", avertissement)
        if not phrase:
            return False
        r = subprocess.run([str(USB_UNLOCK), cle["path"]], input=phrase + "\n", capture_output=True, text=True, timeout=120)
        if r.returncode == 0:
            return True
        derniere = (r.stdout.strip().splitlines() or [""])[-1]
        avertissement = "Phrase refusée" if re.search(r"No key|refus|Failed to activate", derniere, re.I) else \
            derniere.replace("ERR ", "", 1)[:80] or "Échec"
    return False


# ─── D-Bus ───

def occupe(delta):
    global actives
    with verrou:
        actives += delta


def ask_password(inv, object_id, message, icon, user, domain, flags):
    try:
        if not ile_repond():
            inv.return_value(GLib.Variant("(ua{sv})", (UNHANDLED, {})))
            return
        cle = cle_visee(message)
        if cle:
            ok = ouvrir_cle(cle)
            # Qu'elle soit ouverte par nous ou refusée/annulée, gvfs n'a plus rien à faire : abandon silencieux.
            inv.return_value(GLib.Variant("(ua{sv})", (ABORTED, {})))
            log("clé", cle["path"], "ouverte" if ok else "non ouverte")
            return
        titre = "Authentification" if "ssh" in message.lower() or "sftp" in message.lower() else "Mot de passe"
        details = {}
        if flags & NEED_USERNAME:
            u = demander(titre, message.split("\n")[0][:60], "Nom d'utilisateur.", valider="Suivant")
            if u is None:
                inv.return_value(GLib.Variant("(ua{sv})", (ABORTED, {})))
                return
            details["username"] = GLib.Variant("s", u)
        mdp = demander(titre, message.split("\n")[0][:80], "\n".join(message.split("\n")[1:])[:160])
        if mdp is None:
            inv.return_value(GLib.Variant("(ua{sv})", (ABORTED, {})))
            return
        details["password"] = GLib.Variant("s", mdp)
        if flags & NEED_DOMAIN:
            details["domain"] = GLib.Variant("s", domain or "")
        inv.return_value(GLib.Variant("(ua{sv})", (HANDLED, details)))
    except Exception as e:  # jamais bloquer GTK : repli sur sa fenêtre
        log("erreur", repr(e))
        inv.return_value(GLib.Variant("(ua{sv})", (UNHANDLED, {})))
    finally:
        occupe(-1)


def methode(conn, sender, path, iface, name, params, inv):
    if name == "AskPassword":
        occupe(1)
        a = params.unpack()
        threading.Thread(target=ask_password, args=(inv, *a), daemon=True).start()
    elif name == "Close":
        threading.Thread(target=fermer_carte, daemon=True).start()
        inv.return_value(None)
    else:  # AskQuestion, ShowProcesses
        inv.return_value(GLib.Variant("(ua{sv})", (UNHANDLED, {})))


def main():
    global boucle
    if not os.environ.get("WAYLAND_DISPLAY"):  # qs ipc échoue sans lui
        socks = sorted(p.name for p in RT.glob("wayland-*") if not p.name.endswith(".lock"))
        if socks:
            os.environ["WAYLAND_DISPLAY"] = socks[0]
    boucle = GLib.MainLoop()
    noeud = Gio.DBusNodeInfo.new_for_xml(XML)

    def au_bus(conn, name):
        conn.register_object("/org/gtk/MountOperationHandler", noeud.interfaces[0], methode, None, None)

    def perdu(conn, name):
        log("nom D-Bus indisponible")
        boucle.quit()

    Gio.bus_own_name(Gio.BusType.SESSION, "org.gtk.MountOperationHandler", Gio.BusNameOwnerFlags.NONE,
                     au_bus, None, perdu)
    boucle.run()


if __name__ == "__main__":
    main()
