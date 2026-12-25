import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "dynamique-island/Singletons"
import "dynamique-island/components"

FreezeScreen {
    // --- UI DU CONTROLE SEGMENTE ---

    id: root

    property var activeScreen: null
    property var hyprlandMonitor: Hyprland.focusedMonitor
    property string tempPath
    // Mode par defaut : HYPRQUICKSHOT_MODE (region|window|screen|text), posé par
    // hyprquickshot-launch.sh quand un appelant le demande ; "region" sinon.
    // « text » : choisir une zone et copier le texte qu'elle contient (OCR), sans enregistrer d'image.
    property string mode: ["region", "window", "screen", "text"].indexOf(Quickshell.env("HYPRQUICKSHOT_MODE") || "") >= 0
        ? Quickshell.env("HYPRQUICKSHOT_MODE") : "region"
    /** Mode vidéo (HYPRQUICKSHOT_VIDEO=1, lancé par l'enregistreur de l'île) : même sélecteur de zone, mais la cible choisie part à
     *  l'enregistreur (ipc recordTarget) au lieu d'être capturée. Pas de mode Texte ; le dernier cadre (HYPRQUICKSHOT_LAST) est reposé. */
    readonly property bool video: Quickshell.env("HYPRQUICKSHOT_VIDEO") === "1"
    readonly property string videoLast: Quickshell.env("HYPRQUICKSHOT_LAST") || ""
    property bool lastPosed: false
    property string videoToken: ""
    property var modes: video ? ["region", "window", "screen"] : ["region", "window", "screen", "text"]

    /** Durées de l'outil : le réglage « Animations › rapide » de l'île ne l'accélère pas (ici on veut du doux) ; « lente » le ralentit
     *  et « mouvement réduit » le raccourcit. */
    function d(n) { return Flags.reduceMotion ? Math.round(n * 0.4) : Math.round(n * Math.max(1, Motion.mult)); }

    function resolveTargetMonitor(screenName) {
        const monitors = Hyprland.monitors.values;
        for (const monitor of monitors) {
            if (monitor && monitor.name === screenName)
                return monitor;
        }
        return Hyprland.focusedMonitor;
    }

    function saveScreenshot(x, y, width, height, screenName) {
        const targetMonitor = resolveTargetMonitor(screenName);
        if (!targetMonitor || !targetMonitor.lastIpcObject)
            return ;

        const scale = targetMonitor.scale || 1;
        const monitorX = targetMonitor.lastIpcObject.x;
        const monitorY = targetMonitor.lastIpcObject.y;
        let minX = monitorX;
        let minY = monitorY;

        for (const monitor of Hyprland.monitors.values) {
            if (!monitor || !monitor.lastIpcObject)
                continue;
            minX = Math.min(minX, monitor.lastIpcObject.x);
            minY = Math.min(minY, monitor.lastIpcObject.y);
        }

        const scaledX = Math.round((x + monitorX) * scale) - Math.round(minX * scale);
        const scaledY = Math.round((y + monitorY) * scale) - Math.round(minY * scale);
        const scaledWidth = Math.round(width * scale);
        const scaledHeight = Math.round(height * scale);
        const now = new Date();
        const timestamp = Qt.formatDateTime(now, "dd-MM-yyyy_HH-mm-ss");
        // Resout le dossier Images de l'utilisateur (compatible dossiers localises),
        // puis ecrit dans Screenshots/JJ-MM-AAAA (un dossier par jour, depuis le 24/12/2026), cree si besoin.
        const mkOutputVars = `
          pics="$HOME/Pictures";
          if command -v xdg-user-dir >/dev/null 2>&1; then
            pics="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")";
          fi;
          outdir="$pics/Screenshots/$(date +%d-%m-%Y)";
          if [ -n "$HYPRQUICKSHOT_OUTDIR" ]; then
            outdir="$HYPRQUICKSHOT_OUTDIR";
          elif [ -n "$HYPRQUICKFRAME_OUTDIR" ]; then
            outdir="$HYPRQUICKFRAME_OUTDIR";
          fi;
          mkdir -p "$outdir";
          outputPath="$outdir/capture-${timestamp}.png"
        `;
        const copyCommand = 'if [ "${HYPRQUICKSHOT_COPY:-1}" = "1" ] && command -v wl-copy >/dev/null 2>&1; then /home/your-user/.config/quickshell/dynamique-island/scripts/shot-copy.sh --type image/png < "$outputPath" || true; wl-copy --primary --type image/png < "$outputPath" || true; fi';
        // L'historique du presse-papiers est géré par CopyQ, qui surveille le
        // presse-papiers : le wl-copy de copyCommand ci-dessus suffit à y faire
        // entrer la capture. Les anciens scripts maison ont été supprimés.
        // 'true' garde la syntaxe shell valide dans les gabarits qui
        // interpolent ${historyCommand}.
        const historyCommand = 'true';
        // Aperçu de l'île (Copier / Annoter / Flouter / Supprimer) : la capture
        // est publiée dans island-shot.json, que l'île surveille. Il remplace
        // la notification. HYPRQUICKSHOT_PUBLISH=0 le coupe.
        const publishCommand = 'if [ "${HYPRQUICKSHOT_PUBLISH:-1}" = "1" ] && command -v jq >/dev/null 2>&1; then st_dir="${XDG_STATE_HOME:-$HOME/.local/state}"; mkdir -p "$st_dir"; w=$((' + Math.round(root.arriveAt) + ' - $(date +%s%3N))); [ "$w" -gt 0 ] && [ "$w" -lt 3000 ] && sleep "$(printf \'%d.%03d\' $((w / 1000)) $((w % 1000)))"; jq -cn --arg p "$outputPath" --arg m "$(hyprctl -j monitors | jq -r \'.[] | select(.focused) | .name\' | head -1)" --arg t "$(date +%s%3N)" \'{path: $p, mon: $m, ts: $t}\' > "$st_dir/island-shot.json.tmp" && mv -f "$st_dir/island-shot.json.tmp" "$st_dir/island-shot.json"; fi';
        const notifyCommand = publishCommand + '; if [ "${HYPRQUICKSHOT_PUBLISH:-1}" != "1" ] && [ "${HYPRQUICKSHOT_NOTIFY:-1}" = "1" ] && command -v notify-send >/dev/null 2>&1; then notify-send -a "HyprQuickShot" -i "$outputPath" -h string:image-path:"$outputPath" "Capture enregistrée" "Enregistrée dans : $outputPath" || true; fi';
        // Commandes
        // Mode Texte : la zone est lue par tesseract (island-shot.sh text), le texte va au presse-papiers ; aucune image enregistrée.
        const textCommand = `img="$(mktemp --suffix=.png)"; magick "${tempPath}" -crop ${scaledWidth}x${scaledHeight}+${scaledX}+${scaledY} +repage -filter Lanczos -resize 200% "$img" && "$HOME/.config/Scripts/system/ile/island-shot.sh" text "$img"; rm -f "$img" "${tempPath}"`;
        // island-shot.sh post : habillage « beau » des captures de fenêtre (Réglages › Captures), sans effet sinon.
        const defaultCommand = `${mkOutputVars}magick "${tempPath}" -crop ${scaledWidth}x${scaledHeight}+${scaledX}+${scaledY} +repage +repage -define png:compression-level=1 "$outputPath" && "$HOME/.config/Scripts/system/ile/island-shot.sh" post "$outputPath" "${root.mode}" && { ${copyCommand}; ${historyCommand}; ${notifyCommand}; } ; rm -f "${tempPath}"`;
        screenshotProcess.command = ["sh", "-c", root.mode === "text" ? textCommand : defaultCommand];
        screenshotProcess.running = true;
    }

    /**
     * Minuteur avant capture : HYPRQUICKSHOT_DELAY (secondes), positionné par
     * la variante de raccourci qui a lancé cet outil (voir keybindings.lua).
     * Le grab (grim) n'a lieu qu'une fois le compte à rebours écoulé — la
     * fenêtre reste invisible (donc totalement transparente aux clics/clavier,
     * comme avant `showTimer`) pendant l'attente, pour laisser l'écran
     * normalement utilisable le temps de préparer ce qu'on veut capturer.
     * Le compte à rebours est signalé par une notification qui se met à jour
     * chaque seconde (même tag dunst, donc une seule bulle qui décompte).
     */
    property int shotDelay: {
        const raw = parseInt(Quickshell.env("HYPRQUICKSHOT_DELAY") || "0", 10);
        return isNaN(raw) ? 0 : Math.max(0, raw);
    }
    property int delayRemaining: shotDelay

    function grabNow() {
        const timestamp = Date.now();
        // PPM (non compressé) : grim encodait ce fichier temporaire en PNG, soit ~2,6 s avant que l'outil s'affiche ;
        // en PPM c'est ~0,07 s. ImageMagick relit le PPM tel quel pour le recadrage final (le PNG final reste un PNG).
        const path = Quickshell.cachePath(`capture-${timestamp}.ppm`);
        tempPath = path;
        // Curseur dans la capture : Réglages › Captures.
        captureProcess.command = Flags.shotCursor ? ["grim", "-c", "-t", "ppm", path] : ["grim", "-t", "ppm", path];
        captureProcess.running = true;
    }

    function announceDelay() {
        delayNoteProc.command = root.delayRemaining > 0
            ? ["notify-send", "-a", "HyprQuickShot", "-h", "string:x-dunst-stack-tag:hyprquickshot-delay",
               "-t", "1200", "Capture dans " + root.delayRemaining + "s…", "Prépare ton écran."]
            : ["notify-send", "-a", "HyprQuickShot", "-h", "string:x-dunst-stack-tag:hyprquickshot-delay",
               "-t", "1200", "📸"];
        delayNoteProc.running = true;
    }

    function tickDelay() {
        root.delayRemaining -= 1;
        root.announceDelay();
        if (root.delayRemaining <= 0) {
            delayTimer.stop();
            root.grabNow();
        }
    }

    Timer {
        id: delayTimer
        interval: 1000
        repeat: true
        onTriggered: root.tickDelay()
    }

    Process { id: delayNoteProc; running: false }

    visible: false
    targetScreen: activeScreen
    /** Apparition naturelle : l'assombrissement (fade) et la barre de modes (barIn) arrivent ensemble, sans retard ni mise à
     *  l'échelle ; la barre ne fait que se poser de quelques pixels, sur la même courbe que les cartes de l'île. */
    property real fade: 0
    property real barIn: 0
    /** 1 = interface visible ; descend à 0 au moment de la capture : l'assombrissement s'efface autour de la zone. */
    property real chrome: 1
    property bool closing: false
    property bool shooting: false
    // L'apparition ne démarre qu'une fois l'image figée reçue (voir FreezeScreen.qml) ; filet de 600 ms si elle tardait.
    property bool fadeStarted: false
    function startFade() {
        if (fadeStarted)
            return;
        fadeStarted = true;
        fadeIn.restart();
        poseLast();
    }
    /** Mode vidéo : repose le cadre du dernier enregistrement (s'il tient sur cet écran), prêt à valider avec Entrée. */
    function poseLast() {
        if (!video)
            return;
        const m = videoLast.match(/^(\d+)x(\d+)\+(\d+)\+(\d+)$/);
        const sc = root.activeScreen || root.targetScreen;
        const mon = resolveTargetMonitor(sc ? sc.name : "");
        if (!m || !sc || !mon || !mon.lastIpcObject)
            return;
        const w = parseInt(m[1]), h = parseInt(m[2]);
        const lx = parseInt(m[3]) - mon.lastIpcObject.x, ly = parseInt(m[4]) - mon.lastIpcObject.y;
        if (w < 8 || h < 8 || lx < 0 || ly < 0 || lx + w > sc.width + 1 || ly + h > sc.height + 1)
            return;
        regionSelector.setRect(lx, ly, w, h);
        regionSelector.editing = true;
        lastPosed = true;
    }
    /** Mode vidéo : la cible (écran entier = son nom, sinon « LxH+X+Y » en coordonnées globales) part à l'enregistreur après la fermeture. */
    function recordPick(x, y, width, height, screenName) {
        const sc = root.activeScreen || root.targetScreen;
        const mon = resolveTargetMonitor(screenName);
        if (!sc || !mon || !mon.lastIpcObject)
            return;
        const full = x <= 0 && y <= 0 && width >= sc.width - 1 && height >= sc.height - 1;
        videoToken = full ? mon.name : (Math.round(width) + "x" + Math.round(height) + "+" + Math.round(mon.lastIpcObject.x + x) + "+" + Math.round(mon.lastIpcObject.y + y));
        closing = true;
        fadeOut.restart();
    }
    readonly property bool frozenReady: root.frozenView.hasContent
    onFrozenReadyChanged: if (frozenReady) startFade()
    onVisibleChanged: if (visible) fallbackTimer.start()
    Timer { id: fallbackTimer; interval: 600; onTriggered: root.startFade() }
    ParallelAnimation {
        id: fadeIn
        NumberAnimation { target: root; property: "fade"; from: 0; to: 1; duration: root.d(170); easing.type: Easing.OutCubic }
        NumberAnimation {
            target: root; property: "barIn"; from: 0; to: 1; duration: root.d(280)
            easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1]
        }
    }
    Component.onCompleted: {
        if (root.shotDelay > 0) {
            root.announceDelay();
            delayTimer.start();
        } else {
            root.grabNow();
        }
    }

    Process {
        id: captureProcess

        running: false
        onExited: showTimer.start()
    }

    Connections {
        function onFocusedMonitorChanged() {
            const monitor = Hyprland.focusedMonitor;
            if (!monitor)
                return ;

            for (const screen of Quickshell.screens) {
                if (screen.name === monitor.name)
                    activeScreen = screen;

            }
        }

        target: Hyprland
        enabled: activeScreen === null
    }

    Shortcut {
        sequence: "Escape"
        // Échap ferme TOUJOURS l'outil, même avec un cadre en cours de tracé ou posé (avant : il fallait l'appuyer deux fois).
        onActivated: () => {
            regionSelector.reset();
            root.cancel();
        }
    }

    Shortcut {
        sequence: "r"
        enabled: !root.shooting && !root.closing
        onActivated: root.mode = "region"
    }

    Shortcut {
        sequence: "w"
        enabled: !root.shooting && !root.closing
        onActivated: root.mode = "window"
    }

    Shortcut {
        sequence: "t"
        enabled: !root.video && !root.shooting && !root.closing
        onActivated: root.mode = "text"
    }

    Shortcut {
        sequence: "s"
        enabled: !root.shooting && !root.closing
        onActivated: {
            root.mode = "screen";
            const target = root.targetScreen || Quickshell.screens[0];
            if (!target)
                return ;

            root.shoot(0, 0, target.width, target.height, target.name);
        }
    }

    Timer {
        id: showTimer

        interval: 50
        running: false
        repeat: false
        onTriggered: root.visible = true
    }

    Process {
        id: screenshotProcess

        running: false
        onExited: () => {
            root.procDone = true;
            root.maybeQuit();
        }

        stdout: StdioCollector {
            onStreamFinished: console.log(this.text)
        }

        stderr: StdioCollector {
            onStreamFinished: console.log(this.text)
        }

    }

    HyprQuickShotRegionSelector {
        id: regionSelector

        visible: mode === "region" || mode === "text"
        opacity: root.fade * root.chrome
        anchors.fill: parent
        sourceView: root.frozenView
        monitor: root.hyprlandMonitor
        dimOpacity: 0.3
        borderRadius: 10
        outlineThickness: 2
        onRegionSelected: (x, y, width, height) => {
            const screenName = root.activeScreen ? root.activeScreen.name : "";
            root.shoot(x, y, width, height, screenName);
        }
    }

    HyprQuickShotWindowSelector {
        id: windowSelector

        visible: mode === "window"
        opacity: root.fade * root.chrome
        anchors.fill: parent
        sourceView: root.frozenView
        monitor: root.hyprlandMonitor
        dimOpacity: 0.3
        borderRadius: 10
        outlineThickness: 2
        onRegionSelected: (x, y, width, height) => {
            const screenName = root.activeScreen ? root.activeScreen.name : "";
            root.shoot(x, y, width, height, screenName);
        }
    }

    /**
     * Prise de vue. La capture part tout de suite (elle est découpée dans l'image figée : rien de ce qui suit n'y apparaît) et la
     * fenêtre reste le temps d'une courte chorégraphie : éclat doux sur la zone, anneau qui s'écarte, l'assombrissement et la
     * barre qui s'effacent, puis la zone se détache, rétrécit et glisse vers l'île, où la carte d'aperçu prend le relais.
     * On ne quitte qu'une fois la chorégraphie ET l'enregistrement du fichier terminés.
     */
    property rect shotRect: Qt.rect(0, 0, 0, 0)
    property bool animDone: true
    property bool procDone: true
    /** Instant (ms) où la vignette entre dans l'île : la publication de la capture l'attend. */
    property double arriveAt: 0
    function maybeQuit() {
        if (!(animDone && procDone) || handingOff)
            return;
        if (root.mode === "text") {
            Qt.quit();
            return;
        }
        // La carte de l'île met un instant à apparaître : la vignette reste, puis se fond dans la carte.
        handingOff = true;
        handoff.start();
    }
    property bool handingOff: false
    SequentialAnimation {
        id: handoff
        PauseAnimation { duration: root.d(170) }
        NumberAnimation { target: flyer; property: "hand"; to: 0; duration: root.d(240); easing.type: Easing.InOutQuad }
        ScriptAction { script: Qt.quit() }
    }
    // Géométrie de l'île au repos sur cet écran (mêmes formules que Pill / shell) : la vignette monte jusque dedans.
    readonly property string islandScreen: activeScreen ? activeScreen.name : ""
    readonly property real islandS: (activeScreen ? activeScreen.height / 1080 : 1) * Flags.scaleFor(islandScreen)
    readonly property real islandH: 38 * islandS
    readonly property real islandCy: (Flags.mainDisplay === "stripmin" ? 0 : 8 * Flags.gapFor(islandScreen) * islandS) + islandH / 2
    function shoot(x, y, width, height, screenName) {
        if (shooting || closing || width <= 0 || height <= 0)
            return;
        if (video) {
            recordPick(x, y, width, height, screenName);
            return;
        }
        shooting = true;
        animDone = false;
        procDone = false;
        shotRect = Qt.rect(x, y, width, height);
        arriveAt = Date.now() + d(700);
        // Taille d'arrivée de la vignette : elle tient dans l'île au repos, jamais agrandie.
        const k = Math.min(1, (islandH - 10 * islandS) / height, 120 * islandS / width);
        flyer.tw = width * k;
        flyer.th = height * k;
        saveScreenshot(x, y, width, height, screenName);
        if (!screenshotProcess.running)
            procDone = true;
        snapAnim.restart();
    }
    // Filet de sécurité : jamais d'écran figé qui reste si quelque chose se bloque.
    Timer { interval: 15000; running: root.shooting; onTriggered: Qt.quit() }

    // Vignette de la zone capturée (même image que l'écran figé), qui part vers l'île.
    ClippingRectangle {
        id: flyer
        z: 99
        property real ps: 0   // progression de la taille
        property real pm: 0   // progression du déplacement (légèrement en retard : trajectoire en arc)
        property real tw: 200
        property real th: 120
        readonly property real scx: root.shotRect.x + root.shotRect.width / 2
        readonly property real scy: root.shotRect.y + root.shotRect.height / 2
        readonly property real cx: scx + (root.width / 2 - scx) * (1 - Math.pow(1 - pm, 1.9))
        readonly property real cy: scy + (root.islandCy - scy) * pm
        visible: (ps > 0 || pm > 0) && root.mode !== "text"
        width: root.shotRect.width > 0 ? root.shotRect.width * Math.pow(tw / root.shotRect.width, ps) : 0
        height: root.shotRect.height > 0 ? root.shotRect.height * Math.pow(th / root.shotRect.height, ps) : 0
        x: cx - width / 2
        y: cy - height / 2
        radius: 10 + (Math.max(0, height / 2 - 2) - 10) * ps
        color: "transparent"
        // Entrée dans l'île : sur la fin du trajet la vignette s'y fond.
        property real hand: 1
        opacity: hand * Math.min(1, (1 - pm) / 0.07)
        scale: 0.94 + 0.06 * hand
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55 * (1 - flyer.pm * flyer.pm))
            shadowBlur: 0.9
            shadowVerticalOffset: 6 + 12 * Math.sin(Math.PI * flyer.pm)
        }
        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.frozenView
            sourceRect: root.shotRect
            live: true
        }
        // Reflet du verre : liseré clair sur tout le bord, plus net en haut (comme la vignette de la carte).
        Rectangle {
            anchors.fill: parent
            radius: flyer.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.22)
        }
        GlassHighlight {}
        GlassRim { radius: flyer.radius }
    }
    // Éclat doux sur la zone : voile à l'accent (clair), pas de blanc franc.
    Rectangle {
        id: flash
        z: 100
        x: root.shotRect.x
        y: root.shotRect.y
        width: root.shotRect.width
        height: root.shotRect.height
        radius: 10
        color: Qt.lighter(Dyn.primary, 1.7)
        opacity: 0
    }
    // Lueur qui suit le contour de la zone : liseré d'accent avec halo, qui s'écarte en s'estompant.
    Rectangle {
        id: ring
        z: 101
        property real grow: 0
        x: root.shotRect.x - grow
        y: root.shotRect.y - grow
        width: root.shotRect.width + 2 * grow
        height: root.shotRect.height + 2 * grow
        radius: 10 + grow
        color: "transparent"
        border.width: 2
        border.color: Qt.lighter(Dyn.primary, 1.35)
        opacity: 0
        layer.enabled: opacity > 0
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Dyn.primary
            shadowBlur: 1.0
            shadowOpacity: 0.9
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }
    }
    ParallelAnimation {
        id: snapAnim
        onFinished: {
            root.animDone = true;
            root.maybeQuit();
        }
        // éclat
        SequentialAnimation {
            NumberAnimation { target: flash; property: "opacity"; from: 0; to: 0.30; duration: root.d(70); easing.type: Easing.OutQuad }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: root.d(320); easing.type: Easing.OutCubic }
        }
        // anneau
        NumberAnimation { target: ring; property: "grow"; from: 0; to: 22; duration: root.d(480); easing.type: Easing.OutCubic }
        SequentialAnimation {
            NumberAnimation { target: ring; property: "opacity"; from: 0; to: 0.9; duration: root.d(60) }
            NumberAnimation { target: ring; property: "opacity"; to: 0; duration: root.d(420); easing.type: Easing.OutQuad }
        }
        // interface qui s'efface (assombrissement, sélecteur, barre)
        SequentialAnimation {
            PauseAnimation { duration: root.d(50) }
            NumberAnimation { target: root; property: "chrome"; to: 0; duration: root.d(320); easing.type: Easing.InOutQuad }
        }
        // l'écran figé s'efface : l'île en dessous est de nouveau visible en direct et s'ouvre à l'arrivée de la vignette
        // (la vignette garde son image : l'opacité de la source ne touche pas sa copie)
        SequentialAnimation {
            PauseAnimation { duration: root.d(110) }
            NumberAnimation { target: root.frozenView; property: "opacity"; to: 0; duration: root.d(220); easing.type: Easing.InOutQuad }
        }
        // la zone s'envole vers l'île (instantané en mode Texte : rien à montrer)
        SequentialAnimation {
            PauseAnimation { duration: root.d(110) }
            ParallelAnimation {
                NumberAnimation {
                    target: flyer; property: "ps"; from: 0; to: 1; duration: root.mode === "text" ? 1 : root.d(620)
                    easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0, 0.3, 1, 1, 1]
                }
                NumberAnimation {
                    target: flyer; property: "pm"; from: 0; to: 1; duration: root.mode === "text" ? 1 : root.d(680)
                    easing.type: Easing.BezierSpline; easing.bezierCurve: [0.45, 0, 0.25, 1, 1, 1]
                }
            }
        }
    }

    /** Fermeture sans capture (Échap) : la barre redescend en se refermant, puis l'assombrissement se retire doucement, puis on quitte. */
    function cancel() {
        if (closing || shooting)
            return;
        closing = true;
        fadeOut.restart();
    }
    SequentialAnimation {
        id: fadeOut
        ParallelAnimation {
            NumberAnimation { target: root; property: "barIn"; to: 0; duration: root.d(200); easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "fade"; to: 0; duration: root.d(240); easing.type: Easing.InOutQuad }
        }
        ScriptAction {
            script: {
                Quickshell.execDetached(["rm", root.tempPath]);
                if (root.video) {
                    // L'écran figé est déjà effacé : l'enregistreur peut compter puis filmer sans voile.
                    const ipc = ["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island"];
                    Quickshell.execDetached(root.videoToken.length > 0 ? ipc.concat(["recordTarget", root.videoToken]) : ipc.concat(["recordAbort"]));
                }
                Qt.quit();
            }
        }
    }

    /**
     * Barre de mode : icônes seules (Zone, Fenêtre, Écran, Texte), mêmes jetons que le dock
     * (Ui.cardGlass*, Ui.edge, pastille Dyn.primaryContainer). Les touches R, W, S, T et Échap restent actives.
     */
    Rectangle {
        id: segmentedControl

        readonly property real s: 1

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 60
        // Entrée : la barre se pose de quelques pixels en se fondant ; à la capture ou à Échap elle redescend un peu.
        opacity: root.barIn * root.chrome
        transform: Translate { y: (1 - root.barIn) * 10 + (1 - root.chrome) * 16 }
        readonly property real seg: 58
        height: 66
        width: seg * root.modes.length + 8
        radius: height / 2
        // Verre un peu plus clair que le fond pour rester visible sur une page sombre, liseré net.
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.tint(Qt.alpha(Ui.cardGlassTop, 0.97), Qt.rgba(1, 1, 1, 0.08)) }
            GradientStop { position: 1.0; color: Qt.tint(Qt.alpha(Ui.cardGlassBot, 0.97), Qt.rgba(1, 1, 1, 0.05)) }
        }
        border.color: Qt.rgba(1, 1, 1, 0.26)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.5)
            shadowBlur: 0.7
            shadowVerticalOffset: 5
        }

        GlassHighlight {}

        Rectangle {
            id: innerFrame
            anchors.fill: parent
            anchors.margins: 1.5
            radius: parent.radius
            color: "transparent"
            border.width: 1
            border.color: Theme.frameBorder
        }

        // La pilule d'accent : elle s'étire en passant d'une icône à l'autre (le bord d'attaque part vite, l'autre suit), puis se reforme.
        Rectangle {
            id: highlight

            readonly property int idx: root.modes.indexOf(root.mode)
            property bool movingRight: true
            property real edgeL: 4 + idx * segmentedControl.seg
            property real edgeR: 4 + (idx + 1) * segmentedControl.seg
            onIdxChanged: {
                const l = 4 + idx * segmentedControl.seg;
                movingRight = l > edgeL;
                edgeL = l;
                edgeR = l + segmentedControl.seg;
            }

            height: parent.height - 8
            y: 4
            x: edgeL
            width: edgeR - edgeL
            radius: height / 2
            color: Dyn.primary

            Behavior on edgeL {
                NumberAnimation {
                    duration: root.d(highlight.movingRight ? 380 : 190)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1]
                }
            }
            Behavior on edgeR {
                NumberAnimation {
                    duration: root.d(highlight.movingRight ? 190 : 380)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1]
                }
            }
        }

        Row {
            anchors.fill: parent
            anchors.margins: 4

            Repeater {
                model: root.modes

                Item {
                    id: segItem
                    required property string modelData
                    readonly property bool active: root.mode === modelData
                    readonly property string glyph: modelData === "region" ? "scaling"
                        : (modelData === "window" ? "app-window" : (modelData === "text" ? "type" : "monitor"))

                    width: segmentedControl.seg
                    height: segmentedControl.height - 8

                    MouseArea {
                        id: segArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.mode = segItem.modelData;
                            if (segItem.modelData === "screen") {
                                const target = root.targetScreen || Quickshell.screens[0];
                                if (!target)
                                    return ;

                                root.shoot(0, 0, target.width, target.height, target.name);
                            }
                        }
                    }

                    // Survol : disque tonal discret sous l'icône (comme les boutons ronds de l'île).
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Ui.tonal
                        opacity: segArea.containsMouse && !segItem.active ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }

                    // Contour quand l'icône est au repos, tracé plein quand elle est active : fondu enchaîné entre les deux.
                    property real act: active ? 1 : 0
                    Behavior on act { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    readonly property color iconColor: active ? Qt.darker(Dyn.primary, 6) : (segArea.containsMouse ? Theme.cream : Qt.alpha(Theme.cream, 0.88))

                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        name: segItem.glyph
                        stroke: 2.1
                        opacity: 1 - segItem.act
                        color: segItem.iconColor
                        scale: segArea.pressed ? 0.88 : 1
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 160 } }
                    }
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        name: segItem.glyph
                        forceMaterial: true
                        opacity: segItem.act
                        color: segItem.iconColor
                        scale: segArea.pressed ? 0.88 : 1
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 160 } }
                    }
                }
            }
        }
    }

}
