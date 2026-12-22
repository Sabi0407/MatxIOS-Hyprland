pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Widgets
import QtQuick.Layouts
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
          tabs: [{ id: "theme", label: "Thème" }, { id: "fond", label: "Fond d'écran" }],
          keywords: "fond écran wallpaper rotation automatique aléatoire theme thème couleur palette matugen pywal clair sombre dynamique manuel teinte accent style material glass verre ile île forme version pilule hub épuré complet barre barre fine heure secondes échelle opacité marge masquage mémoire animations vitesse espaces de travail fenêtres masquées repos téléchargements bulle couleurs débit dock du bas boutons du dock ordre presse-papier capture ne pas déranger terminal mode cours homelab afficher masquer déplacer",
          page: apparenceMultiPage },

        { id: "ile", block: "Personnalisation", category: "ile", icon: "island", label: "Dynamic Island",
          blurb: "L'île, le dock du bas, le centre de contrôle et les notifications.",
          tabs: [{ id: "ile", label: "Île" }, { id: "dock", label: "Dock" }, { id: "controle", label: "Centre de contrôle" }, { id: "notifications", label: "Notifications" }],
          keywords: "île ile dynamic island pilule forme version complet bubble barre heure survol dock du bas barre boutons ordre ordonner déplacer afficher masquer survol bord raccourci délai fermeture plein écran lanceur lanceurs personnalisés application commande icône presse-papier capture ne pas déranger terminal nuit alimentation volume luminosité arch homelab cours centre de contrôle carte wifi tuiles curseurs notifications calendrier notifications historique recherche toast durée ne pas déranger dnd npd programmer heure nuit urgentes critiques muet sourdine applis messages contenu masquer",
          page: ileMultiPage },

        { id: "fenetres", block: "Personnalisation", category: "style", icon: "windows", label: "Fenêtres",
          blurb: "Forme, transparence, animations, disposition, comportement et bureaux.",
          tabs: [{ id: "forme", label: "Forme" }, { id: "transparence", label: "Transparence", glass: true }, { id: "animations", label: "Animations" }, { id: "disposition", label: "Disposition" }, { id: "comportement", label: "Comportement" }, { id: "bureaux", label: "Bureaux" }, { id: "scratchpad", label: "Applis cachées" }],
          keywords: "scratchpad special spotify signal telegram proton pass localsend qbittorrent préchargement non lu badge disposition dwindle master pile principale découpage split swallow avalé terminal bureaux bureau précédent appli règle routage discord teams fenêtres fenetres hyprland gaps espace marge bordure arrondi coins rounding flou blur opacité transparence verre vivacité contraste grain animations vitesse transition bureau workspace ouverture ombre lueur glow shadow aimantation snap smart gaps focus plein écran curseur souris groupes onglets groupbar filtre écran shader gris sépia flottante flottantes",
          page: fenetresMultiPage },

        { id: "reseau", block: "Appareil", category: "appareil", icon: "wifi", label: "Réseau",
          blurb: "Wi-Fi et VPN.",
          tabs: [{ id: "wifi", label: "Wi-Fi" }, { id: "vpn", label: "VPN" }],
          keywords: "réseau reseau wifi wi-fi internet vpn protonvpn proton pays serveur charge home vpn wireguard débit confiance inconnu kill switch netshield qr code mot de passe partager bande 5 ghz priorité reconnexion oublier déconnecter",
          page: reseauPage },

        { id: "son", block: "Appareil", category: "appareil", icon: "speaker", label: "Son",
          blurb: "Sorties et volume, micro, réduction de bruit, son par appli.",
          tabs: [{ id: "son", label: "Appareils" }, { id: "audioapps", label: "Micro et applis" }],
          keywords: "son audio volume sortie haut-parleurs casque hdmi écran externe micro microphone entrée bruit rnnoise test coupé muet couper activer désactiver applis application brave signal telegram écoute sons par appli volume par appli maximum 150 notification chargeur capture",
          page: sonMultiPage },

        { id: "ecrans", block: "Appareil", category: "appareil", icon: "monitor", label: "Écrans",
          blurb: "Écrans, capot, filtre de nuit et présentation.",
          tabs: [{ id: "ecrans", label: "Écrans" }, { id: "capot", label: "Capot" }, { id: "nuit", label: "Filtre de nuit" }, { id: "presentation", label: "Présentation" }, { id: "externe", label: "Écran externe" }],
          keywords: "écran ecran moniteur hdmi étendu externe portable capot fermeture ouverture filtre nuit hyprsunset température luminosité présentation bureau écran externe île échelle taille marge zoom dézoom animation transition",
          page: ecransMultiPage },

        { id: "energie", block: "Appareil", category: "appareil", icon: "battery", label: "Énergie",
          blurb: "Profil d'énergie, batterie et veille.",
          tabs: [{ id: "profil", label: "Profil" }, { id: "batterie", label: "Batterie" }],
          keywords: "énergie energie batterie profil économie performance charge limite santé empêcher veille",
          page: energiePage },

        { id: "applications", block: "Système", category: "systeme", icon: "grid", label: "Applications et raccourcis",
          blurb: "Applis au démarrage et par défaut, raccourcis et multi-appuis, clavier.",
          tabs: [{ id: "demarrage", label: "Démarrage" }, { id: "defaut", label: "Par défaut" }, { id: "liste", label: "Raccourcis" }, { id: "clavier", label: "Clavier" }],
          keywords: "aide raccourcis clavier touches super lanceur notifications terminal fichiers verrouiller scratchpad groupe multi appuis double appui triple bouton power alimentation brave tor firefox raccourcis clavier touches keybinding keybindings bind super modifier changer hyprland applications applis démarrage autostart lancement session ouvrir avec par défaut navigateur lecteur vidéo pdf images terminal archives mimeapps xdg",
          page: applicationsMultiPage },

        { id: "verrouillage", block: "Système", category: "systeme", icon: "lock", label: "Verrouillage et vie privée",
          blurb: "Aperçu et réglages de l'écran verrouillé, inactivité, caméra, YubiKey.",
          tabs: [{ id: "ecran", label: "Écran verrouillé" }, { id: "inactivite", label: "Inactivité" }, { id: "confidentialite", label: "Confidentialité" }],
          keywords: "confidentialité vie privée caméra webcam yubikey clé ssh verrouillage aperçu fond flou luminosité horloge heure date champ mot de passe avatar image photo écran verrouillé hypridle inactivité veille verrouiller suspension automatique écran éteint clavier rétroéclairage délai",
          page: verrouillageMultiPage },

        { id: "maintenance", block: "Système", category: "systeme", icon: "refresh", label: "Maintenance",
          blurb: "Mises à jour du PC, nettoyage et sauvegardes (clés USB, GitHub).",
          tabs: [{ id: "maj", label: "Arch Linux" }, { id: "nettoyage", label: "Nettoyage" }, { id: "usb", label: "Clés USB" }, { id: "github", label: "GitHub" }],
          keywords: "système mise à jour maj pacman aur flatpak nettoyage nettoyer place disque cache spotify brave firefox telegram obsidian plantage miniatures corbeille téléchargements paquets orphelins journaux sauvegarde backup saveusb saveobs usb clé chiffrée sandisk obsidian vault coffre automatique fréquence saveconfig github git dotfiles dépôt synchroniser publier",
          page: maintenanceMultiPage },

        { id: "apropos", block: "Système", category: "systeme", icon: "info", label: "À propos",
          blurb: "Informations sur cette machine : modèle, système, processeur, mémoire, disque et versions.",
          tabs: [],
          keywords: "à propos a propos informations infos cette machine pc ordinateur version noyau kernel modèle processeur cpu mémoire ram disque distribution arch linux quickshell hyprland île nom de la machine hostname uptime allumé depuis paquets",
          page: aproposPage },

        { id: "meteo", more: true, block: "Personnalisation", category: "ile", icon: "cloud", label: "Météo",
          blurb: "Ville, alertes de pluie et effets à l'écran.",
          tabs: [{ id: "ville", label: "Ville et alertes" }, { id: "effets", label: "Effets à l'écran" }, { id: "ilemeteo", label: "Dans l'île" }], keywords: "météo meteo ville pluie neige orage éclair tonnerre averse intensité mm vent humidité température ressenti effets à l'écran flocons éclair prévisions heures brouillard brume test tester durée secondes unités fahrenheit celsius icône animée",
          page: meteoPage },

        { id: "homelab", more: true, block: "Système", category: "systeme", icon: "server", label: "Homelab",
          blurb: "Santé des serveurs et leurs mises à jour.",
          tabs: [],
          keywords: "homelab serveurs proxmox samba jellyfin caddy wireguard uptime kuma gotify santé injoignable apt",
          page: homelabPage },

        { id: "outils", more: true, block: "Système", category: "systeme", icon: "wrench", label: "Outils",
          blurb: "Enregistreur d'écran et presse-papiers.",
          tabs: [{ id: "enregistreur", label: "Enregistreur" }, { id: "presse", label: "Presse-papiers" }],
          keywords: "outils enregistreur enregistrement écran vidéo qualité fps micro presse-papiers cliphist capture",
          page: outilsPage }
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

    /** Ouvre une page ; « page/onglet » ouvre directement un onglet. */
    /** Anciennes pages fusionnées : l'ancien identifiant mène au bon onglet de la nouvelle page. */
    readonly property var aliases: ({
        systeme: "maintenance/maj", nettoyage: "maintenance/nettoyage", sauvegarde: "maintenance/usb",
        scratchpad: "fenetres/scratchpad", confidentialite: "verrouillage/confidentialite",
        fond: "apparence/fond", dock: "ile/dock", centre: "ile/controle",
        raccourcis: "applications/liste",
        accueil: "apparence",
        controle: "ile/controle", notifications: "ile/notifications",
        ecrans: "ecrans/ecrans", bureau: "ecrans/externe", son: "son/son", audioapps: "son/audioapps",
        aide: "applications/liste", multi: "applications/liste"
    })
    function go(id) {
        if (id === "@photo") { root.pickerOpen = true; return; }
        var parts = String(id).split("/");
        if (parts[0] === "maintenance" && parts[1] === "machine") parts = ["apropos"];
        else if (parts[0] === "apparence" && (parts[1] === "ile" || parts[1] === "aspect" || parts[1] === "comportement")) parts = ["ile", "ile"];
        else if (parts[0] === "centre") parts = ["ile", parts[1] || "controle"];
        else if (parts[0] === "applications" && (parts[1] === "multi" || parts[1] === "aide")) parts = ["applications", "liste"];
        else if (parts[0] === "meteo" && parts[1] === "ile") parts = ["meteo", "ilemeteo"];
        else if (root.aliases[parts[0]] !== undefined) {
            var al = root.aliases[parts[0]].split("/");
            parts = [al[0], parts.length > 1 ? parts[1] : al[1]];
        }
        if (!root.sections.some(function (e) { return e.id === parts[0]; })) return;
        root.section = parts[0];
        root.navOpen = false;
        if (parts.length > 1) root.show(parts[1]);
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
    property bool resetDone: false
    Process {
        id: resetProbe
        command: ["python3", Quickshell.env("HOME") + "/.config/Scripts/system/ile/reglages-reset.py", root.section, root.tab]
        stdout: StdioCollector { onStreamFinished: { try { var o = JSON.parse(this.text); if (o.section === root.section && (o.tab || "") === root.tab) root.resetKeys = o.keys; } catch (e) { root.resetKeys = ({}); } } }
    }
    onTabChanged: root.refreshReset()
    function refreshReset() { root.resetArmed = false; root.resetDone = false; root.resetKeys = ({}); resetProbe.running = false; resetStart.restart(); }
    Timer { id: resetStart; interval: 60; onTriggered: resetProbe.running = true }
    Timer { id: resetDisarm; interval: 4000; onTriggered: root.resetArmed = false }
    Timer { id: resetShown; interval: 2200; onTriggered: root.resetDone = false }
    function resetPage() {
        if (!root.resetArmed) { root.resetArmed = true; resetDisarm.restart(); return; }
        root.resetArmed = false;
        var k = root.resetKeys;
        for (var key in k) Flags[key] = k[key];
        root.resetDone = true;
        resetShown.restart();
    }

    // ── Point « modifié » des lignes : valeurs d'origine des réglages de l'île (22/12/2026) ──
    Process {
        running: true
        command: ["python3", Quickshell.env("HOME") + "/.config/Scripts/system/ile/reglages-reset.py", "--defaults"]
        stdout: StdioCollector { onStreamFinished: { try { SettingsHint.defaults = JSON.parse(this.text); } catch (e) {} } }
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
    /** Ligne rangée dans un bloc replié : le bloc (visible dans cet onglet) qui la porte. */
    function foldedHolder(item, name, holder) {
        if (!item) return null;
        if (item.foldKey !== undefined) holder = item.folded && item.visible ? item : null;
        if (holder && item.name === name && item.flash !== undefined) return holder;
        for (var i = 0; i < item.children.length; i++) {
            var r = root.foldedHolder(item.children[i], name, holder);
            if (r) return r;
        }
        return null;
    }
    Timer {
        id: locateTimer
        interval: 350
        onTriggered: {
            var it = root.findRow(pageLoader.item, root.pendingRow);
            // Bloc replié : on le déplie puis on repasse une fois l'animation finie.
            var closed = it ? null : root.foldedHolder(pageLoader.item, root.pendingRow, null);
            if (closed) { closed.folded = false; locateTimer.restart(); return; }
            root.pendingRow = "";
            if (!it) return;
            var y = it.mapToItem(page.contentItem, 0, 0).y;
            page.contentY = Math.max(0, Math.min(Math.max(0, page.contentHeight - page.height), y - 24));
            it.flash = true;
        }
    }
    /** Icône de chaque onglet (Material en style Material, tracé d'origine sinon). */
    readonly property var tabIcons: ({
        theme: "palette", ile: "layers", aspect: "palette", comportement: "cog", forme: "layers", transparence: "image", animations: "sparkles", disposition: "grid",
        bureaux: "windows", ecrans: "monitor", capot: "computer", nuit: "moon", wifi: "wifi", vpn: "shield", sante: "server",
        maj: "download", ecran: "lock", inactivite: "clock", liste: "keyboard", clavier: "keyboard", enregistreur: "record",
        presse: "clipboard", fenetres: "app-window", usb: "usb", github: "github", profil: "bolt", batterie: "battery-full", externe: "tv",
        multi: "stopwatch", ville: "map-pin", effets: "sparkles", demarrage: "bolt", defaut: "grid"
    })
    function tabIcon(id) { return Ui.material ? (root.tabIcons[id] || "") : ""; }
    function matches(e) {
        var t = root.filter.trim().toLowerCase();
        if (t === "") return true;
        return e.label.toLowerCase().indexOf(t) >= 0 || e.keywords.indexOf(t) >= 0
            || e.blurb.toLowerCase().indexOf(t) >= 0
            || e.tabs.map(function (x) { return x.label.toLowerCase(); }).join(" ").indexOf(t) >= 0;
    }
    readonly property bool searching: root.filter.trim() !== ""
    /** Pages rares d'un bloc dépliées ? (ligne « Plus » ; mémorisé entre deux ouvertures) */
    function moreOpen(block) { return Ui.foldOf("nav/plus/" + block, false); }
    function toggleMore(block) { Ui.setFold("nav/plus/" + block, !root.moreOpen(block)); }
    /** Lignes de la barre latérale : par bloc, un titre, les pages courantes, puis « Plus » et ses pages (la page affichée reste visible, bloc replié ou non). */
    readonly property var sidebar: {
        var rows = [];
        function page(e) { rows.push({ kind: "page", label: e.label, icon: e.icon, id: e.id }); }
        var found = root.sections.filter(function (e) { return root.matches(e); });
        var blocks = [];
        for (var i = 0; i < found.length; i++) if (blocks.indexOf(found[i].block) < 0) blocks.push(found[i].block);
        for (var b = 0; b < blocks.length; b++) {
            var mine = found.filter(function (e) { return e.block === blocks[b]; });
            var rare = mine.filter(function (e) { return e.more; });
            rows.push({ kind: "head", label: blocks[b] });
            mine.filter(function (e) { return !e.more; }).forEach(page);
            if (root.searching) { rare.forEach(page); continue; }
            if (!rare.length) continue;
            var open = root.moreOpen(blocks[b]);
            rows.push({ kind: "more", block: blocks[b], open: open });
            rare.filter(function (e) { return open || e.id === root.section; }).forEach(page);
        }
        return rows;
    }
    /** Pages réellement affichées dans la barre latérale (sans les titres), dans l'ordre. */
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
                        height: kind === "head" ? (root.slim ? 14 : 19) : (kind === "more" ? 26 : 30)

                        // Titre de catégorie (réduit : un simple trait)
                        Text {
                            visible: entry.kind === "head" && !root.slim
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 3
                            text: (entry.modelData.label || "").toUpperCase()
                            color: Ui.faintText
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.3
                        }
                        Rectangle {
                            visible: entry.kind === "head" && root.slim
                            anchors.centerIn: parent
                            width: 20
                            height: 1
                            color: Ui.cardRim
                        }

                        // Ligne « Plus » d'un bloc : déplie ses pages rares
                        Rectangle {
                            visible: entry.kind === "more"
                            anchors.fill: parent
                            radius: Ui.shape(10)
                            color: moreArea.containsMouse ? Theme.frameBg : "transparent"
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            GlyphIcon {
                                id: moreChev
                                x: root.slim ? (parent.width - width) / 2 : 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11
                                height: 11
                                name: "chevron-down"
                                color: Ui.faintText
                                stroke: 2
                                rotation: entry.modelData.open ? 0 : -90
                                Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                visible: !root.slim
                                anchors.left: moreChev.right
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Plus"
                                color: Ui.faintText
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: moreArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: entry.kind === "more"
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleMore(entry.modelData.block)
                                onEntered: if (root.slim) { root.navTipText = "Plus"; root.navTipY = entry.mapToItem(root, 0, entry.height / 2).y; }
                                onExited: root.navTipText = ""
                            }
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

                // Rappel des raccourcis (comme le pied de la barre de pocket-dots).
                Text {
                    visible: !root.slim
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    text: "Ctrl+K recherche · Échap ferme"
                    color: Theme.faint
                    font.family: Theme.fontUi
                    font.pixelSize: 11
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
                    // En-tête : titre et phrase (compact quand la fenêtre est basse)
                    Item {
                        width: parent.width
                        height: Math.max(headCol.implicitHeight, 34)
                        // Croix de fermeture (en plus d'Échap et de Ctrl+K) : même pastille que « Rétablir ».
                        Rectangle {
                            id: closeBtn
                            visible: false
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            width: 0
                            height: 30
                            radius: 15
                            color: closeArea.containsMouse ? Ui.tonalHover : Ui.tonal
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            GlyphIcon {
                                anchors.centerIn: parent
                                width: 13; height: 13
                                name: "close"
                                color: Theme.cream
                                stroke: 1.9
                            }
                            MouseArea {
                                id: closeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.closeRequested()
                            }
                        }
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
                                name: "menu"
                                color: Theme.cream
                                stroke: 1.9
                            }
                            MouseArea {
                                id: navArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.slim) { root.navCollapsed = false; root.navOpen = true; }
                                    else { root.navOpen = false; root.navCollapsed = true; }
                                }
                            }
                        }
                        Column {
                            id: headCol
                            x: navBtn.width + 10
                            width: parent.width - navBtn.width - 10 - closeBtn.width - 8 - (resetBtn.visible ? resetBtn.width + 12 : 0)
                            spacing: 3
                            Text {
                                text: root.current.label
                                color: Theme.bright
                                font.family: Theme.fontUi
                                font.pixelSize: 22
                                font.weight: Font.Bold
                            }
                            Text {
                                visible: root.height >= 560
                                width: parent.width
                                text: root.current.blurb
                                elide: Text.ElideRight
                                color: Theme.subtle
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                            }
                        }
                        // Rétablir la page : un premier clic arme (4 s), le second applique.
                        Rectangle {
                            id: resetBtn
                            visible: root.resetCount > 0 || root.resetDone
                            anchors.right: closeBtn.left
                            anchors.rightMargin: 0
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            width: resetRow.implicitWidth + 24
                            height: 30
                            radius: height / 2
                            color: root.resetArmed ? Qt.alpha(Theme.stateBad, resetArea.containsMouse ? 0.32 : 0.24)
                                : (resetArea.containsMouse ? Ui.tonalHover : Ui.tonal)
                            border.width: Ui.material ? 0 : 1
                            border.color: root.resetArmed ? Qt.alpha(Theme.stateBad, 0.6) : Ui.cardRim
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Row {
                                id: resetRow
                                anchors.centerIn: parent
                                spacing: 6
                                GlyphIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 13; height: 13
                                    name: root.resetDone ? "check" : "refresh"
                                    color: root.resetArmed ? Theme.stateBad : Theme.cream
                                    stroke: 1.9
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.resetDone ? "Rétablie" : (root.resetArmed ? "Confirmer (" + root.resetCount + ")" : "Rétablir")
                                    color: root.resetArmed ? Theme.stateBad : Theme.cream
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                            }
                            MouseArea {
                                id: resetArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.resetPage()
                            }
                        }
                    }

                    // Onglets réunis dans une capsule
                    Rectangle {
                        id: tabsBox
                        visible: root.currentTabs.length > 1
                        // Barre d'onglets : une seule ligne si elle tient, sinon les onglets passent à la ligne (fenêtre étroite).
                        readonly property real natW: {
                            if (tabsBox.tabsTick < 0) return 0;
                            var w = 0;
                            for (var i = 0; i < tabsRep.count; i++) { var it = tabsRep.itemAt(i); w += it ? it.width + 2 : 0; }
                            return w;
                        }
                        width: Math.min(tabsBox.natW, stickCol.width - 10) + 10
                        height: tabsRow.height + 10
                        radius: Math.min(height / 2, 22)
                        color: Ui.card
                        border.width: 1
                        border.color: "transparent"

                        property int tabsTick: 0
                        Rectangle {
                            readonly property int tabsTick: parent.tabsTick
                            readonly property var cur: {
                                if (tabsTick < 0) return null;
                                for (var i = 0; i < root.currentTabs.length; i++)
                                    if (root.currentTabs[i].id === root.tab) return tabsRep.itemAt(i);
                                return null;
                            }
                            visible: cur !== null
                            x: cur ? tabsRow.x + cur.x : 0
                            y: cur ? tabsRow.y + cur.y : 0
                            width: cur ? cur.width : 0
                            height: cur ? cur.height : 0
                            radius: Ui.shape(14)
                            color: Ui.activeFill
                            Behavior on x { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutCubic } }
                        }
                        Flow {
                            id: tabsRow
                            anchors.centerIn: parent
                            width: Math.min(tabsBox.natW, stickCol.width - 10)
                            spacing: 2
                            Repeater {
                                id: tabsRep
                                onItemAdded: tabsBox.tabsTick++
                                model: root.currentTabs
                                delegate: Rectangle {
                                    id: tabBtn
                                    required property var modelData
                                    readonly property bool on: root.tab === tabBtn.modelData.id
                                    width: tabText.implicitWidth + (Ui.material ? 36 : 28) + (root.tabIcon(tabBtn.modelData.id) !== "" ? 22 : 0)
                                    height: Ui.material ? 32 : 28
                                    radius: height / 2
                                    color: tabBtn.on ? "transparent" : (tabArea.containsMouse ? Theme.frameBg : "transparent")
                                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                                    GlyphIcon {
                                        visible: root.tabIcon(tabBtn.modelData.id) !== ""
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14
                                        height: 14
                                        name: root.tabIcon(tabBtn.modelData.id)
                                        color: tabBtn.on ? Ui.activeText : Theme.iconDim
                                        stroke: 1.8
                                    }
                                    Text {
                                        id: tabText
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: root.tabIcon(tabBtn.modelData.id) !== "" ? 10 : 0
                                        text: tabBtn.modelData.label
                                        color: tabBtn.on ? Ui.activeText : Theme.cream
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        id: tabArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.show(tabBtn.modelData.id)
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
                anchors.bottom: hintStrip.top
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
                        ParallelAnimation {
                            id: fade
                            NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Motion.standard; easing.type: Easing.OutCubic }
                            NumberAnimation { target: pageShift; property: "y"; from: 8; to: 0; duration: Motion.standard; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }

            // Bande d'aide (comme pocket-dots) : l'explication de la ligne survolée ; sans survol, un rappel des raccourcis.
            Rectangle {
                id: hintStrip
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.max(30, hintText.implicitHeight + 16)
                Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                color: "transparent"
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Qt.alpha(Theme.cream, 0.08) }
                readonly property bool active: SettingsHint.text !== ""
                GlyphIcon {
                    id: hintIcon
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13; height: 13
                    name: "info"
                    color: hintStrip.active ? Dyn.primary : Theme.faint
                    stroke: 1.8
                }
                Text {
                    id: hintText
                    anchors.left: hintIcon.right
                    anchors.leftMargin: 9
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: hintStrip.active ? SettingsHint.text : "Survole un réglage pour voir son explication"
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: hintStrip.active ? Theme.cream : Theme.faint
                    font.family: Theme.fontUi
                    font.pixelSize: 11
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
            ile: { comp: ilePage, pass: true }, aspect: { comp: ilePage, tab: "ile" }, comportement: { comp: ilePage, tab: "ile" },
            dock: { comp: dockPage }, controle: { comp: controlePage }, notifications: { comp: notificationsPage }
        }) }
    }
    Component { id: ecransMultiPage
        ReglagesMulti { entries: ({
            ecrans: { comp: ecransPage, pass: true }, capot: { comp: ecransPage, pass: true },
            nuit: { comp: ecransPage, pass: true }, externe: { comp: bureauPage }, presentation: { comp: ecransPage, pass: true }
        }) }
    }
    Component { id: sonMultiPage
        ReglagesMulti { entries: ({ son: { comp: sonPage }, audioapps: { comp: audioAppsPage } }) }
    }
    Component { id: applicationsMultiPage
        ReglagesMulti { entries: ({
            demarrage: { comp: applicationsPage, pass: true }, defaut: { comp: applicationsPage, pass: true },
            liste: { comp: raccourcisToutPage }, clavier: { comp: raccourcisPage, pass: true }
        }) }
    }
    Component { id: apparenceMultiPage
        ReglagesMulti { entries: ({
            theme: { comp: apparencePage }, fond: { comp: fondPage }
        }) }
    }
    Component { id: maintenanceMultiPage
        ReglagesMulti { entries: ({
            maj: { comp: systemePage }, nettoyage: { comp: nettoyagePage },
            usb: { comp: sauvegardePage, pass: true }, github: { comp: sauvegardePage, pass: true },
            machine: { comp: aproposPage }
        }) }
    }
    Component { id: fenetresMultiPage
        ReglagesMulti { entries: ({
            forme: { comp: fenetresPage, pass: true }, transparence: { comp: fenetresPage, pass: true },
            animations: { comp: fenetresPage, pass: true }, disposition: { comp: fenetresPage, pass: true },
            comportement: { comp: fenetresPage, pass: true }, bureaux: { comp: fenetresPage, pass: true },
            scratchpad: { comp: scratchpadPage }
        }) }
    }
    Component { id: verrouillageMultiPage
        ReglagesMulti { entries: ({
            ecran: { comp: verrouillagePage, pass: true }, inactivite: { comp: verrouillagePage, pass: true },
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
