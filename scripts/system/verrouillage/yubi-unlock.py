#!/usr/bin/env python3
"""Ouvre le trousseau GNOME et charge les clés SSH avec la YubiKey (PIN + un toucher).

  enregistrer   (terminal) saisit les mots de passe, les chiffre avec la YubiKey
  tester        (terminal) déchiffre et vérifie ; active l'usage au démarrage
  session       (démarrage) PIN dans la carte de l'île ; code != 0 = méthode habituelle
  ouvrir        même chose à la main (clé branchée après coup)
  ajouter-ssh NOM [CHEMIN]  (terminal) ajoute UNE clé SSH au coffre existant (PIN + toucher), sans tout refaire
  ajouter-usb   (terminal) ajoute les phrases des clés USB chiffrées branchées au coffre (PIN + toucher)
  usb DEV UUID  (île) déverrouille une clé USB chiffrée : PIN dans la carte de l'île, puis toucher ;
                code 3 = pas possible (la carte de phrase de passe prend le relais), 1 = échec
  statut        état du coffre, de la clé et de ce qui reste à ouvrir
  oublier       supprime le coffre

Le coffre (~/.local/share/yubi-unlock/coffre.json) est chiffré (AES-256-GCM) avec un secret
FIDO2 « hmac-secret » que seule la YubiKey peut recalculer, après PIN et toucher.
Aucune réinitialisation de la clé, aucun enregistrement existant modifié.
"""

import base64
import fcntl
import getpass
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
COFFRE = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "yubi-unlock/coffre.json"
RT = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
ILE = HOME / ".config/quickshell/dynamique-island"
USB_UNLOCK = HOME / ".config/Scripts/system/sauvegarde/usb-unlock.sh"
RP_ID = "yubi-unlock.your-user.local"
CLES_SSH = {"admin": HOME / ".ssh/id_ed25519_admin", "vpn": HOME / ".ssh/id_ed25519_vpn",
            "github": HOME / ".ssh/id_ed25519_github"}
ESSAIS_PIN_PAR_LANCEMENT = 3
SEUIL_PRUDENCE = 3  # essais restants sur la clé en dessous desquels le démarrage ne demande plus rien (vérifié avant CHAQUE essai)
JOURNAL = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "yubi-unlock.log"


def journal(msg):
    """Trace de l'ouverture (jamais de PIN ni de phrase) : pourquoi le démarrage a tout redemandé, ou non."""
    try:
        JOURNAL.parent.mkdir(parents=True, exist_ok=True)
        if JOURNAL.exists() and JOURNAL.stat().st_size > 200_000:
            JOURNAL.replace(JOURNAL.with_name(JOURNAL.name + ".1"))
        with JOURNAL.open("a") as f:
            f.write(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {msg}\n")
    except OSError:
        pass


class Abandon(Exception):
    pass


def b64(data):
    return base64.b64encode(data).decode()


def deb64(texte):
    return base64.b64decode(texte)


def notifier(titre, texte="", urgence="normal"):
    """Notification ; renvoie son identifiant pour pouvoir la refermer."""
    try:
        r = subprocess.run(["notify-send", "-p", "-a", "YubiKey", "-u", urgence, titre, texte],
                           capture_output=True, text=True, timeout=5)
        return r.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def fermer_notification(ident):
    if ident.isdigit():
        subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                        "--object-path", "/org/freedesktop/Notifications",
                        "--method", "org.freedesktop.Notifications.CloseNotification", ident],
                       capture_output=True, timeout=5)


# ─── Phrases SSH ───

def env_askpass(phrase):
    env = dict(os.environ)
    env.update(SSH_ASKPASS=os.path.realpath(__file__), SSH_ASKPASS_REQUIRE="force",
               YUBI_ASKPASS="1", YUBI_PHRASE=phrase)
    env.setdefault("DISPLAY", ":0")
    return env


def phrase_ssh_correcte(cle, phrase):
    r = subprocess.run(["ssh-keygen", "-y", "-f", str(cle)], env=env_askpass(phrase),
                       stdin=subprocess.DEVNULL, capture_output=True, timeout=30, start_new_session=True)
    return r.returncode == 0


def charger_ssh(cle, phrase):
    try:
        r = subprocess.run(["ssh-add", str(cle)], env=env_askpass(phrase),
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=30, start_new_session=True)
    except subprocess.TimeoutExpired:
        return False
    return r.returncode == 0


