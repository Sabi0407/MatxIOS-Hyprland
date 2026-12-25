#!/usr/bin/env python3
"""island-downloads.py — téléchargements du navigateur pour l'île (Downloads.qml).

Surveille ~/Téléchargements (premier niveau) et publie une ligne JSON :
  {"active": [{"name", "bytes", "bps", "total", "eta"}], "done": null}   pendant
  {"active": [], "done": {"name", "path", "bytes"}}                à la fin

- en cours : fichiers temporaires des navigateurs, *.crdownload (Brave,
  Chromium) et *.part (Firefox) ; taille et débit mesurés à chaque passage ;
- terminé : quand un temporaire disparaît, le fichier final est le plus
  récent non temporaire, non vide, modifié dans les 15 dernières secondes
  ;
- échec : un temporaire disparaît sans fichier final -> {"failed": {"name",
  "reason": "Annulé ou échoué"}} ; Brave/Chromium : téléchargement marqué
  interrompu dans History -> raison précise (réseau, disque plein...) ;
- interrompu : un téléchargement en cours qui n'a plus reçu un octet depuis
  STALL secondes porte "stalled": <secondes> (coupure réseau, serveur muet).
Firefox avec le module firefox-island/ (autoconfig) : liste exacte lue
dans ~/.cache/dynamique-island/firefox-downloads.json — en pause
("paused"), en échec, taille et débit réels ; "id" + "ctl" permettent à
l'île de lui envoyer pause / reprise / annulation / ouverture.
Relevé toutes les 0,7 s pendant un téléchargement, 2 s sinon.
"""
import glob
import json
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import time
import urllib.request
import urllib.parse
import threading

_PARENT = os.getppid()


def parent_gone():
    """L'île (parent) a disparu : le script ne doit pas lui survivre."""
    return os.getppid() != _PARENT

SRC = os.environ.get("XDG_DOWNLOAD_DIR") or os.path.expanduser("~/Téléchargements")
TEMP_RE = re.compile(r"\.(crdownload|part)$", re.I)
UNCONFIRMED_RE = re.compile(r"^(Unconfirmed|Non confirmé) \d+\.crdownload$", re.I)
STALL = 20
# Raisons d'interruption Chromium (download_interrupt_reason_values.h)
REASONS = {1: "Erreur de fichier", 2: "Erreur de fichier", 3: "Accès refusé", 4: "Disque plein",
           5: "Nom trop long", 6: "Fichier trop gros", 7: "Bloqué (virus)", 10: "Fichier bloqué",
           11: "Vérification échouée", 20: "Erreur réseau", 21: "Délai réseau dépassé",
           22: "Connexion perdue", 23: "Serveur injoignable", 24: "Requête refusée",
           30: "Erreur du serveur", 31: "Reprise impossible", 32: "Fichier introuvable sur le serveur",
           33: "Accès refusé par le serveur", 34: "Certificat invalide", 35: "Accès interdit",
           36: "Serveur indisponible", 40: "Annulé", 41: "Navigateur fermé", 50: "Navigateur planté"}


def scan():
    temps, finals = {}, []
    try:
        with os.scandir(SRC) as it:
            for e in it:
                try:
                    if not e.is_file(follow_symlinks=False):
                        continue
                    st = e.stat(follow_symlinks=False)
                except OSError:
                    continue
                if TEMP_RE.search(e.name):
                    # « Non confirmé N.crdownload » resté là depuis plus de 10 min : téléchargement abandonné, pas une coupure en cours
                    if UNCONFIRMED_RE.match(e.name) and time.time() - st.st_mtime > 600:
                        continue
                    temps[e.name] = st.st_size
                elif st.st_size > 0 and not e.name.startswith("."):
                    finals.append((st.st_mtime, e.name, st.st_size))
    except OSError:
        pass
    return temps, finals


def display(name):
    """Nom lisible d'un temporaire : sans l'extension temporaire, et sans le
    segment aléatoire de Firefox (« film.Ab12Cd.mkv.part » → « film.mkv »)."""
    base = TEMP_RE.sub("", name)
    if UNCONFIRMED_RE.match(name):
        return "Téléchargement…"
    # Firefox insère un code aléatoire (6 à 8 caractères) juste après le
    # premier segment du nom : « ElegantAngel.hue7-Paf.26.01.26….mp4.part »
    # pour « ElegantAngel.26.01.26….mp4 ».
    parts = base.split(".")
    if name.lower().endswith(".part") and len(parts) >= 3:
        seg = parts[1]
        if (re.fullmatch(r"[A-Za-z0-9_-]{6,8}", seg) and not seg.isdigit()
                and not re.fullmatch(r"[A-Z]?[a-z]+", seg)):
            return ".".join(parts[:1] + parts[2:])
    return base


