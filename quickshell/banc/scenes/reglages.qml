// Scène d'exemple du banc : un groupe de Réglages avec les principaux types de lignes (interrupteur, curseur, liste,
// segments, bouton). Les valeurs sont locales à la scène : rien n'est enregistré. Pour une autre scène, copier ce fichier
// dans ~/.config/quickshell/banc/scenes/ sous un autre nom, puis `banc.sh <nom>`.
import QtQuick
import "../components"
import "../Singletons"

Item {
    id: s
    implicitWidth: 560
    implicitHeight: grp.implicitHeight

    property bool inter: true
    property real curseur: 0.6
    property string liste: "normale"
    property string seg: "doux"

    ReglagesGroupe {
        id: grp
        width: parent.width
        title: "Exemple de groupe"

        SettingsRow {
            name: "Interrupteur"
            icon: "sparkles"
            info: "Une ligne avec un interrupteur."
            status: s.inter ? "Activé" : "Désactivé"
            LinkToggle { on: s.inter; onToggled: s.inter = !s.inter }
        }
        SettingsRow {
            name: "Curseur"
            icon: "gauge"
            info: "Une ligne avec un curseur."
            ReglagesSlider {
                from: 0; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: s.curseur
                onCommitted: (v) => s.curseur = v
            }
        }
        SettingsRow {
            name: "Liste"
            icon: "list"
            info: "Une ligne avec une liste déroulante."
            ReglagesSelect {
                options: [{ label: "Lente", value: "lente" }, { label: "Normale", value: "normale" }, { label: "Rapide", value: "rapide" }]
                value: s.liste
                onPicked: (v) => s.liste = v
            }
        }
        SettingsRow {
            name: "Segments"
            icon: "waves"
            info: "Une ligne avec un choix en segments."
            SettingsSeg {
                plain: true
                options: [{ label: "Doux", value: "doux" }, { label: "Rebond", value: "rebond" }, { label: "Vif", value: "vif" }]
                value: s.seg
                onPicked: (v) => s.seg = v
            }
        }
        SettingsRow {
            last: true
            name: "Bouton"
            icon: "play"
            info: "Une ligne avec un bouton."
            ReglagesBouton { label: "Voir"; icon: "play" }
        }
    }
}