def ssh_chargee(cle):
    pub = Path(f"{cle}.pub")
    if not pub.exists():
        return False
    champs = subprocess.run(["ssh-keygen", "-lf", str(pub)], capture_output=True, text=True).stdout.split()
    agent = subprocess.run(["ssh-add", "-l"], capture_output=True, text=True).stdout
    return len(champs) > 1 and champs[1] in agent


# ─── Trousseau ───

_bus = None


def dbus(objet, interface, methode, args=None):
    # Une seule connexion gardée : la session Secret Service disparaît avec la connexion qui l'a ouverte.
    from gi.repository import Gio
    global _bus
    _bus = _bus or Gio.bus_get_sync(Gio.BusType.SESSION)
    r = _bus.call_sync("org.freedesktop.secrets", objet, interface, methode, args, None,
                      Gio.DBusCallFlags.NONE, 15000, None)
    return r.unpack() if r else ()


def collection_defaut():
    from gi.repository import GLib
    chemin = dbus("/org/freedesktop/secrets", "org.freedesktop.Secret.Service", "ReadAlias",
                  GLib.Variant("(s)", ("default",)))[0]
    return None if chemin == "/" else chemin


def trousseau_verrouille(col):
    from gi.repository import GLib
    return dbus(col, "org.freedesktop.DBus.Properties", "Get",
                GLib.Variant("(ss)", ("org.freedesktop.Secret.Collection", "Locked")))[0]


def deverrouiller_trousseau(col, mot_de_passe):
    from gi.repository import GLib
    session = dbus("/org/freedesktop/secrets", "org.freedesktop.Secret.Service", "OpenSession",
                   GLib.Variant("(sv)", ("plain", GLib.Variant("s", ""))))[1]
    try:
        dbus("/org/freedesktop/secrets", "org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface",
             "UnlockWithMasterPassword",
             GLib.Variant("(o(oayays))", (col, (session, b"", mot_de_passe.encode(), "text/plain"))))
    except GLib.Error:
        return False
    return not trousseau_verrouille(col)


def verrouiller_trousseau(col):
    from gi.repository import GLib
    dbus("/org/freedesktop/secrets", "org.freedesktop.Secret.Service", "Lock", GLib.Variant("(ao)", ([col],)))


def mot_de_passe_trousseau_correct(col, mot_de_passe):
    """Verrouille puis rouvre : seul moyen de vérifier sans réécrire le trousseau."""
    verrouiller_trousseau(col)
    return deverrouiller_trousseau(col, mot_de_passe)


def repondre_demandes_en_attente(mot_de_passe):
    """Une appli a pu demander le trousseau avant nous : sa demande reste ouverte, on y répond."""
    dossier = RT / "qs-keyring"
    for req in dossier.glob("req-*.json"):
        ident = req.stem[4:]
        if ident.startswith(("sshk-", "samba-", "yubi-")):
            continue
        try:
            d = json.loads(req.read_text())
        except (OSError, ValueError):
            continue
        texte = f"{d.get('message', '')} {d.get('description', '')}"
        if d.get("kind") != "password" or d.get("passwordNew") or "Default" not in texte:
            continue
        tmp = dossier / f"rep-{ident}.tmp"
        with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
            f.write(f"ok\n0\n{mot_de_passe}")
        os.replace(tmp, dossier / f"rep-{ident}")
        subprocess.run(["qs", "-p", str(ILE), "ipc", "call", "dynamique-island", "keyringClose"],
                       capture_output=True, timeout=5)


# ─── YubiKey ───

def trouver_cle():
    from fido2.hid import CtapHidDevice
    for dev in CtapHidDevice.list_devices():
        if dev.descriptor.vid == 0x1050:
            return dev
    return None


def erreur_transitoire(e):
    """Erreur de communication avec la clé (autre programme qui l'utilise au même moment, clé qui se réénumère
    au démarrage) : réessayer est sans risque, aucun essai de PIN n'est consommé."""
    from fido2.ctap import CtapError
    cause = getattr(e, "cause", e)
    if isinstance(cause, CtapError):
        return False
    return isinstance(cause, OSError) or "channel" in str(cause).lower() or "no such device" in str(cause).lower()


def avec_reprises(travail, dev):
    """Exécute travail(dev) seul à parler à la clé (verrou), en réessayant les erreurs de communication passagères
    (« Wrong channel », « No such device ») avec une clé retrouvée à chaque fois."""
    with open(RT / "yubi-unlock.lock", "w") as verrou:
        fcntl.flock(verrou, fcntl.LOCK_EX)
        for essai in range(5):
            try:
                return travail(dev)
            except Exception as e:
                if essai == 4 or not erreur_transitoire(e):
                    raise
                time.sleep(1.5)
                dev = trouver_cle() or dev


