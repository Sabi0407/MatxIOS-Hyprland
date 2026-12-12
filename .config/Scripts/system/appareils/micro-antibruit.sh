#!/bin/bash
# micro-antibruit.sh — active la réduction de bruit (RNNoise) sur le micro :
# crée un micro virtuel « Micro anti-bruit » (filtre PipeWire) et le met par
# défaut. Prérequis : yay -S noise-suppression-for-voice
#   micro-antibruit.sh on | off
set -eu
CONF="$HOME/.config/pipewire/pipewire.conf.d/99-micro-antibruit.conf"
PLUGIN=/usr/lib/ladspa/librnnoise_ladspa.so
case "${1:-on}" in
off)
    rm -f "$CONF"
    systemctl --user restart pipewire pipewire-pulse
    echo "Réduction de bruit coupée."
    ;;
on)
    [ -f "$PLUGIN" ] || { echo "Plugin absent : lance d'abord  yay -S noise-suppression-for-voice" >&2; exit 1; }
    mkdir -p "$(dirname "$CONF")"
    cat > "$CONF" <<CONF
context.modules = [
{   name = libpipewire-module-filter-chain
    args = {
        node.description = "Micro anti-bruit"
        media.name       = "Micro anti-bruit"
        filter.graph = {
            nodes = [ {
                type   = ladspa
                name   = rnnoise
                plugin = $PLUGIN
                label  = noise_suppressor_mono
                control = { "VAD Threshold (%)" = 50.0  "VAD Grace Period (ms)" = 200  "Retroactive VAD Grace (ms)" = 0 }
            } ]
        }
        capture.props = { node.name = "capture.rnnoise_source"  node.passive = true  audio.rate = 48000 }
        playback.props = { node.name = "rnnoise_source"  media.class = Audio/Source  audio.rate = 48000 }
    }
}
]
CONF
    systemctl --user restart pipewire pipewire-pulse
    sleep 2
    pactl set-default-source rnnoise_source && echo "Réduction de bruit active : « Micro anti-bruit » est le micro par défaut."
    ;;
esac
