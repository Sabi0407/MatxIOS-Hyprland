#!/usr/bin/env python3
"""Copie la musique d'un compte Spotify vers un autre, sans limite.

Copie : playlists (vraies copies, pochette perso comprise), titres likés (dates
d'ajout gardées), albums enregistrés, artistes suivis, podcasts suivis.
Les playlists des autres (Spotify, amis) sont suivies, ou copiées avec --copier-tout.

Reprise : un transfert coupé reprend là où il s'était arrêté
(état dans ~/.local/state/spotify-transfert/etat.json).

Prérequis : une appli sur developer.spotify.com/dashboard avec l'adresse de
redirection http://127.0.0.1:8888/callback et les deux comptes ajoutés dans
User Management. Seul le Client ID est demandé (connexion PKCE, pas de secret).
"""

import argparse, base64, hashlib, html, http.server, json, os, secrets, shutil, subprocess, sys, time, urllib.error
import urllib.parse, urllib.request
from pathlib import Path

REDIRECT = "http://127.0.0.1:8888/callback"
PORT = 8888
AUTH_URL = "https://accounts.spotify.com/authorize"
TOKEN_URL = "https://accounts.spotify.com/api/token"
API = "https://api.spotify.com/v1"
SCOPES = " ".join([
    "playlist-read-private", "playlist-read-collaborative",
    "playlist-modify-private", "playlist-modify-public",
    "user-library-read", "user-library-modify",
    "user-follow-read", "user-follow-modify",
    "user-read-private", "user-read-email", "ugc-image-upload",
])
CONF = Path.home() / ".config/spotify-transfert/client_id"
ETAT = Path.home() / ".local/state/spotify-transfert/etat.json"
PARTIES = ("playlists", "likes", "albums", "artistes", "podcasts")
NAVIGATEURS = {
    "ANCIEN": ("firefox",),
    "NOUVEAU": ("brave-origin", "brave", "brave-browser"),
}
NOMS_NAV = {"firefox": "Firefox", "brave-origin": "Brave", "brave": "Brave",
            "brave-browser": "Brave", "xdg-open": "le navigateur par défaut"}


class ErreurApi(Exception):
    def __init__(self, code, texte, methode, url):
        self.code = code
        try:
            texte = json.loads(texte).get("error", {}).get("message", texte)
        except (ValueError, AttributeError):
            pass
        super().__init__(f"{methode} {url.replace(API, '').split('?')[0]} → {code} {texte}")


def b64url(octets):
    return base64.urlsafe_b64encode(octets).rstrip(b"=").decode()