def essais_restants(dev):
    from fido2.ctap2 import Ctap2, ClientPin

    def lire(d):
        r = ClientPin(Ctap2(d)).get_pin_retries()
        return r[0] if isinstance(r, tuple) else r
    return avec_reprises(lire, dev)


def client_fido(dev, pin, au_toucher):
    from fido2.client import DefaultClientDataCollector, Fido2Client, UserInteraction
    from fido2.ctap2.extensions import HmacSecretExtension

    class Echange(UserInteraction):
        def prompt_up(self):
            au_toucher()

        def request_pin(self, permissions, rp_id):
            return pin

        def request_uv(self, permissions, rp_id):
            return True

    return Fido2Client(dev, client_data_collector=DefaultClientDataCollector(f"https://{RP_ID}"),
                       user_interaction=Echange(), extensions=[HmacSecretExtension(allow_hmac_secret=True)])


def creer_credential(client):
    r = client.make_credential({
        "rp": {"id": RP_ID, "name": "Déverrouillage de session"},
        "user": {"id": os.urandom(32), "name": getpass.getuser(), "displayName": getpass.getuser()},
        "challenge": os.urandom(32),
        "pubKeyCredParams": [{"type": "public-key", "alg": -7}],
        "authenticatorSelection": {"residentKey": "discouraged", "userVerification": "required"},
        "extensions": {"hmacCreateSecret": True},
    })
    return bytes(r.raw_id)


def secret_materiel(client, cred_id, sel):
    from fido2.utils import websafe_decode
    selection = client.get_assertion({
        "rpId": RP_ID,
        "challenge": os.urandom(32),
        "allowCredentials": [{"type": "public-key", "id": cred_id}],
        "userVerification": "required",
        "extensions": {"hmacGetSecret": {"salt1": sel}},
    })
    sortie = selection.get_response(0).client_extension_results["hmacGetSecret"]
    valeur = sortie["output1"] if not hasattr(sortie, "output1") else sortie.output1
    valeur = websafe_decode(valeur) if isinstance(valeur, str) else bytes(valeur)
    if len(valeur) != 32:
        raise Abandon("La clé n'a pas renvoyé de secret.")
    return valeur


def erreur_fido(e):
    """(code court, message) à partir d'une erreur python-fido2."""
    from fido2.ctap import CtapError
    cause = getattr(e, "cause", e)
    if isinstance(cause, CtapError):
        c = cause.code
        if c == CtapError.ERR.PIN_INVALID:
            return "pin", "Code PIN incorrect"
        if c == CtapError.ERR.PIN_AUTH_BLOCKED:
            return "stop", "3 PIN faux d'affilée : débranche puis rebranche la YubiKey"
        if c == CtapError.ERR.PIN_BLOCKED:
            return "stop", "PIN bloqué : utilise tes mots de passe (ne réinitialise rien dans la précipitation)"
        if c in (CtapError.ERR.USER_ACTION_TIMEOUT, CtapError.ERR.ACTION_TIMEOUT, CtapError.ERR.KEEPALIVE_CANCEL):
            return "stop", "YubiKey non touchée à temps"
        return "stop", f"Erreur de la clé : {c.name}"
    return "stop", f"Erreur : {e}"


# ─── Coffre ───

def derive(secret):
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF
    return HKDF(algorithm=hashes.SHA256(), length=32, salt=None, info=b"yubi-unlock v1").derive(secret)


def chiffrer(secret, contenu):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    nonce = os.urandom(12)
    return nonce, AESGCM(derive(secret)).encrypt(nonce, json.dumps(contenu).encode(), RP_ID.encode())


def dechiffrer(secret, nonce, chiffre):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    return json.loads(AESGCM(derive(secret)).decrypt(nonce, chiffre, RP_ID.encode()))


def ecrire_coffre(d):
    COFFRE.parent.mkdir(parents=True, exist_ok=True)
    os.chmod(COFFRE.parent, 0o700)
    tmp = COFFRE.with_suffix(".tmp")
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(d, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, COFFRE)


def lire_coffre():
    try:
        return json.loads(COFFRE.read_text())
    except (OSError, ValueError):
        return None


def ouvrir_coffre_secret(coffre, dev, pin, au_toucher):
    def travail(d):
        client = client_fido(d, pin, au_toucher)
        return secret_materiel(client, deb64(coffre["cred"]), deb64(coffre["sel"]))
    secret = avec_reprises(travail, dev)
    return dechiffrer(secret, deb64(coffre["nonce"]), deb64(coffre["chiffre"])), secret


