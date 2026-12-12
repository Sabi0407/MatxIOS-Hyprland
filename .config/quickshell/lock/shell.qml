import QtQuick
import Quickshell
import Quickshell.Wayland

// Écran de verrouillage Quickshell (seul écran de verrouillage). Lancé par
// ~/.config/Scripts/system/verrouillage/lock-start.sh : `qs -c lock`.
// Instance SÉPARÉE de l'île : un rechargement ou un plantage de l'île ne touche pas le verrou.
// Sortie normale (déverrouillage) = code 0 ; tout autre code → lock-start.sh journalise et la session reste verrouillée.
ShellRoot {
    LockPalette { id: lockPal }
    LockStyle { id: lockSty }
    LockStatus { id: lockSt }
    LockContext {
        id: lockCtx
        onUnlocked: {
            lock.locked = false;
            quitTimer.start();
        }
    }
    Timer { id: quitTimer; interval: 120; onTriggered: Qt.quit() }

    WlSessionLock {
        id: lock
        locked: true
        // Un autre client a pris le verrou (autre client) : on s'efface.
        onLockStateChanged: if (!lock.locked && !lockCtx.done) Qt.quit()

        WlSessionLockSurface {
            id: surf
            color: lockPal.bg
            // Disposition « pilule » (défaut), « encoche » (v3) ou « classique » (hyprlock.json — nom historique —, clé layout ; QS_LOCK_LAYOUT pour tester).
            Loader {
                anchors.fill: parent
                sourceComponent: !lockSty.loaded ? null : (lockSty.notch ? notchSurface : (lockSty.pill ? pillSurface : classicSurface))
            }
            Component {
                id: pillSurface
                LockSurfacePill {
                    ctx: lockCtx
                    pal: lockPal
                    st: lockSt
                    sty: lockSty
                    screenName: surf.screen ? surf.screen.name : ""
                }
            }
            Component {
                id: notchSurface
                LockSurfaceNotch {
                    ctx: lockCtx
                    pal: lockPal
                    st: lockSt
                    sty: lockSty
                    screenName: surf.screen ? surf.screen.name : ""
                }
            }
            Component {
                id: classicSurface
                LockSurface {
                    ctx: lockCtx
                    pal: lockPal
                    st: lockSt
                    sty: lockSty
                    screenName: surf.screen ? surf.screen.name : ""
                }
            }
        }
    }
}
