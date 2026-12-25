pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Nettoyage » de la fenêtre Réglages : ce qui prend de la place et peut
 * partir, avec un bouton par catégorie (second clic = confirmation).
 *  - Caches application par application (Spotify, Brave…) : Scripts/system/outils/caches.sh,
 *    refusé tant que l'application est ouverte ;
 *  - Corbeille ;
 *  - Téléchargements de plus de 30 jours → envoyés à la corbeille ;
 *  - Système (root, une seule demande de mot de passe) : vieux paquets du
 *    cache pacman, paquets orphelins, journaux de plus de 7 jours.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: 18

    property var info: ({})
    property string armed: ""      // catégorie en attente de confirmation
    property string running: ""
    property string done: ""

    // ── Caches par application ──
    readonly property string cacheScript: Quickshell.env("HOME") + "/.config/Scripts/system/outils/caches.sh"
    readonly property var apps: [
        { id: "spotify", name: "Spotify", icon: "spotify", info: "musique en cache ; les titres hors ligne seront retéléchargés" },
        { id: "brave", name: "Brave", icon: "globe", info: "cache et données de sites ; réglages et comptes gardés" },
        { id: "firefox", name: "Firefox", icon: "globe", info: "cache des pages ; réglages et comptes gardés" },
        { id: "telegram", name: "Telegram", icon: "telegram", info: "photos et vidéos déjà vues, retéléchargeables" },
        { id: "obsidian", name: "Obsidian", icon: "obsidian", info: "cache de l'application ; les notes ne sont pas touchées" },
        { id: "plantages", name: "Rapports de plantage", icon: "alert", info: "mot de passe demandé dans l'île" },
        { id: "divers", name: "Petits caches", icon: "layers", info: "miniatures, yay, VSCodium, Vesktop" }
    ]
    property var caches: ({})
    property string refus: ""      // application encore ouverte au moment de vider
    readonly property real totalLibre: page.apps.reduce(function (t, a) {
        var c = page.caches[a.id];
        return t + (c && !c.ouvert ? c.octets : 0);
    }, 0)
    readonly property string ouvertes: page.apps.filter(function (a) { return (page.caches[a.id] || {}).ouvert; })
        .map(function (a) { return a.name; }).join(", ")
    function appStatus(a) {
        var c = page.caches[a.id];
        if (page.refus === a.id) return "Ferme " + a.name + " d'abord, puis réessaie";
        return (c ? page.gb(c.octets) : "…") + (c && c.ouvert ? " · à fermer avant" : "") + " · " + a.info;
    }
    Process {
        id: appsProbe
        running: true
        command: [page.cacheScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var m = {};
                    JSON.parse(this.text).forEach(function (c) { m[c.id] = c; });
                    page.caches = m;
                } catch (e) {}
            }
        }
    }

    function gb(b) {
        b = Number(b) || 0;
        return b >= 1e9 ? (b / 1e9).toFixed(1).replace(".", ",") + " Go" : b >= 1e6 ? Math.round(b / 1e6) + " Mo" : Math.round(b / 1e3) + " Ko";
    }

    Process {
        id: probe
        running: true
        command: ["bash", "-c", `
            trash=$(du -sb "$HOME/.local/share/Trash" 2>/dev/null | cut -f1)
            old=$(find "$HOME/Téléchargements" -maxdepth 1 -mindepth 1 -mtime +30 -printf '%s\\n' 2>/dev/null)
            oldn=$(printf '%s' "$old" | grep -c . ); olds=$(printf '%s\\n' "$old" | awk '{s+=$1} END {print s+0}')
            pac=$(du -sb /var/cache/pacman/pkg 2>/dev/null | cut -f1)
            orph=$(pacman -Qtdq 2>/dev/null | wc -l)
            jour=$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.,]+[KMGT]' | head -1)
            printf '{"trash":%s,"oldn":%s,"olds":%s,"pac":%s,"orph":%s,"jour":"%s"}' \\
              "\${trash:-0}" "\${oldn:-0}" "\${olds:-0}" "\${pac:-0}" "\${orph:-0}" "\${jour:-?}"
        `]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: worker
        onExited: (code) => {
            page.done = code === 0 ? page.running : "";
            page.refus = code === 2 ? page.running.replace("app:", "") : "";
            page.running = "";
            probe.running = true;
            appsProbe.running = true;
        }
    }

    function act(kind) {
        if (worker.running) return;
        if (page.armed !== kind) { page.armed = kind; return; }
        page.armed = "";
        page.running = kind;
        page.done = "";
        page.refus = "";
        var cmd;
        if (kind.indexOf("app:") === 0)
            cmd = [page.cacheScript, "clear", kind.slice(4)];
        else if (kind === "trash")
            cmd = ["gio", "trash", "--empty"];
        else if (kind === "old")
            cmd = ["bash", "-c", "find \"$HOME/Téléchargements\" -maxdepth 1 -mindepth 1 -mtime +30 -exec gio trash -- {} +"];
        else
            cmd = ["pkexec", "/bin/sh", "-c", "paccache -rk3; paccache -ruk0; o=$(pacman -Qtdq 2>/dev/null); [ -n \"$o\" ] && pacman -Rns --noconfirm $o; journalctl --vacuum-time=7d >/dev/null 2>&1; true"];
        worker.command = cmd;
        worker.running = true;
    }
    function label(kind, base) {
        return page.running === kind ? "En cours…" : page.armed === kind ? "Confirmer ?" : page.done === kind ? "Fait ✓" : base;
    }

    ReglagesGroupe {
        title: "Ton dossier"
        note: "Rien n'est effacé de tes documents : les vieux téléchargements partent à la corbeille, tu peux les récupérer."

        SettingsRow {
            info: "Met à la corbeille les fichiers du dossier Téléchargements vieux de plus de 30 jours."
            name: "Téléchargements de plus de 30 jours"
            status: (page.info.oldn || 0) + " élément(s) · " + page.gb(page.info.olds) + " · envoyés à la corbeille"
            icon: "download"
            Row {
                spacing: 8
                ReglagesBouton { label: "Voir"; onClicked: Quickshell.execDetached(["thunar", Quickshell.env("HOME") + "/Téléchargements"]) }
                ReglagesBouton { label: page.label("old", "Ranger"); icon: "trash"; enabled: !worker.running && (page.info.oldn || 0) > 0; onClicked: page.act("old") }
            }
        }
        SettingsRow {
            info: "Vide définitivement la corbeille."
            name: "Corbeille"
            status: page.gb(page.info.trash) + " · vidée pour de bon"
            icon: "trash"
            last: true
            ReglagesBouton { label: page.label("trash", "Vider"); icon: "trash"; enabled: !worker.running && (page.info.trash || 0) > 4096; onClicked: page.act("trash") }
        }
    }

    ReglagesGroupe {
        title: "Caches par application"
        note: "Rien de personnel n'est effacé. Ferme l'application avant de vider son cache."

        SettingsRow {
            name: "Tu peux libérer " + page.gb(page.totalLibre)
            status: page.ouvertes.length ? "Sans " + page.ouvertes + " : à fermer d'abord" : "Toutes les applications sont fermées"
            icon: "drive"
            ReglagesBouton {
                label: page.label("app:tout", "Tout vider")
                icon: "trash"
                primary: true
                enabled: !worker.running && page.totalLibre > 1000000
                onClicked: page.act("app:tout")
            }
        }
        Repeater {
            model: page.apps
            delegate: SettingsRow {
                id: ligne
                required property var modelData
                required property int index
                name: modelData.name
                status: page.appStatus(modelData)
                icon: modelData.icon
                last: index === page.apps.length - 1
                ReglagesBouton {
                    label: page.label("app:" + ligne.modelData.id, "Vider")
                    icon: "trash"
                    enabled: !worker.running && ((page.caches[ligne.modelData.id] || {}).octets || 0) > 1000000
                    onClicked: page.act("app:" + ligne.modelData.id)
                }
            }
        }
    }

    ReglagesGroupe {
        title: "Système"

        SettingsRow {
            info: "Vide le cache de pacman et les vieux journaux système (droits administrateur)."
            name: "Paquets et journaux"
            status: "Cache pacman " + page.gb(page.info.pac) + " · " + (page.info.orph || 0) + " paquet(s) orphelin(s) · journaux " + (page.info.jour || "?")
            icon: "drive"
            last: true
            ReglagesBouton { label: page.label("system", "Nettoyer"); primary: true; enabled: !worker.running; onClicked: page.act("system") }
        }
    }

    ReglagesBouton {
        label: "Recalculer"
        icon: "refresh"
        enabled: !probe.running && !appsProbe.running
        onClicked: { probe.running = true; appsProbe.running = true; }
    }
}