# Taille totale des téléchargements Brave / Chromium en cours : leur base
# History la connaît dès le début (Content-Length) ; copiée avant lecture
# pour ne pas gêner le navigateur. Firefox ne l'écrit qu'à la fin : pas de
# taille totale (ni de temps restant) pour lui.
HISTORIES = ("~/.config/BraveSoftware/*/*/History", "~/.config/chromium/*/History")
_totals, _totals_t = {}, 0.0
_bad = {}   # .crdownload interrompus (History state 4) -> raison


def chromium_totals():
    global _totals, _totals_t
    if time.monotonic() - _totals_t < 3:
        return _totals
    _totals_t = time.monotonic()
    out, bad = {}, {}
    for pat in HISTORIES:
        for h in glob.glob(os.path.expanduser(pat)):
            try:
                if time.time() - os.path.getmtime(h) > 86400 * 2:
                    continue
                with tempfile.NamedTemporaryFile(suffix=".db") as tmp:
                    shutil.copyfile(h, tmp.name)
                    con = sqlite3.connect(tmp.name)
                    for cur, total in con.execute(
                            "SELECT current_path, total_bytes FROM downloads WHERE state = 0 AND total_bytes > 0"):
                        out[os.path.basename(cur)] = total
                    # state 2 = annulé, 4 = interrompu ; le .crdownload reste sur le disque
                    for cur, reason in con.execute(
                            "SELECT current_path, interrupt_reason FROM downloads WHERE state = 4"):
                        bad[os.path.basename(cur)] = REASONS.get(reason, "Échec")
                    con.close()
            except Exception:
                pass
    _totals = out
    _bad.clear(); _bad.update(bad)
    return out


# Firefox n'écrit pas la taille totale d'un téléchargement en cours, mais il
# note l'adresse source dès le départ (places.sqlite, annotation
# downloads/destinationFileURI) : on demande la taille au serveur (HEAD,
# Content-Length), une seule fois par fichier, en arrière-plan.
FF_PLACES = "~/.mozilla/firefox/*/places.sqlite"
_ff_total = {}      # nom final -> octets (0 = inconnu, déjà tenté)
_ff_pending = set()


def _ff_source_urls():
    out = {}
    for db in glob.glob(os.path.expanduser(FF_PLACES)):
        try:
            if time.time() - os.path.getmtime(db) > 86400 * 2 and not os.path.exists(db + "-wal"):
                continue
            with tempfile.TemporaryDirectory() as d:
                shutil.copyfile(db, os.path.join(d, "p.sqlite"))
                if os.path.exists(db + "-wal"):
                    shutil.copyfile(db + "-wal", os.path.join(d, "p.sqlite-wal"))
                con = sqlite3.connect(os.path.join(d, "p.sqlite"))
                for url, dest in con.execute(
                        "SELECT p.url, a.content FROM moz_annos a "
                        "JOIN moz_anno_attributes n ON n.id = a.anno_attribute_id "
                        "JOIN moz_places p ON p.id = a.place_id "
                        "WHERE n.name = 'downloads/destinationFileURI' "
                        "ORDER BY a.dateAdded DESC LIMIT 40"):
                    name = urllib.parse.unquote(os.path.basename(dest))
                    out.setdefault(name, url)
                con.close()
        except Exception:
            pass
    return out


def _ff_fetch(names):
    urls = _ff_source_urls()
    for name in names:
        total = 0
        url = urls.get(name)
        if url:
            try:
                req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "Mozilla/5.0"})
                with urllib.request.urlopen(req, timeout=8) as r:
                    total = int(r.headers.get("Content-Length") or 0)
            except Exception:
                total = 0
        _ff_total[name] = total
        _ff_pending.discard(name)


def firefox_totals(names):
    """{nom final: taille} pour les .part Firefox ; lance la recherche des inconnus."""
    todo = [n for n in names if n not in _ff_total and n not in _ff_pending]
    if todo:
        _ff_pending.update(todo)
        threading.Thread(target=_ff_fetch, args=(todo,), daemon=True).start()
    return {n: _ff_total.get(n, 0) for n in names}


# Firefox avec le module dynamique-island (firefox-island/) : état exact de
# chaque téléchargement (en pause, en échec, taille totale, débit) et
# pilotage pause / reprise / annulation. Sans lui, repli sur les .part.
FF_STATE = os.path.join(os.environ.get("ISLAND_FF_DIR") or os.path.expanduser("~/.cache/dynamique-island"),
                        "firefox-downloads.json")


def firefox_live():
    """Liste des téléchargements Firefox, ou None si le module ne tourne pas."""
    try:
        with open(FF_STATE) as f:
            st = json.load(f)
        with open(f"/proc/{int(st['pid'])}/comm") as f:
            if not f.read().startswith("firefox"):
                return None
        return st.get("items", [])
    except (OSError, ValueError, KeyError, TypeError):
        return None


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


