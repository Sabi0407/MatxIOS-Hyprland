pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Presse-papier intelligent : `wl-paste --watch` signale chaque nouvelle
 * copie ; une petite carte sous l'île n'apparaît que pour :
 *   lien      → Copier · Firefox · Brave (traqueurs retirés au passage, la copie
 *               nettoyée remplace l'originale d'office) ; sans clic, la carte se range au bout de 3 s ;
 *   magnet    → (ou URL .torrent) Films / Séries / Autre → qBittorrent ;
 *   commande  → Lancer dans kitty (confirmation si dangereuse) ;
 *   date      → « demain 14h » → ajout à l'agenda de l'île ;
 *   secret    → mot de passe (gestionnaire), token ou code 2FA : effacé du
 *               presse-papier et de l'historique au bout de clipSecretSec (30 s),
 *               sans carte ni bouton ;
 *   image     → Extraire le texte (OCR) → nouvelle entrée texte.
 * Rien n'est affiché pendant un partage d'écran.
 */
Singleton {
    id: root

    /** "" | "color" | "url" | "ip" | "text" (texte d'au moins 4 mots :
     *  compteur de mots / caractères sur la carte). */
    property string kind: ""
    property int words: 0
    property int chars: 0
    property string value: ""
    property bool open: false
    property bool hovered: false
    /** Commande copiée jugée dangereuse (rm -rf, dd, curl | sh…) : deuxième clic requis. */
    property bool dangerous: false
    property bool armed: false
    /** Secret en attente d'effacement : progression 1 → 0, type affiché, état « effacé ». */
    property real secretProgress: 0
    property string secretWhat: ""
    property bool secretDone: false
    property bool secretSuperseded: false
    property string secretPrefix: ""
    readonly property int secretTtl: Math.max(0, Flags.clipSecretSec) * 1000
    /** Magnet / .torrent : nom lisible, état de l'envoi ("" | "…" | ok | noenv | auth | unreachable | fail). */
    property string magnetName: ""
    property string qbState: ""
    property string qbCat: ""
    /** Date : { date, time, title, d } issu de parseDate, et « ajouté » après le clic. */
    property var dateInfo: null
    property bool dateAdded: false
    /** Image : taille en octets, dimensions, état de l'OCR ("" | "…" | nombre de mots). */
    property real imgBytes: 0
    property string imgDims: ""
    property string ocrState: ""
    property real ocrCopyMs: 0
    /** Résultat du ping ("" : pas lancé, "…" : en cours). */
    property string pingResult: ""
    /** wl-paste --watch signale la copie déjà présente à son lancement :
     *  ignorée (fenêtre de 1,5 s après chaque (re)démarrage). */
    property real startedMs: 0
    /** Toute copie vue par l'une des deux surveillances (texte, image) : Cliphist s'en sert pour rafraîchir sa liste. */
    signal clipChanged()

    // ── Couleur : conversions affichées et copiables
    readonly property color col: kind === "color" ? value : "transparent"
    readonly property string rgbText: {
        if (kind !== "color") return "";
        var h = value.replace("#", "");
        if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
        return "rgb(" + parseInt(h.substr(0, 2), 16) + ", " + parseInt(h.substr(2, 2), 16) + ", " + parseInt(h.substr(4, 2), 16) + ")";
    }
    readonly property string hslText: {
        if (kind !== "color") return "";
        var c = root.col;
        var mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b), l = (mx + mn) / 2, h = 0, s = 0;
        if (mx !== mn) {
            var d = mx - mn;
            s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
            h = mx === c.r ? (c.g - c.b) / d + (c.g < c.b ? 6 : 0) : mx === c.g ? (c.b - c.r) / d + 2 : (c.r - c.g) / d + 4;
            h *= 60;
        }
        return "hsl(" + Math.round(h) + ", " + Math.round(s * 100) + "%, " + Math.round(l * 100) + "%)";
    }
    readonly property string urlHost: kind === "url" ? value.replace(/^[a-z]+:\/\//i, "").split(/[\/?#]/)[0] : ""
    readonly property string urlRest: kind === "url" ? value.replace(/^[a-z]+:\/\//i, "").slice(urlHost.length) : ""

    function classify(t, lines) {
        t = t.trim();
        var sec = root.secretKind(t);
        if (sec) return "secret";
        if (/^magnet:\?xt=urn:btih:[a-z0-9]{32,40}/i.test(t) || (/^https?:\/\/\S+$/i.test(t) && /\.torrent([?#]|$)/i.test(t))) return "magnet";
        if (/^#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$/.test(t)) return "color";
        if (/^https?:\/\/\S+$/i.test(t) && t.length < 2000) return "url";
        var ip = t.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(:\d{1,5})?$/);
        if (ip && [ip[1], ip[2], ip[3], ip[4]].every(function (n) { return +n <= 255; })) return "ip";
        // Commande terminal : UNE seule ligne (le texte reçu est aplati, une commande
        // multiligne lancée telle quelle ne ferait pas ce qui a été copié).
        if (lines <= 1 && t.length < 400 && root.cmdRe.test(t)) return "command";
        if (lines <= 1 && root.parseDate(t)) return "date";
        // Adresse postale française : numéro + type de voie, ou code postal + ville.
        if (t.length < 200 && (root.streetRe.test(t) || /\b\d{5}\s+[A-ZÀ-Ÿ][\wÀ-ÿ' -]{2,}/.test(t))
            && /\d/.test(t) && t.split(/\s+/).length <= 16) return "address";
        return "";
    }
    /** Types de carte réellement affichés (couleur, IP, adresse, texte : désactivés). */
    readonly property var cardKinds: ["url", "magnet", "command", "date", "secret"]

    // ── Secrets : « sk-… », jetons GitHub/GitLab/Slack/AWS/Google, JWT, clés privées, « token=… »,
    //    longue chaîne aléatoire (hors empreinte hexadécimale), code à 6 chiffres.
    readonly property var secretRe: /^(export\s+)?(sk-[\w-]{20,}|sk_(live|test)_\w{16,}|ghp_\w{30,}|gho_\w{30,}|ghs_\w{30,}|github_pat_\w{40,}|glpat-[\w-]{20,}|xox[baprs]-[\w-]{10,}|AKIA[0-9A-Z]{16}|AIza[\w-]{35}|eyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]{8,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|Bearer\s+\S{20,}|\w*(api[_-]?key|token|secret|passw(or)?d|mdp)\w*\s*[=:]\s*\S{8,})/i
    function secretKind(t) {
        if (/^\d{6}$/.test(t) || /^\d{3} \d{3}$/.test(t)) return "code";
        if (/^-----BEGIN [A-Z ]*PRIVATE KEY-----/.test(t)) return "clé privée";
        if (root.secretRe.test(t)) return "token";
        if (/^[A-Za-z0-9_\-+=]{32,}$/.test(t) && !/^[0-9a-f]+$/i.test(t) && /[a-z]/.test(t) && /[A-Z]/.test(t) && /\d/.test(t))
            return "token";
        return "";
    }
    /** Lance le compte à rebours d'effacement ; `what` : "mot de passe" | "token" | "code" | "clé privée". */
    function armSecret(what, text) {
        if (root.secretTtl <= 0) return;
        if (ttlAnim.running) root.wipeSecret();
        root.secretWhat = what;
        root.secretDone = false;
        root.secretSuperseded = false;
        // Début aplati et resserré comme dans l'aperçu cliphist (pour retrouver l'entrée).
        root.secretPrefix = text.replace(/\s+/g, " ").trim().slice(0, 40);
        ttlAnim.restart();
    }
    /** Retire le secret : presse-papier vidé s'il n'a pas été remplacé depuis, entrée cliphist supprimée. */
    function wipeSecret() {
        ttlAnim.stop();
        root.secretProgress = 0;
        Quickshell.execDetached(["sh", "-c",
            "[ \"$1\" = keep ] && exit 0; wl-copy --clear; true", "sh", root.secretSuperseded ? "keep" : "clear"]);
        if (root.secretPrefix.length > 0)
            Quickshell.execDetached(["sh", "-c",
                "S=\"$0\" cliphist list | S=\"$0\" awk -F'\\t' 'index($2, ENVIRON[\"S\"]) == 1' | cliphist delete", root.secretPrefix]);
        root.secretPrefix = "";
        root.secretDone = true;
        if (root.kind === "secret") {
            root.open = true;
            hideTimer.interval = 2500;
            hideTimer.restart();
        }
    }
    /** « Garder » : annule l'effacement. */
    function keepSecret() {
        ttlAnim.stop();
        root.secretProgress = 0;
        root.secretPrefix = "";
        close();
    }
    NumberAnimation {
        id: ttlAnim
        target: root
        property: "secretProgress"
        from: 1
        to: 0
        duration: root.secretTtl
        onFinished: root.wipeSecret()
    }

    // ── Commande dangereuse
    readonly property var dangerRe: /(^|[\s;&|(])(sudo\s+)?(rm\s+(-\w*\s+)*-\w*[rf]|rm\s+--(recursive|force)|dd\s+if=|mkfs(\.\w+)?\b|wipefs|shred\b|fdisk\b|sfdisk|parted\b|cryptsetup\s+(luksFormat|erase)|chmod\s+-R\s+0?777|:\(\)\s*\{|pacman\s+-R\S*\s|pacman\s+-\S*dd|pkill\s+-9|kill\s+-9\s+-1|git\s+reset\s+--hard|git\s+clean\s+-\S*f|git\s+push\s+.*(--force|-f\b)|zpool\s+destroy|lvremove|pct\s+destroy|qm\s+destroy|virsh\s+destroy|docker\s+system\s+prune|(curl|wget)\b[^|]*\|\s*(sudo\s+)?(ba|z)?sh\b)|>\s*\/dev\/(sd|nvme|mmcblk)/i
    function isDangerous(c) { return root.dangerRe.test(c); }

    readonly property var cmdRe: /^(\$\s+)?(sudo|git|cd|ls|cat|less|grep|rg|sed|awk|pacman|yay|paru|systemctl|journalctl|hyprctl|ssh|scp|rsync|curl|wget|python3?|bash|zsh|sh|make|npm|pnpm|cargo|docker|podman|flatpak|nmcli|ip|ping|cp|mv|rm|mkdir|chmod|chown|tar|unzip|find|kill|pkill|qs|quickshell|wpctl|brightnessctl|ffmpeg|mpv|yt-dlp|tesseract|cliphist)\s+\S/
    readonly property var streetRe: /\b\d{1,4}\s*(bis|ter)?,?\s+(rue|avenue|av\.?|boulevard|bd|chemin|allée|allee|place|impasse|route|quai|cours|square|passage|rond-point|voie|résidence|residence)\b/i
    /** Commande sans le « $ » d'invite éventuel. */
    readonly property string command: kind === "command" ? value.replace(/^\$\s+/, "") : ""

    /** Lance la commande copiée dans kitty (le terminal reste ouvert) ; si elle est dangereuse,
     *  le premier clic arme le bouton (3 s), le second la lance. */
    function runCommand() {
        if (root.dangerous && !root.armed) {
            root.armed = true;
            armTimer.restart();
            hideTimer.restart();
            return;
        }
        root.runShell(root.command);
        close();
    }
    function runShell(c) { Quickshell.execDetached(["kitty", "--hold", "sh", "-c", c]); }
    Timer { id: armTimer; interval: 3000; onTriggered: root.armed = false }
    /** Commande copiée avec son « $ » d'invite ? */
    readonly property bool hasPrompt: kind === "command" && /^\$\s+/.test(value)

    // ── Magnet / .torrent → qBittorrent (CT 103)
    readonly property string qbScript: Quickshell.shellPath("scripts/qbit-add.sh")
    /** `link` : lien à envoyer (par défaut, celui de la carte ; l'historique passe le sien). */
    function addTorrent(category, link) {
        root.qbCat = category;
        root.qbState = "…";
        qbProc.command = ["sh", "-c", "exec \"$0\" \"$1\" \"$2\"", root.qbScript, category, link || root.value];
        qbProc.running = true;
        hideTimer.restart();
    }
    readonly property bool qbBad: ["noenv", "auth", "unreachable", "fail"].indexOf(qbState) >= 0
    readonly property string qbText: {
        if (qbState === "…") return "Envoi à qBittorrent…";
        if (qbState === "ok") return "Ajouté · catégorie " + qbCat;
        if (qbState === "noenv") return "Identifiants manquants : lance scripts/qbit-add.sh --setup";
        if (qbState === "auth") return "qBittorrent refuse l'identifiant / mot de passe";
        if (qbState === "unreachable") return "qBittorrent injoignable (VPN maison ?)";
        if (qbState === "fail") return "qBittorrent a refusé le torrent";
        return value.indexOf("magnet:") === 0 ? "Choisis où le ranger" : urlHost;
    }
    Process {
        id: qbProc
        stdout: StdioCollector {
            onStreamFinished: { root.qbState = this.text.trim() || "fail"; hideTimer.restart(); }
        }
    }

    // ── Date → agenda de l'île
    function addToAgenda() {
        if (!root.dateInfo) return;
        Events.add(root.dateInfo.date, "", root.dateInfo.time, "", root.dateInfo.title || "Rappel", "");
        root.dateAdded = true;
        hideTimer.interval = 1800;
        hideTimer.restart();
    }
    readonly property string dateLabel: dateInfo
        ? dateInfo.d.toLocaleDateString(Qt.locale("fr_FR"), dateInfo.d.getFullYear() === new Date().getFullYear() ? "dddd d MMMM" : "dddd d MMMM yyyy")
          + (dateInfo.time ? " · " + dateInfo.time : "") : ""
    function parseDate(raw) {
        var now = new Date();
        var t = raw.trim();
        if (t.length < 4 || t.length > 90 || t.split(/\s+/).length > 8) return null;
        // Même longueur que l'original (les positions des correspondances servent à retirer la date du titre).
        var s = " " + t.toLowerCase().replace(/[éèêë]/g, "e").replace(/[àâä]/g, "a").replace(/[ûùü]/g, "u")
            .replace(/[ôö]/g, "o").replace(/[îï]/g, "i").replace(/ç/g, "c").replace(/[’‘]/g, "'") + " ";
        var today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        var spans = [];
        function take(m) { spans.push([m.index - 1, m.index - 1 + m[0].length]); }
        function mk(y, mo, d) {
            var x = new Date(y, mo, d);
            return x.getFullYear() === y && x.getMonth() === mo && x.getDate() === d ? x : null;
        }
        function rel(n) { return new Date(today.getFullYear(), today.getMonth(), today.getDate() + n); }
        function yearFor(mo, d) {
            var x = mk(today.getFullYear(), mo, d);
            if (x && x < today) x = mk(today.getFullYear() + 1, mo, d);
            return x;
        }
        var months = ["janv", "fevr", "mars", "avr", "mai", "juin", "juil", "aout", "sept", "oct", "nov", "dec"];
        var days = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"];
        var date = null, m;

        if ((m = /\b(\d{4})-(\d{2})-(\d{2})\b/.exec(s))) {
            date = mk(+m[1], +m[2] - 1, +m[3]);
            if (date) take(m);
        }
        if (!date && (m = /\b(\d{1,2})(?:er)?\s+(janv(?:ier)?|fevr(?:ier)?|mars|avr(?:il)?|mai|juin|juil(?:let)?|aout|sept(?:embre)?|oct(?:obre)?|nov(?:embre)?|dec(?:embre)?)\b\.?(?:\s+(\d{4})\b)?/.exec(s))) {
            var mo = 0;
            for (var i = 0; i < 12; i++) if (m[2].indexOf(months[i]) === 0) mo = i;
            date = m[3] ? mk(+m[3], mo, +m[1]) : yearFor(mo, +m[1]);
            if (date) take(m);
        }
        if (!date && (m = /\b(aujourd'?hui|apres[- ]demain|demain)\b/.exec(s))) {
            var add = m[1].indexOf("aujourd") === 0 ? 0 : m[1].indexOf("apres") === 0 ? 2 : 1;
            date = rel(add);
            take(m);
        }
        if (!date && (m = /\bdans\s+(\d{1,3})\s+(jours?|semaines?)\b/.exec(s))) {
            date = rel((+m[1]) * (m[2][0] === "s" ? 7 : 1));
            if (date) take(m);
        }
        if (!date && (m = /\b(?:(?:ce|prochain)\s+)?(lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)(?:\s+prochain)?\b/.exec(s))) {
            var diff = (days.indexOf(m[1]) - today.getDay() + 7) % 7 || 7;
            date = rel(diff);
            take(m);
        }
        var time = "", tm;
        if ((tm = /(?:\ba\s+)?\b(\d{1,2})(?:\s?h\s?|\s?heures?\s?|:)(\d{2})?(?![\d\w])/.exec(s))) {
            if (+tm[1] < 24 && (!tm[2] || +tm[2] < 60)) {
                time = ("0" + tm[1]).slice(-2) + ":" + (tm[2] || "00");
                take(tm);
            }
        } else if ((tm = /\bmidi\b/.exec(s))) { time = "12:00"; take(tm); }

        if (!date && (m = /\b(\d{1,2})[\/.-](\d{1,2})(?:[\/.-](\d{4}|\d{2}))?(?![\d\w])/.exec(s))) {
            var dd = +m[1], mm = +m[2];
            var padded = m[1].length === 2 && m[1][0] === "0" || m[2].length === 2 && m[2][0] === "0";
            var le = /\ble\s+$/.test(s.slice(0, m.index));
            // « 3/4 » est plus souvent une fraction : jour seul exigé net (année, « le », heure, mot autour…).
            if (m[3] || le || time || padded || dd > mm || t.split(/\s+/).length > 1) {
                date = m[3] ? mk(m[3].length === 2 ? 2000 + +m[3] : +m[3], mm - 1, dd) : yearFor(mm - 1, dd);
                if (date) take(m);
            }
        }
        if (!date) return null;

        var title = t, ordered = spans.slice().sort(function (a, b) { return b[0] - a[0]; });
        ordered.forEach(function (p) { title = title.slice(0, p[0]) + " " + title.slice(p[1]); });
        title = title.replace(/\b(le|a|à|de|du|pour|vers|vers)\s*$/i, "").replace(/^\s*(le|à|a|de|du)\s+/i, "")
            .replace(/\s+/g, " ").replace(/^[\s,;:\-–—]+|[\s,;:\-–—]+$/g, "");
        var p2 = function (n) { return ("0" + n).slice(-2); };
        return { date: date.getFullYear() + "-" + p2(date.getMonth() + 1) + "-" + p2(date.getDate()), time: time, title: title, d: date };
    }

    // ── Image → OCR
    function extractText() {
        if (root.ocrState === "…") return;
        root.ocrState = "…";
        ocrProc.running = true;
        hideTimer.restart();
    }
    Process {
        id: ocrProc
        command: [Quickshell.shellPath("scripts/clip-ocr.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                root.ocrCopyMs = Date.now();
                root.ocrState = String(parseInt(this.text.trim()) || 0);
                hideTimer.restart();
            }
        }
    }
    /** Ouvre l'adresse copiée dans OpenStreetMap. */
    function openMap() {
        Quickshell.execDetached(["xdg-open", "https://www.openstreetmap.org/search?query=" + encodeURIComponent(value)]);
        close();
    }
    function close() { open = false; }
    /** Copie un texte sans rouvrir de carte pour lui (historique de l'île). */
    function quietCopy(text, msg) {
        root.ocrCopyMs = Date.now();
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$0\" | wl-copy", text]);
        if (msg) root.snack(msg);
    }
    /** Confirmation brève : une vraie notification de l'île (toast, ni historique ni pastille non lu). */
    function snack(t) {
        // Comme une notification de l'île (toast dans la pilule), plus de barre flottante : « Titre · détail ».
        var p = String(t).split(" · ");
        Quickshell.execDetached(["notify-send", "-a", "Presse-papiers", "-i", "edit-copy", "-t", "3500", p[0], p.slice(1).join(" · ")]);
    }
    function copyText(t) {
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$0\" | wl-copy", t]);
        close();
    }
    /** Paramètres de pistage retirés des liens copiés (utm_*, fbclid…). */
    readonly property var trackerRe: /^(utm_.+|pk_.+|mtm_.+|piwik_.+|hsa_.+|vero_.+|oly_.+|gad_.+|bsft_.+|hmb_.+|elq.*|_hs.+|__hs.+|mc_.+|wt_.+|ref_(src|source|url|campaign|medium|type)|fb_.+|ga_.+|_ga|_gl|_gac|fbclid|gclid|gclsrc|dclid|gbraid|wbraid|msclkid|twclid|ttclid|li_fat_id|irclickid|epik|yclid|_openstat|igshid|igsh|mibextid|si|rdt|share_id|source_caller|mkt_tok|srsltid|cmpid|campaignid|adgroupid|ad_id|adid|s_cid|sc_cid|xtor|trk|trkid|trkinfo|spm|scm|__cft__.*|__tn__|ss_source|ss_campaign_id|ml_subscriber.*)$/i
    /** Paramètres ambigus (« ref », « source », « feature »…) retirés seulement quand leur VALEUR est du pistage : « ?ref=share » part, « ?ref=main » reste. */
    readonly property var trackerValueRe: ({
        ref: /^(share|shared|link|web|app|ios|android|mobile|desktop|twitter|x|facebook|fb|instagram|whatsapp|telegram|email|mail|newsletter|social|homepage|home|footer|header|nav|navbar|sidebar|top|search|rss|copy|sharesheet|sharebutton)$/i,
        source: /^(share|shared|link|web|app|ios|android|mobile|newsletter|email|social|twitter|facebook|instagram|rss|copy)$/i,
        feature: /^(share|shared|youtu\.be|emb_.+|related|player_embedded|app_install)$/i,
        src: /^(share|link|newsletter|email|social|twitter|facebook)$/i,
        origin: /^(share|link|newsletter|email|social)$/i
    })
    /** Vrai pendant 1 copie : le lien vient d'être nettoyé (titre de la carte). */
    property bool cleaned: false
    /** Paramètres de pistage propres à un site (hôte → expression). */
    readonly property var siteTrackerRe: [
        [/(^|\.)(x|twitter)\.com$/i, /^(s|t|a)$/],
        [/(^|\.)(youtube\.com|youtu\.be)$/i, /^(feature|pp|si)$/],
        [/(^|\.)amazon\.[a-z.]+$/i, /^(tag|psc|th|linkcode|linkid|keywords|qid|sr|crid|sprefix|dib|dib_tag|pd_rd_[a-z]+|pf_rd_[a-z]+|content-id|ref_?)$/i],
        [/(^|\.)(reddit\.com|redd\.it)$/i, /^(share_id|rdt|ref|ref_source)$/i],
        [/(^|\.)(linkedin\.com)$/i, /^(trk|trackingid|originalsubdomain|refid|lipi)$/i],
        [/(^|\.)(instagram\.com|facebook\.com|fb\.com)$/i, /^(igsh|igshid|mibextid|fbclid|__cft__|__tn__|ref)$/i]
    ]
    /** Lien de redirection (Google /url?q=, Facebook l.php?u=, YouTube /redirect, Steam, out.reddit…) : renvoie la vraie destination. */
    function unwrapRedirect(u) {
        var m = /^https?:\/\/([^\/?#]+)(\/[^?#]*)?\?([^#]*)/i.exec(u);
        if (!m) return u;
        var host = m[1].toLowerCase(), path = m[2] || "", keys = null;
        if (/(^|\.)google\.[a-z.]+$/.test(host) && path === "/url") keys = ["q", "url"];
        else if (/^(l|lm)\.facebook\.com$/.test(host) && path.indexOf("/l.php") === 0) keys = ["u"];
        else if (/(^|\.)youtube\.com$/.test(host) && path === "/redirect") keys = ["q"];
        else if (/(^|\.)steamcommunity\.com$/.test(host) && path.indexOf("/linkfilter") === 0) keys = ["u", "url"];
        else if (host === "out.reddit.com") keys = ["url"];
        else if (/(^|\.)linkedin\.com$/.test(host) && path.indexOf("/safety/go") === 0) keys = ["url"];
        if (!keys) return u;
        var parts = m[3].split("&");
        for (var i = 0; i < parts.length; i++) {
            var eq = parts[i].indexOf("=");
            if (eq < 0 || keys.indexOf(parts[i].slice(0, eq)) < 0) continue;
            try {
                var d = decodeURIComponent(parts[i].slice(eq + 1).replace(/\+/g, " "));
                if (/^https?:\/\//i.test(d)) return d;
            } catch (e) {}
        }
        return u;
    }
    function cleanUrl(u) {
        u = root.unwrapRedirect(u);
        var m = u.match(/^([^?#]*)(\?[^#]*)?(#.*)?$/);
        if (!m) return u;
        var host = (m[1].replace(/^[a-z]+:\/\//i, "").split("/")[0] || "").replace(/:\d+$/, "").replace(/^[^@]*@/, "");
        var site = null;
        for (var i = 0; i < root.siteTrackerRe.length; i++)
            if (root.siteTrackerRe[i][0].test(host)) site = root.siteTrackerRe[i][1];
        var path = m[1];
        // Amazon : « /ref=sr_1_3 » en fin de chemin est du pistage.
        if (/(^|\.)amazon\.[a-z.]+$/i.test(host)) path = path.replace(/\/ref=[^\/?#]*/i, "");
        if (!m[2]) return path + (m[3] || "");
        var kept = m[2].slice(1).split("&").filter(function (kv) {
            var eq = kv.indexOf("="), k = eq < 0 ? kv : kv.slice(0, eq), v = eq < 0 ? "" : kv.slice(eq + 1), dk = k, dv = v;
            try { dk = decodeURIComponent(k); } catch (e) {}
            try { dv = decodeURIComponent(v.replace(/\+/g, " ")); } catch (e) {}
            if (!k.length || root.trackerRe.test(dk) || (site && site.test(dk))) return false;
            var vr = root.trackerValueRe[dk.toLowerCase()];
            return !(vr && vr.test(dv));
        });
        return path + (kept.length ? "?" + kept.join("&") : "") + (m[3] || "");
    }

    /** Ouvre le lien dans un nouvel onglet du navigateur choisi sur la carte. */
    function openUrl(browser) {
        if (browser === "auto") root.openUrlSmart(value); else root.openUrlWith(browser, value);
        close();
    }
    /** Firefox s'il est déjà ouvert (nouvel onglet), sinon Brave. */
    function openUrlSmart(url) {
        Quickshell.execDetached(["sh", "-c",
            "export PATH=\"$HOME/.local/bin:$PATH\"; "
            + "if hyprctl -j clients 2>/dev/null | jq -e 'any(.[]?; ((.class // \"\")|ascii_downcase)==\"firefox\")' >/dev/null 2>&1; "
            + "then firefox --new-tab \"$1\"; else brave-origin \"$1\"; fi",
            "sh", url]);
    }
    function openUrlWith(browser, url) {
        Quickshell.execDetached(browser === "brave" ? ["brave-origin", url] : ["firefox", "--new-tab", url]);
    }
    function ping() {
        pingResult = "…";
        pingProc.running = true;
    }
    function ssh() {
        Quickshell.execDetached(["kitty", "-e", "ssh", value.split(":")[0]]);
        close();
    }

    Process {
        id: watch
        running: true
        // Une ligne par copie : « mots<TAB>caractères<TAB>lignes<TAB>début du texte »
        // (comptés sur tout le texte), ou « @@pwm » pour ce que marque un gestionnaire
        // de mots de passe (le texte n'est jamais lu).
        command: ["wl-paste", "--type", "text", "--watch", "sh", "-c",
            "if wl-paste --list-types 2>/dev/null | grep -q passwordManagerHint; then echo @@pwm; "
            + "else f=$(mktemp); cat > \"$f\"; printf '%s\\t%s\\t%s\\t' \"$(wc -w < \"$f\")\" \"$(wc -m < \"$f\")\" \"$(grep -c . \"$f\")\"; "
            + "head -c 2048 \"$f\" | tr '\\n\\r\\t' '   '; echo; rm -f \"$f\"; fi"]
        stdout: SplitParser {
            onRead: function (raw) {
                root.clipChanged();
                if (Date.now() - root.startedMs < 1500)
                    return;
                // Une copie plus récente que le secret : on ne videra plus le presse-papier.
                if (ttlAnim.running && Date.now() - root.ocrCopyMs > 1500 && raw !== "@@pwm")
                    root.secretSuperseded = true;
                if (raw === "@@pwm") {
                    root.armSecret("mot de passe", "");
                    root.secretPrefix = "";
                    return;
                }
                // Texte copié par l'OCR de la carte image : pas de nouvelle carte.
                if (Date.now() - root.ocrCopyMs < 1500)
                    return;
                var parts = raw.split("\t");
                var line = parts.length >= 4 ? parts.slice(3).join("\t") : raw;
                var nw = parts.length >= 4 ? parseInt(parts[0]) || 0 : 0;
                var nc = parts.length >= 4 ? parseInt(parts[1]) || 0 : 0;
                var nl = parts.length >= 4 ? parseInt(parts[2]) || 0 : 1;
                var k = root.classify(line, nl);
                if (!k && nw >= 4)
                    k = "text";
                root.words = nw;
                root.chars = nc;
                var v = line.trim();
                if (k === "secret") {
                    root.armSecret(root.secretKind(v), v);
                    return;
                }
                if (k === "url") {
                    var c = root.cleanUrl(v);
                    if (c !== v) {
                        // Remplace d'office le lien copié par sa version propre (sans traqueurs) ;
                        // la nouvelle copie repasse ici (déjà propre) et ouvre la carte.
                        // + retire de l'historique la version avec traqueurs.
                        Quickshell.execDetached(["sh", "-c",
                            "cliphist list | awk -F'\\t' -v r=\"$1\" '$2==r' | cliphist delete; printf '%s' \"$0\" | wl-copy",
                            c, v]);
                        root.cleaned = true;
                        return;
                    }
                }
                if (!k || ScreenShare.active || root.cardKinds.indexOf(k) < 0)
                    return;
                root.show(k, v);
            }
        }
        onRunningChanged: if (running) root.startedMs = Date.now()
        onExited: rewatch.start()
    }

    /** Prépare l'état propre au type de carte puis l'ouvre. */
    function show(k, v) {
        root.kind = k;
        root.value = v;
        root.pingResult = "";
        root.armed = false;
        root.qbState = "";
        root.dateAdded = false;
        root.dateInfo = null;
        root.ocrState = "";
        var ttl = 6000;
        if (k === "url") {
            // Lien : sans action au bout de 3 s la carte se range, la copie reste dans le presse-papier (et l'historique).
            ttl = 3000;
        } else if (k === "command") {
            root.dangerous = root.isDangerous(root.command);
        } else if (k === "magnet") {
            var dn = /[?&]dn=([^&]+)/.exec(v);
            var name = "";
            if (dn) { try { name = decodeURIComponent(dn[1].replace(/\+/g, " ")); } catch (e) { name = dn[1]; } }
            root.magnetName = name || (v.indexOf("magnet:") === 0 ? "Magnet · " + (/btih:([a-z0-9]+)/i.exec(v) || ["", ""])[1].slice(0, 10) + "…" : root.urlHost);
        } else if (k === "date") {
            root.dateInfo = root.parseDate(v);
            ttl = 9000;
        } else if (k === "secret") {
            ttl = root.secretTtl;
            root.secretDone = false;
        }
        root.open = true;
        hideTimer.interval = ttl;
        hideTimer.restart();
        cleanedReset.restart();
    }

    // ── Image copiée (hors captures d'écran, qui ont leur propre aperçu)
    Process {
        id: imgWatch
        running: true
        command: ["wl-paste", "--type", "image", "--watch", "sh", "-c",
            // Une copie de TEXTE qui propose aussi une image (rendu de la sélection : navigateur, Electron, PDF…)
            // n'est pas une image copiée : on ne propose pas « Extraire le texte ».
            "if wl-paste --list-types 2>/dev/null | grep -qiE '^(text/plain|utf8_string|string$)'; then echo @@text; exit 0; fi; "
            // Presse-papier vidé (une appli qui se ferme ou qui efface sa copie) : wl-paste lance quand même la commande avec une
            // entrée vide, ce qui affichait une carte « image » de 0 octet. On n'annonce que de vraies données d'image.
            + "f=$(mktemp); cat > \"$f\"; "
            + "if [ ! -s \"$f\" ] || ! file -b --mime-type \"$f\" | grep -q '^image/'; then rm -f \"$f\"; echo @@none; exit 0; fi; "
            + "printf '%s\\t%s\\n' \"$(stat -c %s \"$f\")\" "
            + "\"$(file -b \"$f\" | grep -oE '[0-9]+ x [0-9]+' | head -1 | tr -d ' ')\"; rm -f \"$f\""]
        stdout: SplitParser {
            onRead: function (raw) {
                root.clipChanged();
                if (Date.now() - root.imgStartedMs < 1500)
                    return;
                if (raw.indexOf("@@") === 0)   // @@text : copie de texte ; @@none : presse-papier vidé ou données qui ne sont pas une image
                    return;
                if (ttlAnim.running)
                    root.secretSuperseded = true;
                var p = raw.split("\t");
                root.imgBytes = parseInt(p[0]) || 0;
                root.imgDims = (p[1] || "").replace("x", "×");
                imgDelay.restart();
            }
        }
        onRunningChanged: if (running) root.imgStartedMs = Date.now()
        onExited: imgRewatch.start()
    }
    property real imgStartedMs: 0
    Timer { id: imgRewatch; interval: 5000; onTriggered: imgWatch.running = true }
    // Laisse le temps à l'aperçu de capture de s'ouvrir : s'il l'est, pas de seconde carte.
    Timer {
        id: imgDelay
        interval: 700
        onTriggered: if (!Shot.previewOpen && !ScreenShare.active) root.show("image", "")
    }
    Timer { id: rewatch; interval: 5000; onTriggered: watch.running = true }
    Timer { id: cleanedReset; interval: 6500; onTriggered: root.cleaned = false }

    Process {
        id: pingProc
        command: ["sh", "-c", "ping -c 3 -W 1 -q \"$0\" | awk -F/ '/^rtt|^round-trip/ {printf \"%.0f ms\", $5; f=1} END {if (!f) print \"injoignable\"}'",
            root.value.split(":")[0]]
        stdout: StdioCollector {
            onStreamFinished: { root.pingResult = this.text.trim() || "injoignable"; hideTimer.restart(); }
        }
    }

    Timer {
        id: hideTimer
        interval: 6000
        onTriggered: if (root.hovered || pingProc.running || qbProc.running || ocrProc.running) restart(); else root.open = false
    }
    Connections {
        target: ScreenShare
        function onActiveChanged() { if (ScreenShare.active) root.open = false; }
    }
}