def poster_formulaire(url, champs):
    req = urllib.request.Request(
        url, data=urllib.parse.urlencode(champs).encode(), method="POST",
        headers={"Content-Type": "application/x-www-form-urlencoded"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        raise ErreurApi(e.code, e.read().decode(errors="replace"), "POST", url)


class Compte:
    def __init__(self, client_id, jeton):
        self.client_id = client_id
        self._prendre(jeton)
        self.moi = self.req("GET", "/me")
        self.id = self.moi["id"]
        details = [f"id {self.id}"]
        details += [self.moi[k] for k in ("product", "email") if self.moi.get(k)]
        self.nom = f"{self.moi.get('display_name') or self.id} ({', '.join(details)})"

    def _prendre(self, jeton):
        self.acces = jeton["access_token"]
        self.rafraich = jeton.get("refresh_token", getattr(self, "rafraich", None))
        self.expire = time.time() + int(jeton.get("expires_in", 3600)) - 120

    def _rafraichir(self):
        self._prendre(poster_formulaire(TOKEN_URL, {
            "grant_type": "refresh_token", "refresh_token": self.rafraich,
            "client_id": self.client_id}))

    def req(self, methode, chemin, params=None, corps=None):
        url = chemin if chemin.startswith("http") else API + chemin
        if params:
            url += ("&" if "?" in url else "?") + urllib.parse.urlencode(params)
        for essai in range(10):
            if time.time() > self.expire:
                self._rafraichir()
            data = json.dumps(corps).encode() if corps is not None else None
            req = urllib.request.Request(url, data=data, method=methode, headers={
                "Authorization": "Bearer " + self.acces,
                "Content-Type": "application/json"})
            try:
                with urllib.request.urlopen(req, timeout=30) as r:
                    brut = r.read()
                try:
                    return json.loads(brut) if brut else {}
                except ValueError:
                    return {}
            except urllib.error.HTTPError as e:
                if e.code == 429:
                    attente = int(e.headers.get("Retry-After") or 5) + 1
                    print(f"   (Spotify demande une pause de {attente} s)")
                    time.sleep(attente)
                    continue
                if e.code == 401 and essai < 2:
                    self._rafraichir()
                    continue
                if e.code in (500, 502, 503, 504):
                    time.sleep(2 * (essai + 1))
                    continue
                raise ErreurApi(e.code, e.read().decode(errors="replace"), methode, url)
            except (urllib.error.URLError, TimeoutError, ConnectionError):
                time.sleep(2 * (essai + 1))
        raise ErreurApi(0, "réseau injoignable après 10 essais", methode, url)

    def pages(self, chemin, params=None, cle=None):
        data = self.req("GET", chemin, params)
        while True:
            bloc = data[cle] if cle else data
            yield from bloc.get("items") or []
            suivant = bloc.get("next")
            if not suivant:
                return
            data = self.req("GET", suivant)


def autoriser(client_id, qui, choix=None):
    verif = b64url(secrets.token_bytes(64))
    defi = b64url(hashlib.sha256(verif.encode()).digest())
    etat = secrets.token_urlsafe(16)
    url = AUTH_URL + "?" + urllib.parse.urlencode({
        "client_id": client_id, "response_type": "code", "redirect_uri": REDIRECT,
        "scope": SCOPES, "state": etat, "code_challenge_method": "S256",
        "code_challenge": defi, "show_dialog": "true"})
    retour = {}

    class Rappel(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            p = urllib.parse.urlparse(self.path)
            if p.path != "/callback":
                self.send_response(404)
                self.end_headers()
                return
            retour.update({k: v[0] for k, v in urllib.parse.parse_qs(p.query).items()})
            ok = "code" in retour
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            msg = ("Compte connecté. Tu peux fermer cet onglet et revenir au terminal."
                   if ok else "Connexion refusée. Reviens au terminal.")
            self.wfile.write(f"<html><body style='font:18px sans-serif;padding:40px'>"
                             f"{msg}</body></html>".encode())

        def log_message(self, format, *args):
            pass

    try:
        serveur = http.server.HTTPServer(("127.0.0.1", PORT), Rappel)
    except OSError:
        sys.exit(f"Le port {PORT} est déjà pris : ferme ce qui l'utilise et relance.")
    serveur.timeout = 5

    candidats = (choix,) if choix else NAVIGATEURS[qui]
    navigateur = next((n for n in candidats if shutil.which(n)), "xdg-open")
    nom_nav = NOMS_NAV.get(os.path.basename(navigateur), navigateur)
    lequel = "l'ancien" if qui == "ANCIEN" else "ton nouveau"
    print(f"\n=== Connexion au compte {qui} ===")
    print(f"La page Spotify va s'ouvrir dans {nom_nav}.")
    print(f"Vérifie le nom du compte affiché : il doit s'agir de {lequel} compte.")
    print("Sinon, clique sur « Pas vous ? » / « Not you? » pour changer de compte.")
    print(f"Si rien ne s'ouvre, colle ce lien dans {nom_nav} :\n{url}\n")
    try:
        subprocess.Popen([navigateur, url], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError:
        pass

    limite = time.time() + 600
    while "code" not in retour and "error" not in retour:
        if time.time() > limite:
            serveur.server_close()
            sys.exit("Pas de réponse en 10 minutes, abandon.")
        serveur.handle_request()
    serveur.server_close()

    if "error" in retour:
        sys.exit(f"Connexion refusée par Spotify : {retour['error']}")
    if retour.get("state") != etat:
        sys.exit("Réponse de connexion invalide (state différent), abandon.")
    jeton = poster_formulaire(TOKEN_URL, {
        "grant_type": "authorization_code", "code": retour["code"],
        "redirect_uri": REDIRECT, "client_id": client_id, "code_verifier": verif})
    try:
        compte = Compte(client_id, jeton)
    except ErreurApi as e:
        if e.code != 403:
            raise
        texte = str(e).lower()
        if "premium" in texte:
            conseil = ("Le compte qui a CRÉÉ l'appli sur developer.spotify.com doit avoir "
                       "Premium.\nRecrée l'appli en étant connecté avec le nouveau compte "
                       "(celui qui a Premium),\najoute les deux e-mails dans User Management, "
                       "puis relance avec --client-id <nouveau Client ID>.")
        elif "registered" in texte:
            conseil = ("Ce compte n'est pas autorisé dans l'appli. Dans User Management, "
                       "ajoute l'adresse e-mail EXACTE\nde ce compte Spotify (spotify.com › "
                       "Compte › Modifier le profil), attends une minute, puis relance.")
        else:
            conseil = "Raison inhabituelle : envoie ce message tel quel."
        sys.exit(f"\nSpotify refuse ce compte.\nRaison donnée par Spotify : {e}\n\n{conseil}")
    print(f"Connecté : {compte.nom}")
    return compte


def par_paquets(liste, taille):
    for i in range(0, len(liste), taille):
        yield liste[i:i + taille]


def charger_etat(cle):
    try:
        tout = json.loads(ETAT.read_text())
    except (OSError, ValueError):
        tout = {}
    return tout, tout.setdefault(cle, {"playlists": {}, "fait": []})


def sauver_etat(tout):
    ETAT.parent.mkdir(parents=True, exist_ok=True)
    tmp = ETAT.with_suffix(".tmp")
    tmp.write_text(json.dumps(tout, indent=1, ensure_ascii=False))
    tmp.replace(ETAT)


def elements_playlist(src, pid):
    for chemin in (f"/playlists/{pid}/items", f"/playlists/{pid}/tracks"):
        try:
            items = list(src.pages(chemin, {"limit": 50,
                                            "additional_types": "track,episode"}))
        except ErreurApi as e:
            if e.code == 404:
                continue
            raise
        uris, locaux = [], 0
        for it in items:
            obj = it.get("item") or it.get("track") or {}
            uri = obj.get("uri")
            if not uri:
                continue
            if obj.get("is_local") or uri.startswith("spotify:local:"):
                locaux += 1
                continue
            uris.append(uri)
        return uris, locaux
    return None, 0


def creer_playlist(dst, nom, description, public):
    corps = {"name": nom, "description": description[:300], "public": public}
    try:
        return dst.req("POST", "/me/playlists", corps=corps)["id"]
    except ErreurApi as e:
        if e.code not in (404, 405):
            raise
    return dst.req("POST", f"/users/{dst.id}/playlists", corps=corps)["id"]


def ajouter_a_playlist(dst, pid, uris):
    try:
        dst.req("POST", f"/playlists/{pid}/items", corps={"uris": uris})
    except ErreurApi as e:
        if e.code not in (404, 405):
            raise
        dst.req("POST", f"/playlists/{pid}/tracks", corps={"uris": uris})


def copier_pochette(src_pl, dst, pid):
    images = src_pl.get("images") or []
    if not images or "mosaic" in (images[0].get("url") or ""):
        return
    try:
        with urllib.request.urlopen(images[0]["url"], timeout=30) as r:
            octets = r.read()
        if len(octets) > 190_000:
            return
        req = urllib.request.Request(
            f"{API}/playlists/{pid}/images", method="PUT",
            data=base64.b64encode(octets),
            headers={"Authorization": "Bearer " + dst.acces, "Content-Type": "image/jpeg"})
        urllib.request.urlopen(req, timeout=30).close()
    except (urllib.error.URLError, OSError):
        pass


GENRES = {
    "titres": ("/me/tracks", "track", 50),
    "albums": ("/me/albums", "album", 20),
    "podcasts": ("/me/shows", "show", 50),
    "artistes": ("/me/following", "artist", 50),
}
LOT_BIBLIO = 20
REFUS = (403, 404, 405, 410)
biblio_seule = set()


def sauver_uris(dst, uris):
    try:
        dst.req("PUT", "/me/library", {"uris": ",".join(uris)})
    except ErreurApi as e:
        if e.code != 400:
            raise
        dst.req("PUT", "/me/library", corps={"uris": uris})


def sauver_ancien(dst, genre, lot, dates):
    chemin = GENRES[genre][0]
    if genre == "titres" and dates:
        try:
            dst.req("PUT", chemin, corps={"timed_ids": [
                {"id": i, "added_at": d} for i, d in zip(lot, dates)]})
            return
        except ErreurApi as e:
            if e.code != 400:
                raise
    params = {"ids": ",".join(lot)}
    if genre == "artistes":
        params["type"] = "artist"
    dst.req("PUT", chemin, params)


def sauver_bibliotheque(dst, genre, ids, dates=None, depart=0, apres_lot=None):
    cle_type, taille = GENRES[genre][1], GENRES[genre][2]
    fait = depart
    while fait < len(ids):
        if genre in biblio_seule:
            lot = ids[fait:fait + LOT_BIBLIO]
            sauver_uris(dst, [f"spotify:{cle_type}:{i}" for i in lot])
        else:
            lot = ids[fait:fait + taille]
            try:
                sauver_ancien(dst, genre, lot, dates[fait:fait + taille] if dates else None)
            except ErreurApi as e:
                if e.code not in REFUS:
                    raise
                biblio_seule.add(genre)
                continue
        fait += len(lot)
        if apres_lot:
            apres_lot(fait)


def suivre_playlist(dst, pid):
    if "playlists" not in biblio_seule:
        try:
            dst.req("PUT", f"/playlists/{pid}/followers", corps={"public": False})
            return
        except ErreurApi as e:
            if e.code not in REFUS:
                raise
            biblio_seule.add("playlists")
    sauver_uris(dst, [f"spotify:playlist:{pid}"])


def lire_source(src, parties):
    print("\nLecture de l'ancien compte…")
    data = {"playlists": [], "likes": [], "albums": [], "artistes": [], "podcasts": []}
    if "playlists" in parties:
        data["playlists"] = list(src.pages("/me/playlists", {"limit": 50}))
        print(f"  playlists        : {len(data['playlists'])}")
    if "likes" in parties:
        for it in src.pages("/me/tracks", {"limit": 50}):
            t = it.get("track") or it.get("item") or {}
            if t.get("id") and not t.get("is_local"):
                data["likes"].append((t["id"], it.get("added_at")))
        print(f"  titres likés     : {len(data['likes'])}")
    if "albums" in parties:
        data["albums"] = [it["album"]["id"] for it in src.pages("/me/albums", {"limit": 50})
                          if it.get("album", {}).get("id")]
        print(f"  albums           : {len(data['albums'])}")
    if "artistes" in parties:
        data["artistes"] = [a["id"] for a in src.pages(
            "/me/following", {"type": "artist", "limit": 50}, cle="artists")]
        print(f"  artistes suivis  : {len(data['artistes'])}")
    if "podcasts" in parties:
        data["podcasts"] = [it["show"]["id"] for it in src.pages("/me/shows", {"limit": 50})
                            if it.get("show", {}).get("id")]
        print(f"  podcasts suivis  : {len(data['podcasts'])}")
    return data


def transferer(src, dst, data, parties, copier_tout):
    tout, etat = charger_etat(f"{src.id}->{dst.id}")
    bilan = {"copiées": 0, "suivies": 0, "titres": 0, "locaux": 0, "échecs": []}

    if "playlists" in parties:
        print("\nPlaylists…")
        for pl in reversed(data["playlists"]):
            pid, nom = pl["id"], pl.get("name") or "Sans nom"
            a_moi = (pl.get("owner") or {}).get("id") == src.id
            suivi = etat["playlists"].get(pid, {})
            if suivi.get("fini"):
                continue
            try:
                if not a_moi and not copier_tout and not suivi.get("nouvelle"):
                    try:
                        suivre_playlist(dst, pid)
                        etat["playlists"][pid] = {"fini": True, "suivie": True}
                        sauver_etat(tout)
                        bilan["suivies"] += 1
                        print(f"  suivie  : {nom}")
                        continue
                    except ErreurApi as e:
                        print(f"  suivi refusé ({e.code}), copie à la place : {nom}")
                uris, locaux = elements_playlist(src, pid)
                if uris is None:
                    raise ErreurApi(404, "playlist illisible via l'API", "GET", pid)
                bilan["locaux"] += locaux
                nouvelle = suivi.get("nouvelle")
                if not nouvelle:
                    desc = html.unescape(pl.get("description") or "")
                    if not a_moi:
                        auteur = (pl.get("owner") or {}).get("display_name") or "un autre compte"
                        desc = f"Copie de la playlist de {auteur}. {desc}".strip()
                    nouvelle = creer_playlist(dst, nom, desc, bool(pl.get("public")))
                    copier_pochette(pl, dst, nouvelle)
                    suivi = etat["playlists"][pid] = {"nouvelle": nouvelle, "ajoutes": 0}
                    sauver_etat(tout)
                deja = suivi.get("ajoutes", 0)
                for paquet in par_paquets(uris[deja:], 100):
                    ajouter_a_playlist(dst, nouvelle, paquet)
                    suivi["ajoutes"] = suivi.get("ajoutes", 0) + len(paquet)
                    sauver_etat(tout)
                suivi["fini"] = True
                sauver_etat(tout)
                bilan["copiées"] += 1
                bilan["titres"] += len(uris) - deja
                print(f"  copiée  : {nom} ({len(uris)} titres)")
            except ErreurApi as e:
                bilan["échecs"].append(f"playlist « {nom} » : {e}")
                print(f"  ÉCHEC   : {nom} ({e})")

    etapes = [
        ("likes", "titres", "Titres likés"),
        ("albums", "albums", "Albums"),
        ("artistes", "artistes", "Artistes suivis"),
        ("podcasts", "podcasts", "Podcasts suivis"),
    ]
    progres = etat.setdefault("progres", {})
    for partie, genre, titre in etapes:
        if partie not in parties or partie in etat["fait"] or not data[partie]:
            continue
        total = len(data[partie])
        depart = min(progres.get(partie, 0), total)
        print(f"\n{titre}…" + (f" (reprise à {depart}/{total})" if depart else ""))

        def noter(n, partie=partie, total=total):
            progres[partie] = n
            sauver_etat(tout)
            print(f"\r  {n}/{total}", end="", flush=True)

        try:
            if partie == "likes":
                anciens_dabord = list(reversed(data["likes"]))
                ids = [i for i, _ in anciens_dabord]
                dates = [d for _, d in anciens_dabord]
                sauver_bibliotheque(dst, genre, ids, dates if all(dates) else None,
                                    depart, noter)
            else:
                sauver_bibliotheque(dst, genre, list(reversed(data[partie])), None,
                                    depart, noter)
            etat["fait"].append(partie)
            sauver_etat(tout)
            print(f"\r  {total} ajoutés          ")
        except ErreurApi as e:
            print()
            bilan["échecs"].append(f"{titre} : {e}")
            print(f"  ÉCHEC : {e}")
    return bilan


def lire_client_id(arg):
    if arg:
        cid = arg.strip()
    elif os.environ.get("SPOTIFY_CLIENT_ID"):
        cid = os.environ["SPOTIFY_CLIENT_ID"].strip()
    elif CONF.exists():
        cid = CONF.read_text().strip()
    else:
        cid = input("Client ID de ton appli Spotify (developer.spotify.com) : ").strip()
    if len(cid) != 32 or not cid.isalnum():
        sys.exit("Ce Client ID ne ressemble pas à un identifiant Spotify (32 caractères).")
    CONF.parent.mkdir(parents=True, exist_ok=True)
    CONF.write_text(cid + "\n")
    CONF.chmod(0o600)
    return cid


def main():
    ap = argparse.ArgumentParser(
        description="Copie playlists, titres likés, albums, artistes et podcasts "
                    "d'un compte Spotify vers un autre.")
    ap.add_argument("--client-id", help="Client ID de l'appli Spotify (gardé ensuite)")
    ap.add_argument("--essai", action="store_true",
                    help="lit seulement l'ancien compte et affiche ce qui serait copié")
    ap.add_argument("--seulement", default=",".join(PARTIES),
                    help="parties à copier, séparées par des virgules : " + ",".join(PARTIES))
    ap.add_argument("--copier-tout", action="store_true",
                    help="copier aussi les playlists des autres au lieu de les suivre")
    ap.add_argument("--nav-ancien", metavar="COMMANDE",
                    help="navigateur pour l'ancien compte (défaut : firefox)")
    ap.add_argument("--nav-nouveau", metavar="COMMANDE",
                    help="navigateur pour le nouveau compte (défaut : brave-origin)")
    ap.add_argument("--oui", action="store_true", help="ne pas demander de confirmation")
    ap.add_argument("--oublier", action="store_true",
                    help="effacer l'état de reprise et repartir de zéro")
    args = ap.parse_args()

    parties = {p.strip() for p in args.seulement.split(",") if p.strip()}
    inconnues = parties - set(PARTIES)
    if inconnues:
        sys.exit(f"Partie inconnue : {', '.join(sorted(inconnues))}")
    if args.oublier and ETAT.exists():
        ETAT.unlink()
        print("État de reprise effacé.")

    client_id = lire_client_id(args.client_id)
    src = autoriser(client_id, "ANCIEN", args.nav_ancien)
    data = lire_source(src, parties)
    if args.essai:
        print("\nEssai terminé : rien n'a été copié.")
        return

    dst = autoriser(client_id, "NOUVEAU", args.nav_nouveau)
    if dst.id == src.id:
        sys.exit("\nC'est le même compte deux fois. Relance et, sur la page Spotify du "
                 "nouveau compte, clique sur « Pas vous ? » pour changer de compte.")

    print(f"\nDe   : {src.nom}\nVers : {dst.nom}")
    if src.moi.get("display_name") == dst.moi.get("display_name"):
        print("Les deux comptes portent le même nom : ce sont les id qui les distinguent.")
    if not args.oui and input("Lancer la copie ? [o/N] ").strip().lower() not in ("o", "oui"):
        sys.exit("Annulé.")

    bilan = transferer(src, dst, data, parties, args.copier_tout)
    print("\n=== Bilan ===")
    print(f"Playlists copiées : {bilan['copiées']} ({bilan['titres']} titres)")
    print(f"Playlists suivies : {bilan['suivies']}")
    if bilan["locaux"]:
        print(f"Fichiers locaux ignorés : {bilan['locaux']} (impossibles à copier)")
    if bilan["échecs"]:
        print(f"Échecs : {len(bilan['échecs'])}")
        for e in bilan["échecs"]:
            print("  - " + e)
        print("Relance la même commande : ce qui est déjà fait est sauté.")
    else:
        print("Tout est copié.")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("\nInterrompu. Relance la même commande pour reprendre.")
    except ErreurApi as e:
        sys.exit(f"\nErreur Spotify : {e}\nRelance la même commande pour reprendre.")
