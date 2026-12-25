#!/usr/bin/env python3
"""island-sync.py — état de la synchro et des flux pour la carte « Synchro » de l'île. Sortie : un JSON.
  syncthing : démon local (REST 127.0.0.1:8384, clé lue dans ~/.local/state/syncthing/config.xml) : dossiers
              (état, % restant) et appareils (connecté ou non, adresse).
  freshrss  : nombre d'articles non lus via l'API Google Reader, SI ~/.config/homelab/freshrss.conf existe
              (deux lignes : « user=… » et « pass=… », mot de passe API à créer dans FreshRSS › Profil). Sinon
              « configured: false »."""
import json, os, re, sys, urllib.parse, urllib.request

HOME = os.path.expanduser("~")


def syncthing():
    try:
        x = open(HOME + "/.local/state/syncthing/config.xml").read()
        key = re.search(r"<apikey>([^<]+)</apikey>", x).group(1)
        addr = re.search(r"<gui[^>]*>.*?<address>([^<]+)</address>", x, re.S).group(1)

        def get(p):
            r = urllib.request.Request("http://%s%s" % (addr, p), headers={"X-API-Key": key})
            return json.load(urllib.request.urlopen(r, timeout=4))

        folders = []
        for f in get("/rest/config/folders"):
            d = get("/rest/db/status?folder=" + urllib.parse.quote(f["id"]))
            total = d.get("globalBytes") or 0
            need = d.get("needBytes") or 0
            folders.append({"label": f.get("label") or f["id"], "state": d.get("state", "?"),
                            "need": need, "needItems": d.get("needItems", 0),
                            "pct": 100 if not total else round(100 * (total - need) / total)})
        conns = get("/rest/system/connections").get("connections", {})
        names = {d["deviceID"]: d.get("name", d["deviceID"][:7]) for d in get("/rest/config/devices")}
        me = get("/rest/system/status").get("myID")
        devices = [{"name": names.get(i, i[:7]), "connected": bool(c.get("connected")), "address": c.get("address", "")}
                   for i, c in conns.items() if i != me]
        return {"ok": True, "folders": folders, "devices": devices}
    except Exception as e:
        return {"ok": False, "err": str(e)[:80]}


def freshrss():
    conf = HOME + "/.config/homelab/freshrss.conf"
    if not os.path.exists(conf):
        return {"configured": False}
    try:
        kv = dict(l.strip().split("=", 1) for l in open(conf) if "=" in l)
        base = kv.get("url", "http://192.0.2.100:8082").rstrip("/") + "/api/greader.php"
        r = urllib.request.urlopen(base + "/accounts/ClientLogin", data=urllib.parse.urlencode(
            {"Email": kv["user"], "Passwd": kv["pass"]}).encode(), timeout=5).read().decode()
        auth = re.search(r"Auth=(\S+)", r).group(1)
        r = urllib.request.Request(base + "/reader/api/0/unread-count?output=json",
                                   headers={"Authorization": "GoogleLogin auth=" + auth})
        d = json.load(urllib.request.urlopen(r, timeout=5))
        total = next((u["count"] for u in d.get("unreadcounts", []) if u["id"].endswith("/state/com.google/reading-list")), 0)
        return {"configured": True, "unread": total}
    except Exception as e:
        return {"configured": True, "unread": None, "err": str(e)[:80]}


print(json.dumps({"syncthing": syncthing(), "freshrss": freshrss()}, ensure_ascii=False))