def ouvrir_coffre(coffre, dev, pin, au_toucher):
    return ouvrir_coffre_secret(coffre, dev, pin, au_toucher)[0]


# ─── Clés USB chiffrées (LUKS) ───

def cles_luks():
    """Conteneurs LUKS branchés : [{path, uuid, label, ouverte}] (liste lsblk plate ou imbriquée)."""
    r = subprocess.run(["lsblk", "-J", "-o", "NAME,PATH,PKNAME,FSTYPE,LABEL,UUID"],
                       capture_output=True, text=True)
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
        if n.get("fstype") != "crypto_LUKS" or not n.get("uuid"):
            continue
        base = str(n.get("path") or "").split("/")[-1]
        sortie.append({"path": n["path"], "uuid": n["uuid"], "label": n.get("label") or "",
                       "ouverte": bool(n.get("children")) or base in parents})
    return sortie


def deverrouiller_usb(dev, phrase):
    """usb-unlock.sh : phrase sur l'entrée standard. Renvoie (réussi, sortie)."""
    r = subprocess.run([str(USB_UNLOCK), dev], input=phrase + "\n", capture_output=True, text=True, timeout=120)
    return r.returncode == 0, (r.stdout.strip().splitlines() or [""])[-1]


# ─── Carte de l'île ───

def demander_pin(avertissement="", description="PIN de la YubiKey, pas la phrase du disque Data. "
                                                "Puis un toucher : trousseau, clés SSH et clés USB chiffrées s'ouvrent.",
                 annuler="Plus tard", delai=600, message="Code PIN de la YubiKey"):
    dossier = RT / "qs-keyring"
    dossier.mkdir(mode=0o700, parents=True, exist_ok=True)
    ident = f"yubi-{os.getpid()}-{int(time.time())}"
    req, rep = dossier / f"req-{ident}.json", dossier / f"rep-{ident}"
    tmp = req.with_suffix(".tmp")
    tmp.write_text(json.dumps({
        "id": ident, "kind": "password", "title": "YubiKey", "message": message,
        "description": description,
        "warning": avertissement, "continueLabel": "Valider", "cancelLabel": annuler, "passwordNew": False}))
    os.replace(tmp, req)

    def montrer():
        return subprocess.run(["qs", "-p", str(ILE), "ipc", "call", "dynamique-island", "keyringPrompt", ident],
                              capture_output=True, timeout=10).returncode == 0

    try:
        vues = set(dossier.glob("req-*.json"))
        if not montrer():
            raise Abandon("L'île ne répond pas")
        for _ in range(delai * 4):
            if rep.exists():
                break
            time.sleep(0.25)
            # Une autre demande arrivée entre-temps remplace notre carte : on la remet devant.
            nouvelles = set(dossier.glob("req-*.json")) - vues
            if nouvelles:
                vues |= nouvelles
                time.sleep(1.5)
                montrer()
        if not rep.exists():
            return None
        lignes = rep.read_text().split("\n", 2)
        return lignes[2].rstrip("\n") if len(lignes) == 3 and lignes[0] == "ok" and lignes[2].strip() else None
    finally:
        req.unlink(missing_ok=True)
        rep.unlink(missing_ok=True)


# ─── Commandes ───

def exiger_terminal():
    if not sys.stdin.isatty():
        raise Abandon("À lancer dans un terminal.")


def exiger_cle():
    dev = trouver_cle()
    if dev is None:
        raise Abandon("YubiKey absente.")
    return dev


