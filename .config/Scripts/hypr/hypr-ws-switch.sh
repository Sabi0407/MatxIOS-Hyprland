#!/bin/bash
WS="$1"
if [[ -n "$WS" && "$WS" != "{name}" ]]; then
    hyprctl eval "local d = hl.dsp.focus({ workspace = $WS }); hl.dispatch(d)" 2>/dev/null
fi
