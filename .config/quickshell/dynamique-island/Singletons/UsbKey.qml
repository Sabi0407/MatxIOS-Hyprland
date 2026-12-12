pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Clé USB chiffrée (LUKS) branchée mais verrouillée → sur demande (clic sur
 * « Verrouillée » dans la page Sauvegarde USB), l'île la déverrouille
 * (UsbUnlockCard) au lieu d'obliger à passer par un terminal.
 *
 * Détection : `udevadm monitor` (évènements des disques) déclenche un
 * `lsblk -J` ; un conteneur crypto_LUKS sans enfant = verrouillé.
 * Déverrouillage : `udisksctl unlock --key-file /dev/stdin` — la phrase de
 * passe passe par l'entrée standard, jamais dans la ligne de commande
 * (lisible par tous dans /proc) ni dans un fichier — puis `udisksctl mount`
 * du volume déchiffré (monté sur /run/media/$USER/<étiquette>).
 *
 * Mémoriser la phrase de passe (choix dans la carte) :
 *   once    : rien n'est gardé (et un éventuel souvenir est effacé) ;
 *   session : trousseau GNOME, collection « session » (mémoire vive seulement),
 *             liée à l'instance Hyprland : oubliée à la fermeture de session ;
 *   always  : trousseau de connexion GNOME (chiffré, ouvert à la connexion).
 * Clé mémorisée : déverrouillée et montée toute seule au branchement (une
 * seule tentative par branchement : un verrouillage à la main via Thunar
 * n'est pas défait). La phrase ne passe que par des tubes, jamais en argument.
 *
 * YubiKey : si la phrase de la clé est dans le coffre de « deverrouiller » (deverrouiller ajouter-usb), le branchement
 * demande le PIN dans l'île puis un toucher ; « Plus tard » / échec / pas de YubiKey = carte de phrase de passe (secours).
 */
Singleton {
    id: root

    /** Conteneur verrouillé détecté : chemin (/dev/sda1), étiquette, taille. */
    property string device: ""
    property string label: ""
    property string size: ""
    readonly property bool locked: device.length > 0
    property bool busy: false
    property string error: ""
    /** Carte demandée : clic sur « Verrouillée » dans Sauvegarde USB, sauvegarde lancée clé verrouillée, ou BRANCHEMENT d'une clé
     *  chiffrée dont la phrase n'est pas mémorisée (ouverture seule, comme la demande de mot de passe). Jamais au démarrage de l'île :
     *  une clé déjà branchée à ce moment-là ne déclenche rien. */
    property bool requested: false
    readonly property bool prompt: locked && requested
    property string pendingPw: ""
    /** UUID LUKS de la clé (verrouillée ou non) ; "" si débranchée. */
    property string uuid: ""
    /** Phrase de passe mémorisée pour cette clé : "once" | "session" | "always". */
    property string remember: "once"
    /** Faux jusqu'à la fin du premier relevé (une clé déjà branchée au démarrage de l'île n'ouvre pas la carte). */
    property bool initialDone: false
    /** Clé apparue depuis le démarrage (vrai tant qu'elle est branchée) : sa carte peut s'ouvrir au branchement. */
    property bool freshPlug: false
    /** UUID des clés déjà branchées au démarrage de l'île (ou vues avant) : elles n'ouvrent pas la carte d'elles-mêmes. Une clé retirée en sort. */
    property var known: ({})
    /** Clés déjà tentées automatiquement depuis leur branchement. */
    property var autoTried: ({})
    readonly property string sig: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "nosig"
    readonly property string sessionColl: "/org/freedesktop/secrets/collection/session"

    /** Coffre YubiKey (yubi-unlock.py) : UUID des clés USB dont la phrase y est (lisible sans la clé : aucun secret). */
    FileView {
        id: coffreFile
        path: Quickshell.env("HOME") + "/.local/share/yubi-unlock/coffre.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property var yubiUuids: {
        try {
            var c = JSON.parse(coffreFile.text());
            return c.teste && c.usb ? c.usb : [];
        } catch (e) { return []; }
    }
    function yubiHas(u) { return !!u && root.yubiUuids.indexOf(u) >= 0; }
    readonly property string yubiScript: Quickshell.env("HOME") + "/.config/Scripts/system/verrouillage/yubi-unlock.py"
    property bool yubiBusy: false
    property var yubiNode: ({ path: "", uuid: "", label: "" })

    /** Déverrouillage par YubiKey (PIN dans l'île + toucher) ; en cas d'échec la carte de phrase de passe prend le relais. */
    function tryYubi(node) {
        if (root.yubiBusy || !node || !node.path) return;
        root.yubiNode = node;
        root.yubiBusy = true;
        yubiWatch.restart();
        yubiProc.command = [root.yubiScript, "usb", node.path, node.uuid];
        yubiProc.running = true;
    }
    Process {
        id: yubiProc
        stdout: StdioCollector { id: yubiOut }
        onExited: function (code) {
            yubiWatch.stop();
            root.yubiBusy = false;
            if (code === 0) {
                var where = root.mountOf(yubiOut.text);
                root.requested = false;
                Quickshell.execDetached(["notify-send", "-a", "Clé USB", "-i", "drive-removable-media-symbolic",
                    "Clé USB déverrouillée", (root.yubiNode.label || "Clé chiffrée") + " · YubiKey" + (where ? " · " + where : "")]);
            } else if (root.locked) {
                root.requested = true;
            }
            root.refresh();
            root.checkRemember();
        }
    }
    Timer {
        id: yubiWatch
        interval: 150000
        onTriggered: { yubiProc.running = false; root.yubiBusy = false; if (root.locked) root.requested = true; root.refresh(); }
    }

    /** Oublie la phrase de passe mémorisée (les deux trousseaux). */
    function forget() {
        if (!root.uuid.length) return;
        forgetProc.command = ["sh", "-c", "secret-tool clear usb-luks \"$1\" mode always; secret-tool clear usb-luks \"$1\" mode session; :", "sh", root.uuid];
        forgetProc.running = true;
    }
    Process { id: forgetProc; onExited: root.checkRemember() }

    function checkRemember() {
        if (!root.uuid.length) { root.remember = "once"; return; }
        rememberProc.command = ["sh", "-c",
            "if secret-tool lookup usb-luks \"$1\" mode always >/dev/null 2>&1; then echo always; "
            + "elif secret-tool lookup usb-luks \"$1\" mode session hypr \"$2\" >/dev/null 2>&1; then echo session; else echo once; fi",
            "sh", root.uuid, root.sig];
        rememberProc.running = true;
    }
    Process {
        id: rememberProc
        stdout: StdioCollector { onStreamFinished: root.remember = this.text.trim() || "once" }
    }

    /** Script de déverrouillage / montage (testé à part) : la phrase ne passe jamais en argument. Sortie « OK <point de montage> » ou « ERR <code> <message> ». */
    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/sauvegarde/usb-unlock.sh"
    function mountOf(out) { var m = (out || "").match(/^OK (.+)$/m); return m ? m[1] : ""; }
    function errOf(out) { var m = (out || "").match(/^ERR (\S+) (.*)$/m); return m ? { code: m[1], msg: m[2] } : null; }

    /** Clé en cours de déverrouillage automatique (peut différer de `device` quand deux clés chiffrées sont branchées). */
    property var autoNode: ({ path: "", uuid: "", label: "", fresh: false })

    /** Clé mémorisée : déverrouillage + montage sans rien demander. `node` = nœud lsblk de la clé visée. */
    function autoUnlock(node) {
        root.autoNode = { path: node.path, uuid: node.uuid || "", label: node.label || "", fresh: !root.known[node.uuid] };
        autoProc.command = [root.script, node.path, "--auto", "--uuid", node.uuid, "--sig", root.sig];
        root.busy = true;
        watchdog.restart();
        autoProc.running = true;
    }
    Process {
        id: autoProc
        stdout: StdioCollector { id: autoOut }
        onExited: function (code) {
            root.busy = false;
            watchdog.stop();
            if (code === 0) {
                var where = root.mountOf(autoOut.text);
                root.requested = false;
                Quickshell.execDetached(["notify-send", "-a", "Clé USB", "-i", "drive-removable-media-symbolic",
                    "Clé USB déverrouillée", (root.autoNode.label || "Clé chiffrée") + " · phrase mémorisée" + (where ? " · " + where : "")]);
            } else if (code === 4) {
                Quickshell.execDetached(["notify-send", "-a", "Clé USB", "-i", "dialog-warning-symbolic",
                    "Phrase mémorisée refusée", "Elle a été oubliée : déverrouille la clé à la main."]);
            } else if (code === 3) {
                // Aucune phrase mémorisée : clé tout juste branchée → on demande le mot de passe (carte de l'île).
                if (root.autoNode.fresh && root.locked) {
                    if (root.yubiHas(root.autoNode.uuid)) root.tryYubi(root.autoNode);
                    else root.requested = true;
                }
            } else {
                // Autre échec (montage, polkit, clé occupée…) : dit pourquoi au lieu de se taire ; la phrase mémorisée est gardée.
                var e = root.errOf(autoOut.text);
                Quickshell.execDetached(["notify-send", "-a", "Clé USB", "-i", "dialog-warning-symbolic",
                    "Déverrouillage automatique impossible", (e ? e.msg : "Erreur inconnue") + " — la phrase mémorisée est conservée."]);
            }
            root.refresh();
            root.checkRemember();
        }
    }

    /** Garde-fou : une clé qui ne répond plus ne doit pas laisser la carte « occupée » indéfiniment. */
    Timer {
        id: watchdog
        interval: 90000
        onTriggered: {
            if (!root.busy) return;
            unlockProc.running = false;
            autoProc.running = false;
            root.busy = false;
            root.pendingPw = "";
            root.error = "La clé ne répond pas (délai dépassé). Débranche-la puis rebranche-la.";
            root.refresh();
        }
    }

    function refresh() { if (!scan.running) scan.running = true; }
    function dismiss() { root.requested = false; root.error = ""; }
    /** Ouvre la carte de déverrouillage (page Sauvegarde USB). */
    function ask() {
        if (root.locked && !root.yubiBusy && root.yubiHas(root.uuid)) {
            root.tryYubi({ path: root.device, uuid: root.uuid, label: root.label });
            return;
        }
        root.requested = true;
        root.refresh();
    }

    /** mode : "once" | "session" | "always" (voir en tête). */
    function unlock(pw, mode) {
        if (!root.locked || root.busy || !pw.length) return;
        root.busy = true;
        root.error = "";
        root.pendingPw = pw;
        unlockProc.command = [root.script, root.device, "--remember", mode || "once", "--uuid", root.uuid, "--sig", root.sig,
                              "--label", root.label, "--coll", root.sessionColl];
        watchdog.restart();
        unlockProc.running = true;
    }

    /** Tous les nœuds de l'arbre lsblk, à plat (la liste est plate ou imbriquée selon la version d'util-linux et les colonnes demandées). */
    function flatten(nodes, out) {
        for (var i = 0; i < (nodes || []).length; i++) {
            out.push(nodes[i]);
            root.flatten(nodes[i].children, out);
        }
        return out;
    }
    /** Tous les conteneurs verrouillés (plusieurs clés chiffrées peuvent être branchées en même temps : SanDisk + Kingston).
     *  Verrouillé = crypto_LUKS sans volume déchiffré dessous. « Dessous » se lit par PKNAME (parent) et par `children`, pour ne
     *  pas dépendre de la forme de la liste : avec util-linux 2.42, sans colonne NAME la liste est PLATE et une clé déverrouillée
     *  paraissait verrouillée (l'île la redéverrouillait en boucle ou affichait une erreur). */
    function findAllLocked(nodes) {
        var out = [];
        var all = root.flatten(nodes, []);
        var parents = {};
        for (var i = 0; i < all.length; i++)
            if (all[i].pkname) parents[all[i].pkname] = true;
        for (var j = 0; j < all.length; j++) {
            var n = all[j];
            if (n.fstype !== "crypto_LUKS") continue;
            var base = String(n.path || "").split("/").pop();
            if (parents[base]) continue;
            if (n.children && n.children.length) continue;
            out.push(n);
        }
        return out;
    }

    function collectLuks(nodes, out) {
        for (var i = 0; i < (nodes || []).length; i++) {
            if (nodes[i].fstype === "crypto_LUKS" && nodes[i].uuid) out.push(nodes[i].uuid);
            root.collectLuks(nodes[i].children, out);
        }
    }

    Process {
        id: scan
        command: ["lsblk", "-J", "-o", "NAME,PATH,PKNAME,FSTYPE,LABEL,SIZE,TRAN,TYPE,UUID"]
        stdout: StdioCollector {
            onStreamFinished: {
                var n = null, all = [], locked = [];
                try {
                    var tree = JSON.parse(text).blockdevices;
                    locked = root.findAllLocked(tree);
                    root.collectLuks(tree, all);
                } catch (e) {}
                // Clés connues : toutes celles du premier relevé, puis seulement celles encore branchées (un rebranchement redevient « neuf »).
                var kn = {};
                for (var q = 0; q < all.length; q++)
                    if (!root.initialDone || root.known[all[q]]) kn[all[q]] = true;
                root.known = kn;
                // Clé de la carte : la première clé NEUVE verrouillée, sinon la première verrouillée.
                for (var f = 0; f < locked.length; f++)
                    if (!kn[locked[f].uuid]) { n = locked[f]; break; }
                if (!n && locked.length) n = locked[0];
                // Clé retirée : nouvelle tentative auto au prochain branchement.
                var tried = {};
                for (var k in root.autoTried) if (all.indexOf(k) >= 0) tried[k] = true;
                var u = n ? (n.uuid || "") : (all.length ? all[0] : "");
                if (u !== root.uuid) { root.uuid = u; root.checkRemember(); }
                var dev = n ? n.path : "";
                // Nouvelle clé verrouillée apparue après le démarrage de l'île → la carte pourra s'ouvrir (voir autoProc).
                root.freshPlug = n !== null && !kn[n.uuid];
                if (dev !== root.device) {
                    // Clé retirée ou déverrouillée : plus rien à demander.
                    if (dev === "") root.requested = false;
                    root.error = "";
                }
                root.device = dev;
                root.label = n ? (n.label || "") : "";
                root.size = n ? (n.size || "") : "";
                // Branchée verrouillée, pas encore tentée : phrase mémorisée ? (une clé à la fois, la suivante au relevé d'après)
                var next = null;
                for (var t = 0; t < locked.length && !next; t++)
                    if (locked[t].uuid && !tried[locked[t].uuid]) next = locked[t];
                if (next && !root.busy) {
                    tried[next.uuid] = true;
                    root.autoTried = tried;
                    root.autoUnlock(next);
                } else {
                    root.autoTried = tried;
                }
                root.initialDone = true;
            }
        }
    }

    Process {
        id: unlockProc
        stdinEnabled: true
        stdout: StdioCollector { id: unlockOut }
        stderr: StdioCollector { id: unlockErr }
        onStarted: {
            write(root.pendingPw + "\n");
            root.pendingPw = "";
            // La phrase part avec un retour à la ligne : le script lit une ligne, plus besoin de fermer l'entrée (qui pouvait la tronquer).
        }
        onExited: function (code) {
            root.busy = false;
            watchdog.stop();
            stdinEnabled = true;
            root.checkRemember();
            if (code === 0) {
                root.requested = false;
                var where = root.mountOf(unlockOut.text);
                Quickshell.execDetached(["notify-send", "-a", "Clé USB", "-i", "drive-removable-media-symbolic",
                    "Clé USB déverrouillée", (root.label || "Clé chiffrée") + (where ? " · " + where : "")]);
                root.refresh();
            } else {
                var e = root.errOf(unlockOut.text);
                root.error = e ? e.msg : ((unlockErr.text.split("\n").filter(function (l) { return l.trim().length; }).pop()) || "Échec du déverrouillage");
                root.refresh();
            }
        }
    }

    /** Évènements disques (branchement, retrait, déverrouillage) → nouvel état. */
    Process {
        id: monitor
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
        stdout: SplitParser { onRead: function () { debounce.restart(); } }
        onExited: monitorRestart.start()
    }
    Timer { id: monitorRestart; interval: 5000; onTriggered: monitor.running = true }
    Timer { id: debounce; interval: 700; onTriggered: root.refresh() }

    Component.onCompleted: refresh()
}