def enregistrer():
    exiger_terminal()
    dev = exiger_cle()
    print(f"Essais de PIN restants sur la clé : {essais_restants(dev)}")
    print("Entrée vide = ignorer l'élément.\n")
    contenu = {}

    col = collection_defaut()
    if col:
        print("Le trousseau va être verrouillé puis rouvert pour vérifier le mot de passe.")
        for _ in range(3):
            mdp = getpass.getpass("Mot de passe du trousseau : ")
            if not mdp:
                break
            if mot_de_passe_trousseau_correct(col, mdp):
                contenu["trousseau"] = mdp
                print("  correct")
                break
            print("  refusé")

    for nom, cle in CLES_SSH.items():
        if not cle.exists():
            continue
        for _ in range(3):
            phrase = getpass.getpass(f"Phrase de la clé SSH {nom} : ")
            if not phrase:
                break
            if phrase_ssh_correcte(cle, phrase):
                contenu[f"ssh:{nom}"] = phrase
                print("  correcte")
                break
            print("  refusée")

    if not contenu:
        raise Abandon("Rien à enregistrer.")

    print()
    pin = getpass.getpass("Code PIN de la YubiKey : ")
    if not pin:
        raise Abandon("Annulé.")

    def toucher():
        print("  → touche la YubiKey", flush=True)

    try:
        client = client_fido(dev, pin, toucher)
        cred = creer_credential(client)
        sel = os.urandom(32)
        secret = secret_materiel(client, cred, sel)
    except Abandon:
        raise
    except Exception as e:
        raise Abandon(erreur_fido(e)[1])

    nonce, chiffre = chiffrer(secret, contenu)
    ecrire_coffre({"version": 1, "cred": b64(cred), "sel": b64(sel), "nonce": b64(nonce),
                   "chiffre": b64(chiffre), "teste": False, "noms": sorted(contenu)})
    print(f"\nCoffre enregistré ({len(contenu)} élément(s)).")
    print("Vérifie-le maintenant : deverrouiller tester")


def tester():
    exiger_terminal()
    coffre = lire_coffre()
    if not coffre:
        raise Abandon("Pas de coffre : commence par « deverrouiller enregistrer ».")
    dev = exiger_cle()
    pin = getpass.getpass(f"Code PIN de la YubiKey ({essais_restants(dev)} essais restants) : ")
    if not pin:
        raise Abandon("Annulé.")
    try:
        contenu = ouvrir_coffre(coffre, dev, pin, lambda: print("  → touche la YubiKey", flush=True))
    except Abandon:
        raise
    except Exception as e:
        raise Abandon(erreur_fido(e)[1])

    tout_bon = True
    for nom, valeur in contenu.items():
        if nom.startswith("luks:"):
            # Phrase d'une clé USB chiffrée : vérifiée à l'ajout (ajouter-usb) et au branchement, pas ici.
            print(f"  {'clé USB ' + nom.split(':', 1)[1][:8]:14} présente dans le coffre")
            continue
        if nom == "trousseau":
            col = collection_defaut()
            bon = bool(col) and mot_de_passe_trousseau_correct(col, valeur)
        else:
            bon = phrase_ssh_correcte(CLES_SSH[nom.split(":", 1)[1]], valeur)
        print(f"  {nom:14} {'OK' if bon else 'ÉCHEC'}")
        tout_bon &= bon

    # Clés SSH présentes sur le disque mais sans phrase dans le coffre : le démarrage les redemanderait à la main.
    absentes = [n for n, c in CLES_SSH.items() if c.exists() and f"ssh:{n}" not in contenu]
    for n in absentes:
        print(f"  {'ssh:' + n:14} ABSENT du coffre → deverrouiller ajouter-ssh {n}")
    coffre["noms"] = sorted(contenu)  # noms seulement (jamais les secrets) : « statut » peut dire ce qui manque sans PIN
    coffre["teste"] = tout_bon
    ecrire_coffre(coffre)
    if not tout_bon:
        raise Abandon("Un élément a échoué : le démarrage n'utilisera pas le coffre. Refais « enregistrer ».")
    print("\nTout est bon : la YubiKey sera proposée au prochain démarrage.")
    noms = ", ".join("trousseau" if n == "trousseau" else f"clé USB {n.split(':', 1)[1][:8]}" if n.startswith("luks:")
                     else f"SSH {n.split(':', 1)[1]}" for n in contenu)
    notifier("Coffre prêt", noms)


def cles_ssh_du_coffre():
    """Clés ajoutées par « ajouter-ssh » : la liste (nom → chemin) est en clair dans coffre.json, les phrases non."""
    coffre = lire_coffre() or {}
    for nom, chemin in (coffre.get("ssh") or {}).items():
        CLES_SSH.setdefault(nom, HOME / chemin)


