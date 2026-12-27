pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell
import QtQuick.Layouts
import QtQuick.Controls
import "../Singletons"

/**
 * Contenu de la fenêtre Réglages (shell.qml), inspiré d'impasto
 * (andreumassanet/impasto), aux couleurs et composants de l'île.
 *
 *  - Barre latérale : Accueil, puis les pages rangées en six groupes, avec
 *    une recherche (Ctrl+F) ; ↑/↓ depuis la recherche change de page.
 *  - Page : titre et phrase, onglets réunis
 *    dans une capsule, puis le contenu dans une colonne centrée de largeur
 *    fixe pour rester lisible quelle que soit la taille de la fenêtre.
 *
 * Ajouter une page : une entrée dans `sections` et un Component en bas. Une
 * page peut déclarer `signal navigate(string id)` pour envoyer vers une autre.
 */
Item {
    id: root

    signal closeRequested()

    readonly property real contentW: 720

    NumberAnimation on opacity { running: true; from: 0; to: 1; duration: Motion.ms(240); easing.type: Easing.OutCubic }

    /** Fenêtre étroite : la barre latérale se réduit aux icônes (la recherche ou Ctrl+F la rouvre). */
    readonly property bool narrow: root.width < 880
    property bool navOpen: false
    /** Hamburger de l'en-tête : réduit le menu latéral à la colonne d'icônes, même en fenêtre large ; un second clic le rouvre. */
    property bool navCollapsed: false
    readonly property bool slim: root.navCollapsed || (root.narrow && !root.navOpen)
    onNarrowChanged: if (!root.narrow) root.navOpen = false
    property string navTipText: ""
    property real navTipY: 0
    function openSearch() {
        root.navCollapsed = false;
        root.navOpen = true;
        Qt.callLater(function () { search.forceActiveFocus(); });
    }

    /** Carte de profil : nom de la session, distribution (os-release) et photo (copie stable avatar.jpg). */
    readonly property string userName: Quickshell.env("USER") || "utilisateur"
    property string osName: ""
    /** Photo de profil : relue (suffixe `#n`) après chaque changement ; `avatarBusy` pendant la conversion. */
    property int avatarRev: 0
    property bool avatarBusy: false
    /** Sélecteur de fichiers système : seulement pour une image hors des dossiers du sélecteur intégré (« Parcourir… »). */
    Process {
        id: avatarPicker
        command: ["zenity", "--file-selection", "--title=Choisir ta photo de profil",
                  "--file-filter=Images | *.png *.jpg *.jpeg *.webp *.gif *.bmp *.avif"]
        stdout: StdioCollector {
            onStreamFinished: {
                var f = this.text.trim();
                if (f.length > 0) root.useAvatar(f);
            }
        }
    }
    /** Sélecteur intégré (AvatarPicker) : ouvert par un clic sur la photo de la barre latérale ou par Verrouillage › Changer la photo. */
    property bool pickerOpen: false
    /** Applique une photo : recadrage carré centré (le cercle est dessiné à l'affichage), copie à demeure hors des dossiers de
     *  l'utilisateur, puis régénération de l'avatar de l'écran de verrouillage (mêmes fichiers, même cercle). */
    function useAvatar(f) {
        if (root.avatarBusy || f.length === 0) return;
        root.avatarBusy = true;
        avatarApply.command = ["sh", "-c",
            "mkdir -p \"$HOME/.local/share/dynamique-island\" && "
            + "magick \"$1[0]\" -auto-orient -thumbnail 512x512^ -gravity center -extent 512x512 -background '#101010' -flatten -quality 92 "
            + "\"$HOME/.local/share/dynamique-island/avatar.jpg.new\" && "
            + "mv -f \"$HOME/.local/share/dynamique-island/avatar.jpg.new\" \"$HOME/.local/share/dynamique-island/avatar.jpg\" && "
            + "{ \"$HOME/.config/Scripts/system/verrouillage/lock-avatar.sh\" --force >/dev/null 2>&1 || true; }",
            "_", f];
        avatarApply.running = true;
    }
    Process {
        id: avatarApply
        onExited: function (code) {
            root.avatarBusy = false;
            if (code === 0) { root.avatarRev++; root.pickerOpen = false; }
            else Quickshell.execDetached(["notify-send", "-a", "Réglages", "Photo de profil", "Impossible d'utiliser cette image."]);
        }
    }
    /** Copie à demeure de la photo (hors des dossiers Images / Téléchargements) : déplacer l'original ne casse ni cette carte ni l'écran de verrouillage. */
    readonly property string avatarPath: Quickshell.env("HOME") + "/.local/share/dynamique-island/avatar.jpg"
    FileView {
        path: "/etc/os-release"
        onLoaded: {
            var m = text().match(/^PRETTY_NAME="?([^"\n]+)"?/m);
            root.osName = m ? m[1] : "";
        }
    }

    /** Quatre catégories, bâties pareil : pages simples d'abord, puis une ligne « Avancé » qui déplie les pages rares de la catégorie. */
    readonly property var categories: [
        { id: "style", label: "Style" },
        { id: "ile", label: "Dynamic Island" },
        { id: "appareil", label: "Appareil" },
        { id: "systeme", label: "Système" },
        { id: "apropos", label: "À propos" }
    ]

    readonly property var sections: [
        { id: "apparence", block: "Personnalisation", category: "style", icon: "palette", label: "Apparence",
          blurb: "Style, couleurs et fond d'écran.",
          tabs: [{ id: "theme", label: "Thème" }, { id: "fond", label: "Fond d'écran" }, { id: "curseur", label: "Curseur" }, { id: "verre", label: "Verre liquide", glass: true }],
          keywords: "fond écran wallpaper rotation automatique aléatoire theme thème couleur palette matugen pywal clair sombre dynamique manuel teinte accent style material glass verre ile île forme version pilule hub épuré complet barre barre fine heure secondes échelle opacité marge masquage mémoire animations vitesse espaces de travail fenêtres masquées repos téléchargements bulle couleurs débit dock du bas boutons du dock ordre presse-papier capture ne pas déranger terminal mode cours homelab afficher masquer déplacer",
          page: apparenceMultiPage },

        { id: "ile", block: "Personnalisation", category: "ile", icon: "island", label: "Dynamic Island",
          blurb: "L'île, le dock du bas, le centre de contrôle et la météo.",
          tabs: [{ id: "ile", label: "Île" }, { id: "dock", label: "Dock" }, { id: "controle", label: "Centre de contrôle" }, { id: "activite", label: "Activité dans l'île" }, { id: "espaces", label: "Espaces de travail" }, { id: "meteo", label: "Météo" }],
          keywords: "île ile dynamic island pilule forme version complet bubble barre heure survol dock du bas barre boutons ordre ordonner déplacer afficher masquer survol bord raccourci délai fermeture plein écran lanceur lanceurs personnalisés application commande icône presse-papier capture ne pas déranger terminal nuit alimentation volume luminosité arch homelab cours centre de contrôle carte wifi tuiles curseurs calendrier météo meteo ville pluie neige orage averse intensité mm vent humidité température ressenti prévisions heures unités fahrenheit celsius icône animée",
          page: ileMultiPage },

        { id: "notifications", block: "Personnalisation", category: "ile", icon: "bell", label: "Notifications",
          blurb: "Durée d'affichage, tri, Ne pas déranger et applications.",
          tabs: [{ id: "general", label: "Notifications" }, { id: "tri", label: "Tri automatique" }, { id: "applis", label: "Applications" }],
          keywords: "notifications historique recherche toast durée ne pas déranger dnd npd programmer heure nuit urgentes critiques muet sourdine applis messages contenu masquer",
          page: notificationsMultiPage },

        { id: "fenetres", block: "Personnalisation", category: "style", icon: "windows", label: "Fenêtres",
          blurb: "Forme, transparence, animations, disposition, comportement et bureaux.",
          tabs: [{ id: "forme", label: "Forme et disposition" }, { id: "transparence", label: "Transparence", glass: true }, { id: "comportement", label: "Comportement" }, { id: "bureaux", label: "Bureaux et règles" }, { id: "scratchpad", label: "Applis cachées" }],
          keywords: "scratchpad special spotify signal telegram proton pass localsend qbittorrent préchargement non lu badge disposition dwindle master pile principale découpage split swallow avalé terminal bureaux bureau précédent appli règle routage discord teams fenêtres fenetres hyprland gaps espace marge bordure arrondi coins rounding flou blur opacité transparence verre vivacité contraste grain animations vitesse transition bureau workspace ouverture ombre lueur glow shadow aimantation snap smart gaps focus plein écran curseur souris groupes onglets groupbar filtre écran shader gris sépia flottante flottantes",
          page: fenetresMultiPage },

        { id: "reseau", block: "Appareil", category: "appareil", icon: "wifi", label: "Réseau",
          blurb: "Wi-Fi et VPN.",
          tabs: [{ id: "wifi", label: "Wi-Fi" }],
          keywords: "réseau reseau wifi wi-fi internet vpn protonvpn proton pays serveur charge home vpn wireguard débit confiance inconnu kill switch netshield qr code mot de passe partager bande 5 ghz priorité reconnexion oublier déconnecter",
          page: reseauPage },

        { id: "son", block: "Appareil", category: "appareil", icon: "speaker", label: "Son",
          blurb: "Sorties et volume, micro, réduction de bruit, son par appli.",
          tabs: [{ id: "son", label: "Son" }, { id: "audioapps", label: "Micro et applis" }, { id: "test", label: "Tester le micro" }],
          keywords: "son audio volume sortie haut-parleurs casque hdmi écran externe micro microphone entrée bruit rnnoise test coupé muet couper activer désactiver applis application brave signal telegram écoute sons par appli volume par appli maximum 150 notification chargeur capture",
          page: sonMultiPage },

        { id: "ecrans", block: "Appareil", category: "appareil", icon: "monitor", label: "Écrans",
          blurb: "Écrans branchés, filtre de nuit, écran externe, capot et animations.",
          tabs: [{ id: "ecrans", label: "Écrans" }, { id: "externe", label: "Écran externe et présentation" }, { id: "capot", label: "Capot" }, { id: "animations", label: "Animations" }],
          keywords: "écran ecran moniteur hdmi étendu externe portable capot fermeture ouverture filtre nuit hyprsunset température luminosité présentation bureau écran externe île échelle taille marge zoom dézoom animation transition",
          page: ecransMultiPage },

        { id: "energie", block: "Appareil", category: "appareil", icon: "battery", label: "Énergie",
          blurb: "Profil d'énergie, batterie et veille.",
          tabs: [{ id: "profil", label: "Profil" }],
          keywords: "énergie energie batterie profil économie performance charge limite santé empêcher veille",
          page: energiePage },

        { id: "applications", block: "Système", category: "systeme", icon: "grid", label: "Applications et raccourcis",
          blurb: "Applis par défaut et au démarrage, raccourcis et multi-appuis, clavier.",
          tabs: [{ id: "defaut", label: "Par défaut" }, { id: "demarrage", label: "Démarrage" }, { id: "liste", label: "Raccourcis" }, { id: "clavier", label: "Clavier" }],
          keywords: "aide raccourcis clavier touches super lanceur notifications terminal fichiers verrouiller scratchpad groupe multi appuis double appui triple bouton power alimentation brave tor firefox raccourcis clavier touches keybinding keybindings bind super modifier changer hyprland applications applis démarrage autostart lancement session ouvrir avec par défaut navigateur lecteur vidéo pdf images terminal archives mimeapps xdg",
          page: applicationsMultiPage },

        { id: "verrouillage", block: "Système", category: "systeme", icon: "lock", label: "Verrouillage et vie privée",
          blurb: "Aperçu et réglages de l'écran verrouillé, inactivité, caméra, YubiKey.",
          tabs: [{ id: "ecran", label: "Écran verrouillé" }, { id: "confidentialite", label: "Confidentialité" }],
          keywords: "confidentialité vie privée caméra webcam yubikey clé ssh verrouillage aperçu fond flou luminosité horloge heure date champ mot de passe avatar image photo écran verrouillé hypridle inactivité veille verrouiller suspension automatique écran éteint clavier rétroéclairage délai",
          page: verrouillageMultiPage },

        { id: "maintenance", block: "Système", category: "systeme", icon: "refresh", label: "Maintenance",
          blurb: "Mises à jour du PC, homelab, sauvegardes, nettoyage et outils.",
          tabs: [{ id: "maj", label: "Mises à jour" }, { id: "homelab", label: "Homelab" }, { id: "sauvegardes", label: "Sauvegardes" }, { id: "nettoyage", label: "Nettoyage" }, { id: "outils", label: "Outils" }],
          keywords: "homelab serveurs proxmox samba jellyfin caddy wireguard uptime kuma gotify santé injoignable apt outils enregistreur enregistrement écran vidéo qualité fps micro presse-papiers cliphist capture système mise à jour maj pacman aur flatpak nettoyage nettoyer place disque cache spotify brave firefox telegram obsidian plantage miniatures corbeille téléchargements paquets orphelins journaux sauvegarde backup saveusb saveobs usb clé chiffrée sandisk obsidian vault coffre automatique fréquence saveconfig github git dotfiles dépôt synchroniser publier",
          page: maintenanceMultiPage },

        { id: "apropos", block: "Système", category: "systeme", icon: "info", label: "À propos",
          blurb: "Informations sur cette machine : modèle, système, processeur, mémoire, disque et versions.",
          tabs: [],
          keywords: "à propos a propos informations infos cette machine pc ordinateur version noyau kernel modèle processeur cpu mémoire ram disque distribution arch linux quickshell hyprland île nom de la machine hostname uptime allumé depuis paquets",
          page: aproposPage }
    ]

    property string section: "apparence"
    /** Page réellement affichée : suit `current`, mais après la sortie en fondu de l'ancienne (aspect épuré). */
    property var shownPage: null
    Component.onCompleted: root.shownPage = root.current.page
    onCurrentChanged: {
        if (!pageLoader.item) { root.shownPage = root.current.page; return; }
        if (root.current.page === root.shownPage) return;
        swap.restart();
    }
    onSectionChanged: {
        // Ancien identifiant (page fusionnée) ou « page/onglet » reçu à la création : on passe par go() pour le résoudre.
        if (section.indexOf("/") >= 0 || root.aliases[section] !== undefined) Qt.callLater(function () { root.go(root.section); });
        else {
            root.refreshReset();
            root.adv = false;
            advScan.restart();
        }
    }
    property var tabOf: ({})
    readonly property var current: root.sections.find(function (e) { return e.id === root.section; }) || root.sections[0]
    /** Onglets visibles : ceux réservés à Glass (« glass: true ») disparaissent en Material. */
    readonly property var currentTabs: root.current.tabs.filter(function (t) { return !(t.glass && Ui.material); })
    readonly property string tab: {
        var want = root.tabOf[root.section];
        if (want && root.currentTabs.some(function (t) { return t.id === want; })) return want;
        return root.currentTabs.length ? root.currentTabs[0].id : "";
    }

    /** Sous-pages façon GNOME (26/12/2026) : le premier onglet est la page principale ; les autres onglets, et la sous-page
     *  « Plus de réglages » (groupes rares de la page principale), s'ouvrent depuis des lignes « › » en bas de la page. */
    property bool adv: false
    readonly property string mainTab: root.currentTabs.length ? root.currentTabs[0].id : ""
    readonly property bool inSub: root.adv || root.tab !== root.mainTab
    readonly property string subTitle: root.adv ? "Plus de réglages"
        : ((root.currentTabs.find(function (t) { return t.id === root.tab; }) || {}).label || "")
    function showMain() { root.adv = false; root.show(root.mainTab); }
    function openAdv() { root.show(root.mainTab); root.adv = true; page.contentY = 0; }
    function back() { root.showMain(); }
    onAdvChanged: if (!swap.running) subSlide.restart()
    /** La page principale a-t-elle des groupes rares ? (ajoute la ligne « Plus de réglages › ») */
    property bool advAvailable: false
    function hasAdv(item) {
        if (!item) return false;
        if (item.adv === true && item.shown === true && item.rows !== undefined) return true;
        for (var i = 0; i < item.children.length; i++) if (root.hasAdv(item.children[i])) return true;
        return false;
    }
    Timer { id: advScan; interval: 150; onTriggered: root.advAvailable = root.hasAdv(pageLoader.item) }
    /** Lignes « › » de la page principale : les autres onglets, puis « Plus de réglages » s'il y a des groupes rares. */
    readonly property var subRows: {
        var r = root.currentTabs.slice(1).map(function (t) { return { kind: "tab", id: t.id, label: t.label }; });
        if (root.advAvailable) r.push({ kind: "adv", id: "", label: "Plus de réglages" });
        return r;
    }
    function openSub(r) { if (r.kind === "adv") root.openAdv(); else root.show(r.id); }
    Binding { target: Ui; property: "reglagesAdv"; value: root.adv ? "only" : (root.inSub ? "all" : "hide") }
    Shortcut { sequence: "Alt+Left"; enabled: root.inSub; onActivated: root.back() }

    /** Ouvre une page ; « page/onglet » ouvre directement un onglet. */
    /** Anciennes pages fusionnées : l'ancien identifiant mène au bon onglet de la nouvelle page. */
    readonly property var aliases: ({
        systeme: "maintenance/maj", nettoyage: "maintenance/nettoyage", sauvegarde: "maintenance/sauvegardes",
        scratchpad: "fenetres/scratchpad", confidentialite: "verrouillage/confidentialite",
        fond: "apparence/fond", dock: "ile/dock", centre: "ile/controle",
        raccourcis: "applications/liste",
        accueil: "apparence",
        controle: "ile/controle", meteo: "ile/meteo",
        ecrans: "ecrans/ecrans", bureau: "ecrans/externe", son: "son/son", audioapps: "son/audioapps",
        homelab: "maintenance/homelab", outils: "maintenance/outils",
        aide: "applications/liste", multi: "applications/liste"
    })
    /** Onglets fusionnés le 26/12/2026 : « page/ancien onglet » → onglet qui le contient maintenant (liens, recherche, IPC). */
    readonly property var tabAliases: ({
        "ecrans/presentation": "externe", "ecrans/nuit": "ecrans", "energie/batterie": "profil",
        "reseau/vpn": "wifi", "reseau/reseaux": "wifi",
        "maintenance/usb": "sauvegardes", "maintenance/github": "sauvegardes",
        "fenetres/animations": "forme", "applications/multi": "liste", "applications/aide": "liste",
        "fenetres/disposition": "forme", "verrouillage/inactivite": "ecran",
        "maintenance/enregistreur": "outils", "maintenance/presse": "outils",
        "ile/ville": "meteo", "ile/ilemeteo": "meteo", "ile/ile-meteo": "meteo"
    })
    function go(id) {
        if (id === "@photo") { root.pickerOpen = true; return; }
        var parts = String(id).split("/");
        if (parts[0] === "maintenance" && parts[1] === "machine") parts = ["apropos"];
        else if (parts[0] === "apparence" && (parts[1] === "ile" || parts[1] === "aspect" || parts[1] === "comportement")) parts = ["ile", "ile"];
        else if (parts[0] === "centre") parts = ["ile", parts[1] || "controle"];
        else if (root.aliases[parts[0]] !== undefined) {
            var al = root.aliases[parts[0]].split("/");
            parts = [al[0], parts.length > 1 ? parts[1] : al[1]];
        }
        // Notifications : page à part depuis le 26/12/2026 (avant : onglet de Dynamic Island).
        if (parts[0] === "ile" && parts[1] === "notifications") parts = ["notifications"];
        if (parts.length > 1 && root.tabAliases[parts[0] + "/" + parts[1]] !== undefined) parts[1] = root.tabAliases[parts[0] + "/" + parts[1]];
        if (!root.sections.some(function (e) { return e.id === parts[0]; })) return;
        root.section = parts[0];
        root.navOpen = false;
        if (parts.length > 1) root.show(parts[1]); else root.showMain();
        page.contentY = 0;
    }
    function show(t) {
        var k = Object.assign({}, root.tabOf);
        k[root.section] = t;
        root.tabOf = k;
        page.contentY = 0;
    }
    /** ↑/↓ : page précédente / suivante dans l'ordre affiché. */
    function step(d) {
        var ids = root.pagesShown().map(function (r) { return r.id; });
        var i = ids.indexOf(root.section);
        if (ids.length) root.go(ids[Math.max(0, Math.min(ids.length - 1, (i < 0 ? 0 : i + d)))]);
    }

    property string filter: ""

    // ── « Rétablir cette page » : réglages de l'île de la page (reglages-reset.py) ramenés à leurs valeurs d'origine ──
    property var resetKeys: ({})
    readonly property int resetCount: Object.keys(root.resetKeys).length
    property bool resetArmed: false
    Process {
        id: resetProbe
        command: ["python3", Quickshell.env("HOME") + "/.config/Scripts/system/ile/reglages-reset.py", root.section, root.tab]
        stdout: StdioCollector { onStreamFinished: { try { var o = JSON.parse(this.text); if (o.section === root.section && (o.tab || "") === root.tab) root.resetKeys = o.keys; } catch (e) { root.resetKeys = ({}); } } }
    }
    onTabChanged: { root.refreshReset(); root.adv = false; advScan.restart(); if (!swap.running) subSlide.restart(); }
    function refreshReset() { root.resetArmed = false; root.resetKeys = ({}); resetProbe.running = false; resetStart.restart(); }
    Timer { id: resetStart; interval: 60; onTriggered: resetProbe.running = true }
    Timer { id: resetDisarm; interval: 4000; onTriggered: root.resetArmed = false }
    function resetPage() {
        if (!root.resetArmed) { root.resetArmed = true; resetDisarm.restart(); return; }
        root.resetArmed = false;
        var k = root.resetKeys;
        for (var key in k) Flags[key] = k[key];
    }

    // ── Export / import de tous les réglages de l'île (flags.json, dans ~/Documents) : menu ⋮ de l'en-tête ──
    readonly property string ioScript: Quickshell.env("HOME") + "/.config/Scripts/system/ile/reglages-io.sh"
    property var exports: []
    /** Export dont l'import attend sa confirmation (second clic) ; vide sinon. */
    property string importArmed: ""
    Timer { id: importDisarm; interval: 4000; onTriggered: root.importArmed = "" }
    Process {
        id: ioList
        command: [root.ioScript, "list"]
        stdout: StdioCollector { onStreamFinished: root.exports = this.text.split("\n").filter(function (l) { return l.length > 0; }) }
    }
    Process {
        id: ioRun
        property string what: ""
        stdout: StdioCollector {
            onStreamFinished: {
                Quickshell.execDetached(["notify-send", "-a", "Réglages", "-i", "document-save-symbolic",
                    ioRun.what === "export" ? "Réglages exportés" : "Réglages importés", this.text.trim()]);
                ioList.running = true;
            }
        }
    }
    function exportFlags() { ioRun.what = "export"; ioRun.command = [root.ioScript, "export"]; ioRun.running = true; }
    function importFlags(f) {
        if (root.importArmed !== f) { root.importArmed = f; importDisarm.restart(); return false; }
        root.importArmed = "";
        ioRun.what = "import"; ioRun.command = [root.ioScript, "import", f]; ioRun.running = true;
        return true;
    }

    // ── Recherche par ligne : index généré par reglages-index.py ──
    function entryLabel(id) { var e = root.sections.find(function (x) { return x.id === id; }); return e ? e.label : id; }
    property var rowIndex: []
    Process {
        running: true
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/ile/reglages-index.py"]
        stdout: StdioCollector { onStreamFinished: { try { root.rowIndex = JSON.parse(this.text); } catch (e) {} } }
    }
    readonly property var rowHits: {
        var t = root.filter.trim().toLowerCase();
        if (t.length < 2) return [];
        return root.rowIndex.filter(function (r) { return (r.name + " " + r.sub + " " + r.group).toLowerCase().indexOf(t) >= 0; }).slice(0, 8);
    }
    property string pendingRow: ""
    function openRow(r) {
        root.pendingRow = r.name;
        root.locateTriedAdv = false;
        root.go(r.page + (r.tab ? "/" + r.tab : ""));
        locateTimer.restart();
    }
    function findRow(item, name) {
        if (!item) return null;
        if (item.name === name && item.flash !== undefined && item.visible && item.height > 0) return item;
        for (var i = 0; i < item.children.length; i++) {
            var r = root.findRow(item.children[i], name);
            if (r) return r;
        }
        return null;
    }
    property bool locateTriedAdv: false
    Timer {
        id: locateTimer
        interval: 350
        onTriggered: {
            var it = root.findRow(pageLoader.item, root.pendingRow);
            // Absente de la page principale : elle est sans doute dans un groupe rare (« Plus de réglages »).
            if (!it && !root.adv && !root.locateTriedAdv && root.advAvailable) { root.locateTriedAdv = true; root.openAdv(); locateTimer.restart(); return; }
            root.pendingRow = "";
            root.locateTriedAdv = false;
            if (!it) return;
            var y = it.mapToItem(page.contentItem, 0, 0).y;
            page.contentY = Math.max(0, Math.min(Math.max(0, page.contentHeight - page.height), y - 24));
            it.flash = true;
        }
    }
    /** Chevron « › » d'une ligne qui ouvre une sous-page : toute la ligne est cliquable (rowActivate, comme dans GNOME). */
    component NavChevron: GlyphIcon {
        id: nc
        signal go()
        width: 14
        height: 14
        name: "chevron-right"
        color: Theme.subtle
        stroke: 2
        function rowActivate() { nc.go(); }
    }

    /** Ligne du menu ⋮ de l'en-tête. */
    component MenuLine: Rectangle {
        id: ml
        property string label: ""
        property bool danger: false
        signal clicked()
        width: parent ? parent.width : 0
        height: 34
        radius: Ui.shape(10)
        color: ml.danger ? Qt.alpha(Theme.stateBad, mlArea.containsMouse ? 0.30 : 0.22) : (mlArea.containsMouse ? Ui.tonalHover : "transparent")
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: ml.label
            elide: Text.ElideRight
            color: ml.danger ? Theme.stateBad : Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 13
        }
        MouseArea { id: mlArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ml.clicked() }
    }

    function matches(e) {
        var t = root.filter.trim().toLowerCase();
        if (t === "") return true;
        return e.label.toLowerCase().indexOf(t) >= 0 || e.keywords.indexOf(t) >= 0
            || e.blurb.toLowerCase().indexOf(t) >= 0
            || e.tabs.map(function (x) { return x.label.toLowerCase(); }).join(" ").indexOf(t) >= 0;
    }
    readonly property bool searching: root.filter.trim() !== ""
    /** Lignes de la barre latérale (façon GNOME, 26/12/2026) : les pages à plat, un petit espace entre les blocs. */
    readonly property var sidebar: {
        var rows = [], last = "";
        root.sections.filter(function (e) { return root.matches(e); }).forEach(function (e) {
            if (last !== "" && e.block !== last) rows.push({ kind: "gap" });
            last = e.block;
            rows.push({ kind: "page", label: e.label, icon: e.icon, id: e.id });
        });
        return rows;
    }
    /** Pages réellement affichées dans la barre latérale (sans les espaces), dans l'ordre. */
    function pagesShown() { return root.sidebar.filter(function (r) { return r.kind === "page"; }); }

    Shortcut { sequence: "Ctrl+F"; onActivated: root.openSearch() }
    Shortcut { sequence: "Ctrl+K"; onActivated: { root.openSearch(); Qt.callLater(function () { search.selectAll(); }); } }

    Binding { target: Ui; property: "section"; value: root.section }
    Binding { target: Ui; property: "cat"; value: root.current.category }

    /** Mot cherché mis en valeur dans les libellés de la barre latérale. */
    function hilite(label) {
        var t = root.filter.trim();
        var i = t === "" ? -1 : label.toLowerCase().indexOf(t.toLowerCase());
        if (i < 0) return label;
        return label.substring(0, i) + "<b>" + label.substring(i, i + t.length) + "</b>" + label.substring(i + t.length);
    }

    // « Enregistré » discret après chaque changement de réglage.
    Connections {
        target: Flags
        function onSaved() { savedToast.flash(); }
    }
    Rectangle {
        id: savedToast
        z: 50
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        width: savedRow.implicitWidth + 24
        height: 28
        radius: Ui.shape(14)
        color: Theme.cream
        opacity: 0
        visible: opacity > 0.01
        function flash() { hideTimer.restart(); opacity = 1; }
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Timer { id: hideTimer; interval: 1400; onTriggered: savedToast.opacity = 0 }
        Row {
            id: savedRow
            anchors.centerIn: parent
            spacing: 6
            GlyphIcon { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; name: "check"; color: Theme.cardBot; stroke: 2.4 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Enregistré"; color: Theme.cardBot; font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold }
        }
    }

    // ── « Annuler » pendant 10 s après un changement important (style, affichage, écran, masquage automatique) ──
    readonly property var undoLabels: ({ uiStyle: "Style", mainDisplay: "Affichage de l'île", islandScreen: "Écran de l'île", autoHide: "Masquage automatique" })
    property var undoPrev: ({ uiStyle: Flags.uiStyle, mainDisplay: Flags.mainDisplay, islandScreen: Flags.islandScreen, autoHide: Flags.autoHide })
    property string undoKey: ""
    property var undoOld: null
    property bool undoBusy: false
    function noteChange(key, now) {
        if (root.undoBusy || root.undoPrev[key] === now) return;
        root.undoOld = root.undoPrev[key];
        root.undoKey = key;
        var p = Object.assign({}, root.undoPrev); p[key] = now; root.undoPrev = p;
        undoHide.restart();
    }
    function undo() {
        if (root.undoKey === "") return;
        root.undoBusy = true;
        var k = root.undoKey, v = root.undoOld;
        var p = Object.assign({}, root.undoPrev); p[k] = v; root.undoPrev = p;
        Flags[k] = v;
        root.undoKey = "";
        Qt.callLater(function () { root.undoBusy = false; });
    }
    Timer { id: undoHide; interval: 10000; onTriggered: root.undoKey = "" }
    Connections {
        target: Flags
        function onUiStyleChanged() { root.noteChange("uiStyle", Flags.uiStyle); }
        function onMainDisplayChanged() { root.noteChange("mainDisplay", Flags.mainDisplay); }
        function onIslandScreenChanged() { root.noteChange("islandScreen", Flags.islandScreen); }
        function onAutoHideChanged() { root.noteChange("autoHide", Flags.autoHide); }
    }
    Rectangle {
        id: undoToast
        z: 55
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 54
        width: undoRow.implicitWidth + 28
        height: 34
        radius: height / 2
        color: Theme.cream
        opacity: root.undoKey !== "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Row {
            id: undoRow
            anchors.centerIn: parent
            spacing: 12
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (root.undoLabels[root.undoKey] || "Réglage") + " modifié"
                color: Theme.cardBot
                font.family: Theme.fontUi
                font.pixelSize: 12
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Annuler"
                color: Theme.vermDeep
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Bold
                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: root.undo() }
            }
        }
    }

    Rectangle { anchors.fill: parent; color: Ui.setBg }

    /** Nom de la page survolée quand la barre est réduite aux icônes. */
    Rectangle {
        z: 300
        visible: root.slim && root.navTipText !== ""
        x: 12 + 56 + 6
        y: root.navTipY - height / 2
        width: tipText.implicitWidth + 20
        height: 26
        radius: height / 2
        color: Theme.cream
        Text {
            id: tipText
            anchors.centerIn: parent
            text: root.navTipText
            color: Theme.cardBot
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12

        // ── BARRE LATÉRALE ─────────────────────────────────────────────
        // Large (220) ou réduite aux icônes (56) quand la fenêtre est étroite ; la recherche ou Ctrl+F la rouvre.
        Rectangle {
            id: sideBar
            Layout.preferredWidth: root.slim ? 56 : 220
            Behavior on Layout.preferredWidth { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
            Layout.fillHeight: true
            radius: Ui.rGroup + 4
            color: Ui.material ? Ui.setCard : "transparent"
            gradient: Ui.material ? null : sideGlass
            border.width: Ui.material ? 0 : 1
            border.color: Ui.cardRim
            clip: true
            Gradient {
                id: sideGlass
                GradientStop { position: 0; color: Ui.card }
                GradientStop { position: 1; color: Ui.cardBotFill }
            }
            GlassRim { radius: parent.radius; strength: 0.8 }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.slim ? 6 : 10
                spacing: 10

                // Titre (comme pocket-dots) : disparaît quand la barre est réduite.
                Text {
                    visible: !root.slim
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.topMargin: 4
                    text: "Réglages"
                    color: Theme.bright
                    font.family: Theme.fontUi
                    font.pixelSize: 21
                    font.weight: Font.Bold
                }

                // Recherche (réduite : un bouton loupe qui rouvre la barre)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: Ui.material ? height / 2 : Ui.shape(10)
                    color: root.slim && searchBtn.containsMouse ? Theme.frameBg : Ui.field
                    border.width: 1
                    border.color: search.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"
                    Behavior on border.color { ColorAnimation { duration: Motion.fast } }

                    GlyphIcon {
                        id: searchIcon
                        x: root.slim ? (parent.width - width) / 2 : 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 13
                        name: "search"
                        color: Theme.subtle
                        stroke: 2
                    }
                    TextInput {
                        id: search
                        visible: !root.slim
                        anchors.left: searchIcon.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.cream
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        selectByMouse: true
                        selectionColor: Theme.vermLit
                        clip: true
                        focus: true
                        onTextEdited: root.filter = text
                        Keys.onEscapePressed: {
                            if (search.text !== "") { search.text = ""; root.filter = ""; return; }
                            if (root.navOpen) { root.navOpen = false; return; }
                            if (root.inSub) { root.back(); return; }
                            root.closeRequested();
                        }
                        Keys.onReturnPressed: { var p = root.pagesShown(); if (p.length) root.go(p[0].id); }
                        Keys.onUpPressed: root.step(-1)
                        Keys.onDownPressed: root.step(1)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: search.text === ""
                            text: "Chercher"
                            color: Theme.subtle
                            font: search.font
                        }
                    }
                    MouseArea {
                        id: searchBtn
                        enabled: root.slim
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openSearch()
                    }
                }

                ListView {
                    id: nav
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 1
                    model: root.sidebar
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: {
                        for (var i = 0; i < root.sidebar.length; i++)
                            if (root.sidebar[i].kind === "page" && root.sidebar[i].id === root.section) return i;
                        return -1;
                    }
                    highlightFollowsCurrentItem: false
                    highlight: hlEpure
                    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

                    /** Aspect épuré : la sélection glisse et s'étire (le bord qui mène part plus vite que celui qui suit), courbe Material. */
                    Component {
                        id: hlEpure
                        Item {
                            id: hl
                            width: nav.width
                            visible: nav.currentIndex >= 0
                            readonly property real tgtTop: nav.currentItem ? nav.currentItem.y : 0
                            readonly property real tgtBot: nav.currentItem ? nav.currentItem.y + nav.currentItem.height : 0
                            property real topEdge: 0
                            property real botEdge: 0
                            property bool goingDown: true
                            property bool ready: false
                            y: topEdge
                            height: Math.max(0, botEdge - topEdge)
                            onTgtTopChanged: { goingDown = tgtTop > topEdge; topEdge = tgtTop; }
                            onTgtBotChanged: botEdge = tgtBot
                            Component.onCompleted: { topEdge = tgtTop; botEdge = tgtBot; ready = true; }
                            Behavior on topEdge {
                                enabled: hl.ready
                                NumberAnimation { duration: Motion.ms(hl.goingDown ? 460 : 300); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                            }
                            Behavior on botEdge {
                                enabled: hl.ready
                                NumberAnimation { duration: Motion.ms(hl.goingDown ? 300 : 460); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: Ui.material ? height / 2 : 14
                                color: Ui.material ? Qt.alpha(Ui.accent, 0.20) : Qt.alpha(Ui.accent, 0.16)
                                border.width: Ui.material ? 0 : 1
                                border.color: Qt.rgba(1, 1, 1, 0.20)
                            }
                            Rectangle {
                                visible: !Ui.material
                                anchors.left: parent.left
                                anchors.leftMargin: 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: Math.min(18, parent.height - 14)
                                radius: 2
                                color: Ui.accent
                            }
                        }
                    }

                    delegate: Item {
                        id: entry
                        required property var modelData
                        readonly property string kind: modelData.kind
                        readonly property bool active: kind === "page" && modelData.id === root.section
                        width: ListView.view.width
                        height: kind === "gap" ? 10 : 30

                        // Espace entre deux blocs (réduit : un simple trait)
                        Rectangle {
                            visible: entry.kind === "gap" && root.slim
                            anchors.centerIn: parent
                            width: 20
                            height: 1
                            color: Ui.cardRim
                        }

                        // Page
                        Rectangle {
                            visible: entry.kind === "page"
                            anchors.fill: parent
                            radius: Ui.shape(10)
                            color: entry.active ? "transparent" : (entryArea.containsMouse ? Theme.frameBg : "transparent")
                            Behavior on color { ColorAnimation { duration: Motion.fast } }

                            GlyphIcon {
                                id: sideIcon
                                x: root.slim ? (parent.width - width) / 2 : 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 15
                                height: 15
                                name: entry.modelData.icon || "home"
                                color: entry.active ? Ui.accent : Theme.iconDim
                                Behavior on color { ColorAnimation { duration: Motion.fast } }
                                stroke: 1.9
                            }
                            Text {
                                visible: !root.slim
                                anchors.left: sideIcon.right
                                anchors.leftMargin: 11
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.StyledText
                                text: root.hilite(entry.modelData.label || "")
                                elide: Text.ElideRight
                                color: entry.active ? Theme.bright : Theme.cream
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: entry.active ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                id: entryArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: entry.kind === "page"
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.go(entry.modelData.id)
                                onEntered: if (root.slim) { root.navTipText = entry.modelData.label; root.navTipY = entry.mapToItem(root, 0, entry.height / 2).y; }
                                onExited: root.navTipText = ""
                            }
                        }
                    }
                }

            }
        }

        // ── PAGE ───────────────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // En-tête fixe (titre, phrase, Rétablir, croix, onglets) : ne défile plus avec la page.
            Item {
                id: stickyHead
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: stickCol.implicitHeight + 14 + 4
                z: 5
                Column {
                    id: stickCol
                    width: Math.min(root.contentW, page.width - 24)
                    x: Math.max(12, (parent.width - width) / 2)
                    y: 14
                    spacing: Ui.pageGap
                    // En-tête (façon GNOME, 26/12/2026) : le titre de la page, et un menu ⋮ pour le reste.
                    Item {
                        width: parent.width
                        height: 34
                        // Hamburger : réduit le menu latéral aux icônes, ou le rouvre.
                        Rectangle {
                            id: navBtn
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            width: 30
                            height: 30
                            radius: 15
                            color: navArea.containsMouse ? Ui.tonalHover : Ui.tonal
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            GlyphIcon {
                                anchors.centerIn: parent
                                width: 14; height: 14
                                name: root.inSub ? "chevron-left" : "menu"
                                color: Theme.cream
                                stroke: 1.9
                            }
                            MouseArea {
                                id: navArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.inSub) root.back();
                                    else if (root.slim) { root.navCollapsed = false; root.navOpen = true; }
                                    else { root.navOpen = false; root.navCollapsed = true; }
                                }
                            }
                        }
                        Text {
                            x: navBtn.width + 12
                            width: parent.width - x - menuBtn.width - 8
                            anchors.verticalCenter: navBtn.verticalCenter
                            text: root.inSub ? root.subTitle : root.current.label
                            elide: Text.ElideRight
                            color: Theme.bright
                            font.family: Theme.fontUi
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                        // Menu ⋮ : rétablir la page, exporter / importer les réglages de l'île.
                        Rectangle {
                            id: menuBtn
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            width: 30
                            height: 30
                            radius: 15
                            color: menuArea.containsMouse || pageMenu.opened ? Ui.tonalHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            GlyphIcon {
                                anchors.centerIn: parent
                                width: 15; height: 15
                                name: "more"
                                color: Theme.cream
                                stroke: 1.9
                            }
                            MouseArea {
                                id: menuArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (pageMenu.opened) { pageMenu.close(); return; }
                                    root.resetArmed = false; root.importArmed = ""; ioList.running = true;
                                    pageMenu.open();
                                }
                            }
                            Popup {
                                id: pageMenu
                                x: menuBtn.width - width
                                y: menuBtn.height + 6
                                width: 280
                                padding: 6
                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                                enter: Transition {
                                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast }
                                    NumberAnimation { property: "scale"; from: 0.95; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
                                }
                                exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Motion.ms(80) } }
                                background: Rectangle {
                                    radius: Ui.shape(14)
                                    color: Ui.popup
                                    border.width: Ui.material ? 0 : 1
                                    border.color: Ui.cardRim
                                }
                                contentItem: Column {
                                    spacing: 2
                                    MenuLine {
                                        visible: root.resetCount > 0
                                        label: root.resetArmed ? "Confirmer : rétablir " + root.resetCount + (root.resetCount > 1 ? " réglages" : " réglage") : "Rétablir cette page"
                                        danger: root.resetArmed
                                        onClicked: { var was = root.resetArmed; root.resetPage(); if (was) pageMenu.close(); }
                                    }
                                    Rectangle { visible: root.resetCount > 0; width: parent.width; height: 1; color: Theme.hairSoft === "transparent" ? Qt.alpha(Theme.cream, 0.08) : Theme.hairSoft }
                                    MenuLine {
                                        label: "Exporter les réglages de l'île"
                                        onClicked: { root.exportFlags(); pageMenu.close(); }
                                    }
                                    Text {
                                        width: parent.width
                                        leftPadding: 12
                                        topPadding: 6
                                        bottomPadding: 2
                                        text: root.exports.length ? "Importer (remplace tous les réglages de l'île)" : "Aucun export dans Documents à importer"
                                        color: Theme.faint
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                    }
                                    Repeater {
                                        model: root.exports.slice(-5).reverse()
                                        delegate: MenuLine {
                                            required property string modelData
                                            label: root.importArmed === modelData ? "Confirmer l'import" : modelData.replace("reglages-ile-", "").replace(".json", "")
                                            danger: root.importArmed === modelData
                                            onClicked: { if (root.importFlags(modelData)) pageMenu.close(); }
                                        }
                                    }
                                }
                            }
                        }
                    }

                }
            }

            Flickable {
                id: page
                anchors.top: stickyHead.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                clip: true
                contentWidth: width
                contentHeight: body.implicitHeight + 32
                boundsBehavior: Flickable.StopAtBounds
                Behavior on contentY {
                    enabled: !page.dragging && !page.flicking
                    NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutCubic }
                }
                WheelHandler {
                    enabled: true
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: function (e) {
                        var max = Math.max(0, page.contentHeight - page.height);
                        page.contentY = Math.max(0, Math.min(max, page.contentY - e.angleDelta.y * 0.6));
                    }
                }

                Column {
                    id: body
                    width: Math.min(root.contentW, page.width - 24)
                    x: Math.max(12, (page.width - width) / 2)
                    y: 4
                    spacing: Ui.pageGap

                    // Lignes trouvées par la recherche : clic = ouvre la page, défile et surligne la ligne
                    Column {
                        visible: root.rowHits.length > 0
                        width: parent.width
                        spacing: 4
                        Text {
                            text: "Réglages trouvés"
                            color: Theme.faint
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        Repeater {
                            model: root.rowHits
                            delegate: Rectangle {
                                id: hit
                                required property var modelData
                                width: body.width
                                height: 40
                                radius: Ui.material ? 20 : 10
                                color: hitArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.12) : (Ui.material ? Ui.card : "transparent")
                                border.width: Ui.material ? 0 : 1
                                border.color: "transparent"
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 16
                                    width: parent.width - 32
                                    spacing: 1
                                    Text {
                                        width: parent.width
                                        text: hit.modelData.name
                                        elide: Text.ElideRight
                                        color: Theme.bright
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        width: parent.width
                                        text: (root.entryLabel(hit.modelData.page)) + (hit.modelData.group ? " › " + hit.modelData.group : "")
                                        elide: Text.ElideRight
                                        color: Theme.subtle
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                    }
                                }
                                MouseArea {
                                    id: hitArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openRow(hit.modelData)
                                }
                            }
                        }
                    }

                    Loader {
                        id: pageLoader
                        width: body.width
                        transformOrigin: Item.Top
                        // Décalage visuel seulement : un Column impose le y de ses enfants.
                        transform: Translate { id: pageShift }
                        sourceComponent: root.shownPage
                        onLoaded: {
                            pageLoader.item.tab = Qt.binding(function () { return root.tab; });
                            if ("catalog" in pageLoader.item) pageLoader.item.catalog = root.sections;
                            if (pageLoader.item.navigate) pageLoader.item.navigate.connect(root.go);
                            advScan.restart();
                        }
                        /** Aspect épuré (fondu enchaîné Material) : l'ancienne page s'efface vite, puis la nouvelle apparaît en grandissant un peu et en montant. */
                        SequentialAnimation {
                            id: swap
                            NumberAnimation { target: pageLoader; property: "opacity"; to: 0; duration: Motion.ms(90); easing.type: Easing.InCubic }
                            ScriptAction { script: { root.shownPage = root.current.page; pageLoader.scale = 0.95; pageShift.y = 18; } }
                            ParallelAnimation {
                                NumberAnimation { target: pageLoader; property: "opacity"; to: 1; duration: Motion.ms(260); easing.type: Easing.OutCubic }
                                NumberAnimation { target: pageLoader; property: "scale"; to: 1; duration: Motion.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
                                NumberAnimation { target: pageShift; property: "y"; to: 0; duration: Motion.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
                            }
                        }
                        // Entrée dans une sous-page (depuis la droite) ou retour (depuis la gauche), façon GNOME.
                        ParallelAnimation {
                            id: subSlide
                            NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Motion.ms(220); easing.type: Easing.OutCubic }
                            NumberAnimation { target: pageShift; property: "x"; from: root.inSub ? 28 : -28; to: 0; duration: Motion.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
                        }
                        ParallelAnimation {
                            id: fade
                            NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Motion.standard; easing.type: Easing.OutCubic }
                            NumberAnimation { target: pageShift; property: "y"; from: 8; to: 0; duration: Motion.standard; easing.type: Easing.OutCubic }
                        }
                    }

                    // Page principale : une ligne « › » par sous-page (autres onglets, puis « Plus de réglages »).
                    ReglagesGroupe {
                        width: body.width
                        shown: !root.inSub && root.subRows.length > 0
                        Repeater {
                            model: root.subRows
                            delegate: SettingsRow {
                                id: navRow
                                required property var modelData
                                required property int index
                                name: navRow.modelData.label
                                last: navRow.index === root.subRows.length - 1
                                NavChevron { onGo: root.openSub(navRow.modelData) }
                            }
                        }
                    }
                }
            }

        }
    }

    AvatarPicker {
        anchors.fill: parent
        z: 100
        open: root.pickerOpen
        busy: root.avatarBusy
        onPicked: (p) => root.useAvatar(p)
        onBrowse: if (!avatarPicker.running) avatarPicker.running = true
        onClosed: root.pickerOpen = false
    }

    Component { id: aidePage; ReglagesAide {} }
    Component { id: notificationsPage; ReglagesNotifications {} }
    Component { id: dockPage; ReglagesDock {} }
    Component { id: controlePage; ReglagesControle {} }
    Component { id: apparencePage; ReglagesApparence {} }
    // Page « Île » : même fichier qu'Apparence, autres groupes. Composant à part, sinon le Loader garde l'instance d'Apparence en passant de l'une à l'autre.
    Component { id: ilePage; ReglagesApparence { only: "ile" } }
    Component { id: fondPage; ReglagesFond {} }
    // Pages regroupées en onglets (voir ReglagesMulti.qml).
    Component { id: ileMultiPage
        ReglagesMulti { entries: ({
            ile: { comp: ilePage, pass: true },
            dock: { comp: dockPage }, controle: { comp: controlePage },
            activite: { comp: ilePage, pass: true }, espaces: { comp: ilePage, pass: true },
            meteo: { parts: [{ comp: meteoPage, tab: "ville" }, { comp: meteoPage, tab: "ilemeteo" }] }
        }) }
    }
    Component { id: notificationsMultiPage
        ReglagesMulti { entries: ({ general: { comp: notificationsPage, pass: true }, tri: { comp: notificationsPage, pass: true }, applis: { comp: notificationsPage, pass: true } }) }
    }
    Component { id: ecransMultiPage
        ReglagesMulti { entries: ({
            ecrans: { comp: ecransPage, pass: true },
            externe: { parts: [{ comp: ecransPage, tab: "presentation" }, { comp: bureauPage, tab: "" }] },
            capot: { comp: ecransPage, pass: true }, animations: { comp: ecransPage, pass: true }
        }) }
    }
    Component { id: sonMultiPage
        ReglagesMulti { entries: ({ son: { comp: sonPage, pass: true }, audioapps: { comp: audioAppsPage }, test: { comp: sonPage, pass: true } }) }
    }
    Component { id: applicationsMultiPage
        ReglagesMulti { entries: ({
            demarrage: { comp: applicationsPage, pass: true }, defaut: { comp: applicationsPage, pass: true },
            liste: { comp: raccourcisToutPage }, clavier: { comp: raccourcisPage, pass: true }
        }) }
    }
    Component { id: apparenceMultiPage
        ReglagesMulti { entries: ({
            theme: { comp: apparencePage }, fond: { comp: fondPage },
            curseur: { comp: apparencePage, pass: true }, verre: { comp: apparencePage, pass: true }
        }) }
    }
    Component { id: maintenanceMultiPage
        ReglagesMulti { entries: ({
            maj: { comp: systemePage }, homelab: { comp: homelabPage },
            sauvegardes: { parts: [{ comp: sauvegardePage, tab: "usb" }, { comp: sauvegardePage, tab: "github" }] },
            nettoyage: { comp: nettoyagePage },
            outils: { parts: [{ comp: outilsPage, tab: "enregistreur" }, { comp: outilsPage, tab: "presse" }] }
        }) }
    }
    Component { id: fenetresMultiPage
        ReglagesMulti { entries: ({
            forme: { comp: fenetresPage, pass: true }, transparence: { comp: fenetresPage, pass: true },
            comportement: { comp: fenetresPage, pass: true }, bureaux: { comp: fenetresPage, pass: true },
            scratchpad: { comp: scratchpadPage }
        }) }
    }
    Component { id: verrouillageMultiPage
        ReglagesMulti { entries: ({
            ecran: { comp: verrouillagePage, pass: true },
            confidentialite: { comp: confidentialitePage }
        }) }
    }
    Component { id: fenetresPage; ReglagesFenetres {} }
    Component { id: ecransPage; ReglagesEcrans {} }
    Component { id: sonPage; ReglagesSon {} }
    Component { id: bureauPage; ReglagesBureau {} }
    Component { id: audioAppsPage; ReglagesAudioApps {} }
    Component { id: energiePage; ReglagesEnergie {} }
    Component { id: reseauPage; ReglagesReseau {} }
    Component { id: homelabPage; ReglagesHomelab {} }
    Component { id: verrouillagePage; ReglagesVerrouillage {} }
    Component { id: confidentialitePage; ReglagesConfidentialite {} }
    Component { id: meteoPage; ReglagesMeteo {} }
    Component { id: applicationsPage; ReglagesApplications {} }
    Component { id: outilsPage; ReglagesOutils {} }
    Component { id: raccourcisPage; ReglagesRaccourcis {} }
    // Onglet Raccourcis (22/12/2026) : essentiels (ex-onglet Aide) ou liste complète, puis les multi-appuis (ex-onglet).
    Component { id: raccourcisToutPage; ReglagesRaccourcisTout {} }
    Component { id: systemePage; ReglagesSysteme {} }
    Component { id: sauvegardePage; ReglagesSauvegarde {} }
    Component { id: aproposPage; ReglagesAPropos {} }
    Component { id: nettoyagePage; ReglagesNettoyage {} }
    Component { id: scratchpadPage; ReglagesScratchpad {} }
}