def main():
    last, last_t = {}, None
    rates = {}
    grew = {}        # temporaire -> dernier instant où il a grossi
    born = {}        # temporaire -> début observé (epoch) : durée affichée quand le navigateur ne donne pas la taille
    failed_seen = set()
    idle_sent = False
    last_done = None
    ff_prev, ff_last = {}, {}   # id Firefox -> état / octets au passage précédent
    while True:
        if parent_gone():
            return
        t = time.monotonic()
        temps, finals = scan()
        ff_items = firefox_live()
        if ff_items is not None:
            # Firefox se décrit lui-même : ses .part ne sont plus devinés.
            temps = {n: v for n, v in temps.items() if not n.lower().endswith(".part")}
        totals = chromium_totals() if any(n.lower().endswith(".crdownload") for n in temps) else {}
        ff_names = {n: display(n) for n in temps if n.lower().endswith(".part")}
        ff = firefox_totals(list(ff_names.values())) if ff_names else {}
        active = []
        for name, size in temps.items():
            bps = 0.0
            if last_t is not None and name in last:
                inst = max(0, size - last[name]) / max(0.2, t - last_t)
                bps = 0.6 * rates.get(name, inst) + 0.4 * inst   # lissé
            rates[name] = bps
            born.setdefault(name, time.time())
            total = totals.get(name, 0) or ff.get(ff_names.get(name, ""), 0)
            if name not in last or size != last[name]:
                grew[name] = t
            stalled = int(t - grew.get(name, t))
            reason = _bad.get(name, "")
            eta = round((total - size) / bps) if total > size and bps > 1024 and not reason else -1
            item = {"name": display(name), "bytes": size, "bps": 0 if reason else round(bps),
                    "total": total, "eta": eta, "since": round(born[name])}
            if reason:
                item["failed"] = reason
            elif stalled >= STALL:
                item["stalled"] = stalled
            active.append(item)
        ff_done = None
        for it in ff_items or []:
            fid, st = it["id"], it["state"]
            if st == "done":
                if ff_prev.get(fid, "done") != "done":
                    ff_done = {"name": it["name"], "path": fid, "bytes": it["bytes"]}
                continue
            if st != "running" or fid not in ff_last or it["bytes"] != ff_last[fid]:
                grew[fid] = t
            stalled = int(t - grew.get(fid, t))
            bps = it["bps"] if st == "running" else 0
            total = it["total"]
            # À la reprise, Firefox annonce un instant 0 octet : garder l'acquis.
            if not it["bytes"] and ff_last.get(fid):
                it["bytes"] = ff_last[fid]
            item = {"name": it["name"], "id": fid, "ctl": True, "bytes": it["bytes"], "bps": bps,
                    "total": total, "canPause": it["canPause"], "launch": it["launch"],
                    "eta": round((total - it["bytes"]) / bps) if total > it["bytes"] and bps > 1024 else -1}
            if st == "paused":
                item["paused"] = True
            elif st == "failed":
                item["failed"] = it["error"] or "Échec"
            elif stalled >= STALL:
                item["stalled"] = stalled
            active.append(item)
        ff_prev = {it["id"]: it["state"] for it in ff_items or []}
        ff_bytes = {it["id"]: it["bytes"] for it in ff_items or []}
        # « Unconfirmed 123.crdownload » est renommé au vrai nom en cours de
        # route : sa disparition n'est pas une fin de téléchargement.
        # (les .part laissés de côté quand Firefox passe en mode piloté ne
        # sont pas des fins de téléchargement non plus)
        gone = [n for n in last if n not in temps
                and not (ff_items is not None and n.lower().endswith(".part"))]
        for fid in ff_last:
            if fid not in ff_bytes:
                grew.pop(fid, None)
        done, failed = ff_done, None
        real_gone = [n for n in gone if not UNCONFIRMED_RE.match(n)]
        if real_gone:
            now = time.time()
            recent = sorted((f for f in finals if now - f[0] < 15), reverse=True)
            if done:
                pass
            elif recent and (recent[0][1], recent[0][2]) != last_done:
                _, fname, fsize = recent[0]
                last_done = (fname, fsize)
                done = {"name": fname, "path": os.path.join(SRC, fname), "bytes": fsize}
            else:
                # Temporaire disparu sans fichier final : annulé ou échoué.
                failed = {"name": display(real_gone[0]), "bytes": last.get(real_gone[0], 0),
                          "reason": "Annulé ou échoué"}
            for n in gone:
                born.pop(n, None)
                rates.pop(n, None)
                grew.pop(n, None)
        # Échec Chromium signalé une seule fois (le .crdownload peut rester longtemps)
        for name in temps:
            r = _bad.get(name)
            if r and name not in failed_seen:
                failed_seen.add(name)
                failed = failed or {"name": display(name), "bytes": temps[name], "reason": r}
        if active or done or failed or not idle_sent:
            emit({"active": sorted(active, key=lambda a: a["name"]), "done": done, "failed": failed})
            idle_sent = not active and not done and not failed
        last, last_t, ff_last = temps, t, ff_bytes
        busy = temps or any(it["state"] != "done" for it in ff_items or [])
        time.sleep(0.7 if busy else 2.0)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