def ajouter_ssh(nom, chemin=None):
    exiger_terminal()
    coffre = lire_coffre()
    if not coffre or not coffre.get("teste"):
        raise Abandon("Pas de coffre testé : « deverrouiller enregistrer » puis « deverrouiller tester » d'abord.")
    cle = Path(chemin).expanduser() if chemin else CLES_SSH.get(nom, HOME / f".ssh/id_ed25519_{nom}")
    if not cle.is_absolute():
        cle = HOME / cle
    if not cle.exists():
        raise Abandon(f"Clé introuvable : {cle}")
    dev = exiger_cle()
    phrase = getpass.getpass(f"Phrase de la clé SSH {nom} : ")
    if not phrase:
        raise Abandon("Annulé.")
    if not phrase_ssh_correcte(cle, phrase):
        raise Abandon("Phrase refusée.")
    pin = getpass.getpass(f"Code PIN de la YubiKey ({essais_restants(dev)} essais restants) : ")
    if not pin:
        raise Abandon("Annulé.")
    try:
        contenu, secret = ouvrir_coffre_secret(coffre, dev, pin, lambda: print("  → touche la YubiKey", flush=True))
    except Abandon:
        raise
    except Exception as e:
        raise Abandon(erreur_fido(e)[1])
    contenu[f"ssh:{nom}"] = phrase
    nonce, chiffre = chiffrer(secret, contenu)
    try:
        relatif = str(cle.relative_to(HOME))
    except ValueError:
        relatif = str(cle)
    ssh = dict(coffre.get("ssh") or {})
    ssh[nom] = relatif
    coffre.update(nonce=b64(nonce), chiffre=b64(chiffre), ssh=ssh, noms=sorted(contenu))
    ecrire_coffre(coffre)
    print(f"\nClé SSH {nom} ajoutée au coffre (le reste est inchangé). Elle se charge dès le prochain « deverrouiller ouvrir ».")


def ajouter_usb():
    exiger_terminal()
    coffre = lire_coffre()
    if not coffre or not coffre.get("teste"):
        raise Abandon("Pas de coffre testé : « deverrouiller enregistrer » puis « deverrouiller tester » d'abord.")
    dev = exiger_cle()
    cles = cles_luks()
    if not cles:
        raise Abandon("Aucune clé USB chiffrée branchée.")
    pin = getpass.getpass(f"Code PIN de la YubiKey ({essais_restants(dev)} essais restants) : ")
    if not pin:
        raise Abandon("Annulé.")
    try:
        contenu, secret = ouvrir_coffre_secret(coffre, dev, pin, lambda: print("  → touche la YubiKey", flush=True))
    except Abandon:
        raise
    except Exception as e:
        raise Abandon(erreur_fido(e)[1])

    ajoutes = []
    for c in cles:
        nom = c["label"] or c["uuid"][:8]
        print(f"\nClé {nom} ({c['path']})")
        if c["ouverte"]:
            print("  déjà déverrouillée : verrouille-la d'abord (udisksctl lock -b " + c["path"] + ") pour vérifier la phrase.")
            continue
        for _ in range(3):
            phrase = getpass.getpass("  Phrase de passe (vide = ignorer) : ")
            if not phrase:
                break
            bon, retour = deverrouiller_usb(c["path"], phrase)
            if bon:
                contenu[f"luks:{c['uuid']}"] = phrase
                ajoutes.append(nom)
                print("  correcte (clé déverrouillée)")
                break
            print(f"  refusée : {retour}")
    if not ajoutes:
        raise Abandon("Rien ajouté.")

    nonce, chiffre = chiffrer(secret, contenu)
    coffre.update(nonce=b64(nonce), chiffre=b64(chiffre), noms=sorted(contenu),
                  usb=sorted({n.split(":", 1)[1] for n in contenu if n.startswith("luks:")}))
    ecrire_coffre(coffre)
    print(f"\nAjouté : {', '.join(ajoutes)}. Au prochain branchement : PIN dans l'île + un toucher.")
    notifier("Clés USB ajoutées au coffre", ", ".join(ajoutes))


