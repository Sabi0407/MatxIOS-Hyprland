pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Demandes du trousseau GNOME (gnome-keyring → gcr) affichées dans l'île à la place de la fenêtre GTK.
 * Le relais est ~/.local/bin/qs-keyring-prompter (service D-Bus org.gnome.keyring.SystemPrompter) : il écrit la
 * demande dans $XDG_RUNTIME_DIR/qs-keyring/req-<id>.json puis appelle l'IPC `keyringPrompt <id>` ; la réponse
 * revient dans rep-<id> (« ok » / « cancel », 0/1 pour la case à cocher, puis le mot de passe).
 * Si l'île ne tourne pas ou plante, le relais ouvre une fenêtre zenity (voir qs-keyring-prompter.c).
 */
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-keyring"

    property string id: ""
    property bool active: false
    property string kind: "password"
    property string title: ""
    property string message: ""
    property string description: ""
    property string warning: ""
    property string choiceLabel: ""
    property bool choiceChosen: false
    property string continueLabel: ""
    property string cancelLabel: ""
    property bool passwordNew: false
    /** Demande Samba : Échap ne la ferme pas et le clavier n'est pas verrouillé sur la carte (on va chercher le mot de passe dans Proton Pass, puis on revient coller). Seul « Plus tard » l'annule. */
    readonly property bool samba: root.id.indexOf("samba-") === 0
    /** Demandes qui ne prennent pas le clavier de force (Samba, phrase de passe SSH) : on doit pouvoir aller chercher le mot de passe dans Proton Pass pendant que la carte reste ouverte. */
    readonly property bool passive: root.samba || root.id.indexOf("sshk-") === 0
    property string mon: ""
    /** Texte d'erreur éventuel (mot de passe refusé : le trousseau redemande). */
    property string error: ""

    function open(rid) {
        if (!rid || rid.length === 0) return;
        root.id = rid;
        reader.command = ["cat", root.dir + "/req-" + rid + ".json"];
        reader.running = true;
    }

    function close() {
        root.active = false;
        root.id = "";
    }

    /** Demande abandonnée par son émetteur (délai dépassé : le fichier req-<id>.json a disparu) : la carte se ferme
     *  d'elle-même au lieu de rester affichée devant personne (la réponse saisie ne serait lue par personne). */
    Timer {
        interval: 2000
        running: root.active && root.id.length > 0
        repeat: true
        onTriggered: { gone.command = ["test", "-f", root.dir + "/req-" + root.id + ".json"]; gone.running = true; }
    }
    Process {
        id: gone
        onExited: function(code) { if (code !== 0 && root.active) root.close(); }
    }

    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    root.kind = d.kind || "password";
                    root.title = d.title || "";
                    root.message = d.message || "";
                    root.description = d.description || "";
                    root.warning = d.warning || "";
                    root.choiceLabel = d.choiceLabel || "";
                    root.choiceChosen = !!d.choiceChosen;
                    root.continueLabel = d.continueLabel || "";
                    root.cancelLabel = d.cancelLabel || "";
                    root.passwordNew = !!d.passwordNew;
                    root.id = d.id || root.id;
                    root.active = true;
                } catch (e) {
                    console.warn("Keyring: demande illisible: " + e);
                    root.reply(false, "", false);
                }
            }
        }
    }

    /** Envoie la réponse (écrite en deux temps : jamais de réponse à moitié lue par le relais). */
    function reply(ok, pw, choice) {
        if (root.id.length === 0) return;
        writer.command = ["sh", "-c", "umask 077; mkdir -p \"$1\"; cat > \"$1/rep-$2.tmp\" && mv \"$1/rep-$2.tmp\" \"$1/rep-$2\"", "sh", root.dir, root.id];
        writer.payload = (ok ? "ok" : "cancel") + "\n" + (choice ? "1" : "0") + "\n" + (pw || "");
        writer.running = true;
        root.active = false;
    }
    // Une seule réponse par demande : une seconde, partie avant la fin de l'écriture, viderait la première.
    function submit(pw, choice) { if (root.active) root.reply(true, pw, choice); }
    function confirm(yes, choice) { if (root.active) root.reply(yes, "", choice); }
    function cancel() { if (root.active) root.reply(false, "", false); }

    Process {
        id: writer
        stdinEnabled: true
        property string payload: ""
        onStarted: { write(payload); payload = ""; stdinEnabled = false; }
        onExited: stdinEnabled = true
    }
}
