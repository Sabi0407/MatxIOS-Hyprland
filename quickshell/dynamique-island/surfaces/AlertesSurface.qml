pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * 鈴 ALERTES (centre de l'île) : ce qui ne va pas dans le homelab sans ouvrir de navigateur : un seul bloc « Homelab »
 * (services qui ne répondent pas, serveurs sans contrôle SSH ou à mettre à jour : un problème par machine), et les derniers
 * messages Gotify (croix = supprimer, corbeille = tout effacer). Lire Gotify demande un jeton CLIENT (Gotify › Clients), à placer dans
 * ~/.config/homelab/gotify-client.token : sans lui, une ligne l'explique.
 */
SettingsSurface {
    id: root

    backSurface: ""
    implicitHeight: content.implicitHeight + 6 * root.s

    property var gotify: ({ configured: false, messages: [] })

    /** Machines en défaut : service qui ne répond pas (sondes HomelabHealth) ou serveur sans contrôle SSH (Homelab), fusionnés par adresse IP. */
    readonly property var problems: {
        var out = [];
        var byIp = {};
        var sv = Homelab.servers || [];
        for (var i = 0; i < sv.length; i++) byIp[sv[i].host] = sv[i];
        var hs = HomelabHealth.reachable ? HomelabHealth.services : [];
        var seen = {};
        for (var j = 0; j < hs.length; j++) {
            seen[hs[j].ip] = true;
            if (!hs[j].up) out.push({ name: hs[j].name, ip: hs[j].ip, kind: "down" });
            else if (byIp[hs[j].ip] && byIp[hs[j].ip].status === "unreachable") out.push({ name: hs[j].name, ip: hs[j].ip, kind: "noupdate" });
        }
        for (var k in byIp)
            if (!seen[k] && byIp[k].status === "unreachable") out.push({ name: byIp[k].name, ip: k, kind: "ssh" });
        return out;
    }
    property real nowTick: Date.now()

    function ago(iso) {
        var t = new Date(iso).getTime();
        if (isNaN(t))
            return "";
        var d = Math.max(0, (root.nowTick - t) / 1000);
        if (d < 90) return "à l'instant";
        if (d < 3600) return Math.round(d / 60) + " min";
        if (d < 86400) return Math.floor(d / 3600) + " h";
        return Math.floor(d / 86400) + " j";
    }

    onActiveChanged: if (active) { root.nowTick = Date.now(); gProc.running = true; }
    Timer {
        interval: 30000
        running: root.active
        repeat: true
        onTriggered: { root.nowTick = Date.now(); if (!gProc.running) gProc.running = true; }
    }

    readonly property string tool: Quickshell.env("HOME") + "/.config/Scripts/quickshell/island-gotify.py"
    /** Vrai après un premier clic sur la corbeille : le second efface TOUS les messages du serveur Gotify. */
    property bool clearArmed: false
    Timer { interval: 4000; running: root.clearArmed; onTriggered: root.clearArmed = false }
    Timer { id: refreshSoon; interval: 800; onTriggered: gProc.running = true }

    function deleteMsg(m) {
        root.gotify = Object.assign({}, root.gotify, { messages: (root.gotify.messages || []).filter(function (x) { return x.id !== m.id; }) });
        Quickshell.execDetached(["python3", "-I", root.tool, "delete", String(m.id)]);
        refreshSoon.restart();
    }
    function clearAll() {
        if (!root.clearArmed) {
            root.clearArmed = true;
            return;
        }
        root.clearArmed = false;
        root.gotify = Object.assign({}, root.gotify, { messages: [] });
        Quickshell.execDetached(["python3", "-I", root.tool, "clear"]);
        refreshSoon.restart();
    }

    Process {
        id: gProc
        command: ["python3", "-I", root.tool]
        stdout: StdioCollector {
            onStreamFinished: { try { root.gotify = JSON.parse(this.text); } catch (e) {} }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        SettingsHeader {
            s: root.s
            title: "ALERTES"
            showBack: true
        }

        CenterLabel { s: root.s; text: "Homelab" }

        CenterRow {
            s: root.s
            visible: !HomelabHealth.reachable
            glyph: "wifi"
            title: "Homelab hors de portée"
            sub: "Ni réseau maison, ni Home VPN"
        }
        CenterRow {
            s: root.s
            visible: Homelab.locked
            glyph: "lock"
            title: "Clé SSH verrouillée"
            sub: "unlockhomelab dans un terminal : mises à jour non vérifiées"
        }
        // Une seule liste pour les deux contrôles (réponse du service + joignabilité SSH), un problème par machine.
        Repeater {
            model: root.problems
            CenterRow {
                required property var modelData
                s: root.s
                glyph: "alert"
                title: modelData.name
                sub: modelData.ip + (modelData.kind === "noupdate" ? " · le service répond" : "")
                value: modelData.kind === "down" ? "hors ligne" : modelData.kind === "noupdate" ? "MAJ impossible" : "injoignable"
                valueColor: modelData.kind === "noupdate" ? Theme.stateMid : Theme.stateBad
            }
        }
        CenterRow {
            s: root.s
            visible: !Homelab.locked && (Homelab.toUpdate > 0 || Homelab.running)
            glyph: "server"
            title: Homelab.running ? "Mise à jour en cours…"
                : Homelab.toUpdate + " serveur" + (Homelab.toUpdate > 1 ? "s" : "") + " à mettre à jour"
            sub: Homelab.pending > 0 ? Homelab.pending + " paquets en attente" : ""
            value: Homelab.running ? "" : "Mettre à jour"
            valueColor: Theme.vermLit
            clickable: !Homelab.running
            onClicked: Homelab.run()
        }
        CenterRow {
            s: root.s
            visible: HomelabHealth.reachable && root.problems.length === 0 && !Homelab.locked && Homelab.toUpdate === 0 && !Homelab.running
            glyph: "check"
            title: "Tout va bien"
            sub: HomelabHealth.services.length + " services répondent" + (Homelab.known ? " · serveurs à jour" : "")
            clickable: true
            value: "Vérifier"
            onClicked: Homelab.check()
        }

        Item {
            width: parent.width
            height: 24 * root.s
            CenterLabel { s: root.s; text: "Gotify" }
            Row {
                visible: root.gotify.configured && (root.gotify.messages || []).length > 0
                anchors.right: parent.right
                anchors.rightMargin: 14 * root.s
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2 * root.s
                spacing: 6 * root.s
                Text {
                    visible: root.clearArmed
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Tout effacer ?"
                    color: Theme.vermLit
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                }
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14 * root.s
                    height: width
                    name: "trash"
                    color: root.clearArmed || trashArea.containsMouse ? Theme.vermLit : Theme.iconDim
                    stroke: 1.9
                    MouseArea {
                        id: trashArea
                        anchors.fill: parent
                        anchors.margins: -6 * root.s
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clearAll()
                    }
                }
            }
        }

        CenterRow {
            s: root.s
            visible: !root.gotify.configured
            glyph: "bell"
            title: "Messages Gotify non activés"
            sub: "Jeton client : ~/.config/homelab/gotify-client.token"
            value: "Ouvrir"
            clickable: true
            onClicked: Quickshell.execDetached(["xdg-open", "https://gotify.example.com"])
        }
        CenterRow {
            s: root.s
            visible: root.gotify.configured && (root.gotify.messages || []).length === 0
            glyph: root.gotify.err ? "alert" : "check"
            title: root.gotify.err ? "Gotify injoignable" : "Aucun message"
            sub: root.gotify.err || ""
        }
        Repeater {
            model: root.gotify.configured ? (root.gotify.messages || []).slice(0, 6) : []
            CenterRow {
                required property var modelData
                s: root.s
                glyph: modelData.priority >= 8 ? "alert" : "bell"
                title: modelData.title || modelData.app
                sub: modelData.message.replace(/\s+/g, " ")
                value: root.ago(modelData.date)
                valueColor: modelData.priority >= 8 ? Theme.stateBad : Theme.faint
                closable: true
                onCloseClicked: root.deleteMsg(modelData)
            }
        }
    }
}