def usb(dev_usb, uuid):
    """Appelé par l'île au branchement d'une clé chiffrée. 3 = pas possible, 1 = échec, 0 = déverrouillée."""
    coffre = lire_coffre()
    if not coffre or not coffre.get("teste") or uuid not in coffre.get("usb", []):
        return 3
    dev = trouver_cle()
    if dev is None:
        return 3
    restants = essais_restants(dev)
    if restants <= SEUIL_PRUDENCE:
        notifier("YubiKey : PIN non demandé",
                 f"Plus que {restants} essais sur la clé. Lance « deverrouiller tester » dans un terminal.", "critical")
        return 3

    avertissement = ""
    contenu = None
    for essai in range(ESSAIS_PIN_PAR_LANCEMENT):
        # Même garde-fou qu'à la connexion : vérifié avant CHAQUE essai, jamais sous le seuil.
        restants = essais_restants(dev)
        if restants <= SEUIL_PRUDENCE:
            journal(f"clé USB : plus que {restants} essais de PIN → arrêt, phrase de passe")
            notifier("YubiKey : PIN non demandé",
                     f"Plus que {restants} essais sur la clé. Lance « deverrouiller tester » dans un terminal.", "critical")
            return 3 if essai == 0 else 1
        pin = demander_pin(avertissement, "Puis un toucher : la clé USB chiffrée s'ouvre.", "Phrase de passe", 90,
                           "Code PIN de la YubiKey")
        if pin is None:
            return 1
        notif = []
        try:
            contenu = ouvrir_coffre(coffre, dev, pin, lambda: notif.append(notifier("Touche ta YubiKey")))
            break
        except Exception as e:
            code, message = erreur_fido(e) if not isinstance(e, Abandon) else ("stop", str(e))
            if code != "pin":
                notifier("YubiKey", message, "critical")
                return 1
            avertissement = f"{message} · {essais_restants(dev)} essais restants"
        finally:
            for ident in notif:
                fermer_notification(ident)
    if contenu is None:
        return 1
    phrase = contenu.get(f"luks:{uuid}")
    if not phrase:
        return 3
    bon, retour = deverrouiller_usb(dev_usb, phrase)
    print(retour)
    if not bon:
        notifier("YubiKey : clé USB non ouverte", retour.replace("ERR ", "", 1) + " (phrase changée ? « deverrouiller ajouter-usb »)",
                 "critical")
    return 0 if bon else 1


def a_ouvrir(contenu_possible=True):
    col = collection_defaut()
    trousseau = col if col and trousseau_verrouille(col) else None
    cles = [n for n, c in CLES_SSH.items() if c.exists() and not ssh_chargee(c)]
    return trousseau, cles


def ouvrir(demarrage):
    quand = "démarrage" if demarrage else "à la main"
    coffre = lire_coffre()
    if not coffre or not coffre.get("teste"):
        journal(f"{quand} : coffre absent ou non testé → mots de passe")
        return 3
    dev = trouver_cle()
    # Au démarrage la clé peut ne pas être encore énumérée : on lui laisse jusqu'à 20 s.
    for _ in range(10 if demarrage else 0):
        if dev is not None:
            break
        time.sleep(2)
        dev = trouver_cle()
    if dev is None:
        journal(f"{quand} : YubiKey absente → mots de passe")
        if not demarrage:
            notifier("YubiKey absente", "Branche-la puis recommence.")
        return 3
    refus = RT / "yubi-unlock.declined"
    if demarrage and refus.exists():
        journal(f"{quand} : « Plus tard » déjà choisi dans cette session → mots de passe")
        return 3
    col, cles = a_ouvrir()
    # Clés USB chiffrées DÉJÀ branchées dont la phrase est dans le coffre (SCoffre, your-user…) : ouvertes avec le même PIN
    # (22/12/2026 ; avant, seul un branchement les ouvrait, une clé présente au démarrage restait fermée).
    usb_a_ouvrir = [c for c in cles_luks() if not c["ouverte"] and c["uuid"] in coffre.get("usb", [])]
    if not col and not cles and not usb_a_ouvrir:
        journal(f"{quand} : rien à ouvrir (trousseau, clés SSH et clés USB déjà ouverts)")
        return 0

    avertissement = ""
    contenu = None
    for essai in range(ESSAIS_PIN_PAR_LANCEMENT):
        # Garde-fou avant CHAQUE essai : la clé ne doit jamais descendre sous le seuil à cause d'une carte de démarrage.
        restants = essais_restants(dev)
        if restants <= SEUIL_PRUDENCE:
            journal(f"{quand} : plus que {restants} essais de PIN sur la clé → arrêt, mots de passe")
            notifier("YubiKey : PIN non demandé",
                     f"Plus que {restants} essais sur la clé. Lance « deverrouiller tester » dans un terminal.", "critical")
            return 3 if essai == 0 else 1
        pin = demander_pin(avertissement)
        if pin is None:
            journal(f"{quand} : « Plus tard » → mots de passe")
            refus.touch()
            return 1
        notif = []
        try:
            contenu = ouvrir_coffre(coffre, dev, pin,
                                    lambda: notif.append(notifier("Touche ta YubiKey")))
            break
        except Exception as e:
            code, message = erreur_fido(e) if not isinstance(e, Abandon) else ("stop", str(e))
            if code != "pin":
                journal(f"{quand} : {message} → mots de passe")
                notifier("YubiKey", message, "critical")
                return 1
            avertissement = f"{message} · {essais_restants(dev)} essais restants"
            journal(f"{quand} : PIN refusé (essai {essai + 1}/{ESSAIS_PIN_PAR_LANCEMENT}, {avertissement.split(' · ')[-1]})")
        finally:
            for ident in notif:
                fermer_notification(ident)
    if contenu is None:
        journal(f"{quand} : {ESSAIS_PIN_PAR_LANCEMENT} PIN refusés → mots de passe")
        notifier("YubiKey", avertissement or "Abandon", "critical")
        return 1

    echecs = []
    if col and "trousseau" in contenu:
        if deverrouiller_trousseau(col, contenu["trousseau"]):
            repondre_demandes_en_attente(contenu["trousseau"])
        else:
            echecs.append("trousseau")
    sans_phrase = [n for n in cles if f"ssh:{n}" not in contenu]
    if sans_phrase:
        notifier("YubiKey : clé SSH absente du coffre", f"{', '.join(sans_phrase)} : « deverrouiller ajouter-ssh <nom> »")
    for nom in cles:
        phrase = contenu.get(f"ssh:{nom}")
        if phrase and not charger_ssh(CLES_SSH[nom], phrase):
            echecs.append(f"SSH {nom}")
    usb_ok = []
    for c in usb_a_ouvrir:
        phrase = contenu.get(f"luks:{c['uuid']}")
        nom = c["label"] or c["uuid"][:8]
        if not phrase:
            continue
        bon, _ = deverrouiller_usb(c["path"], phrase)
        if bon:
            usb_ok.append(nom)
        else:
            echecs.append(f"clé USB {nom}")
    if echecs:
        journal(f"{quand} : PIN bon mais non ouvert : {', '.join(echecs)} → mots de passe pour ceux-là")
        notifier("YubiKey : non ouvert", f"{', '.join(echecs)} (mot de passe changé ? refais « enregistrer »)", "critical")
        return 1
    journal(f"{quand} : ouvert (trousseau : {'oui' if col else 'déjà ouvert'}, SSH : {', '.join(cles) or 'déjà chargées'}"
            f"{', clés USB : ' + ', '.join(usb_ok) if usb_ok else ''})")
    return 0


def statut():
    coffre = lire_coffre()
    etat = "absent" if not coffre else ("testé" if coffre.get("teste") else "non testé")
    dev = trouver_cle()
    col, cles = a_ouvrir()
    print(f"coffre    : {etat}")
    print(f"YubiKey   : {'branchée, ' + str(essais_restants(dev)) + ' essais de PIN' if dev else 'absente'}")
    print(f"trousseau : {'verrouillé' if col else 'ouvert'}")
    print(f"SSH       : {'à charger : ' + ', '.join(cles) if cles else 'clés chargées'}")
    if coffre and coffre.get("noms"):
        manque = [n for n, c in CLES_SSH.items() if c.exists() and f"ssh:{n}" not in coffre["noms"]]
        print(f"coffre    : contient {', '.join(coffre['noms'])}")
        if manque:
            print(f"ATTENTION : sans phrase dans le coffre (demandées à la main au démarrage) : {', '.join(manque)}"
                  f" → deverrouiller ajouter-ssh <nom>")


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    cles_ssh_du_coffre()
    try:
        if cmd == "enregistrer":
            enregistrer()
        elif cmd == "tester":
            tester()
        elif cmd == "session":
            return ouvrir(demarrage=True)
        elif cmd == "ouvrir":
            (RT / "yubi-unlock.declined").unlink(missing_ok=True)
            return ouvrir(demarrage=False)
        elif cmd == "ajouter-ssh" and len(sys.argv) in (3, 4):
            ajouter_ssh(sys.argv[2], sys.argv[3] if len(sys.argv) == 4 else None)
        elif cmd == "ajouter-usb":
            ajouter_usb()
        elif cmd == "usb" and len(sys.argv) == 4:
            return usb(sys.argv[2], sys.argv[3])
        elif cmd == "statut":
            statut()
        elif cmd == "oublier":
            COFFRE.unlink(missing_ok=True)
            print("Coffre supprimé. Retour aux mots de passe.")
        else:
            print(__doc__)
            return 2
    except Abandon as e:
        print(e, file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print()
        return 130
    return 0


if __name__ == "__main__":
    # Rappelé par ssh-add / ssh-keygen : donne la phrase une seule fois (sinon ssh-add boucle).
    if os.environ.get("YUBI_ASKPASS"):
        if "bad passphrase" in " ".join(sys.argv[1:]).lower():
            sys.exit(1)
        print(os.environ.get("YUBI_PHRASE", ""))
        sys.exit(0)
    sys.exit(main())
