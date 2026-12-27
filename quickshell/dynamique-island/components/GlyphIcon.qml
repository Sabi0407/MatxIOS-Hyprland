import QtQuick
import QtQuick.Shapes
import "../Singletons"

/**
 * Self-contained vector glyph drawn from baked SVG path data, so the pill never
 * depends on the system icon theme or external asset files. Set `name` to pick a
 * glyph, `color` to tint it; stroked glyphs use `stroke` width, filled glyphs
 * (media transport) paint solid. Paths live in a 24x24 space and scale to the
 * item's size. Each glyph's actual bounding box is centred within the item on
 * both axes, so glyphs with differing path extents share one optical baseline.
 */
Item {
    id: root

    property string name: ""
    property color color: Theme.iconDim
    property real stroke: 1.8
    /** Toujours le tracé Material (dock, coins), quel que soit le style de l'interface. */
    property bool forceMaterial: false

    readonly property real u: Math.min(width, height) / 24

    readonly property var glyphs: ({
        "rain": { d: "M4 14.9A7 7 0 1 1 15.7 8h1.8a4.5 4.5 0 0 1 2.5 8.2 M16 14v5 M8 14v5 M12 16v5", fill: false },
        "flame": { d: "M12 3q1 4 4 6.5t3 5.5a1 1 0 0 1-14 0 5 5 0 0 1 1-3 1 1 0 0 0 5 0c0-2-1.5-3-1.5-5q0-2 2.5-4", fill: false },
        "coffee": { d: "M10 2v2 M14 2v2 M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1 M6 2v2", fill: false },
        "trees": { d: "M10 10v.2A3 3 0 0 1 8.9 16H5a3 3 0 0 1-1-5.8V10a3 3 0 0 1 6 0 M7 16v6 M13 19v3 M12 19h8.3a1 1 0 0 0 .7-1.7L18 14h.3a1 1 0 0 0 .7-1.7L16 9h.2a1 1 0 0 0 .8-1.7L13 3l-1.4 1.5", fill: false },
        "audio-lines": { d: "M2 10v3 M6 6v11 M10 3v18 M14 8v7 M18 5v13 M22 10v3", fill: false },
        // Calculatrice (22/12/2026) : mode scientifique (Σ) et conversions (deux flèches).
        "function": { d: "M18 5H6l6 7-6 7h12", fill: false },
        "swap": { d: "M3 8h15 M14 4l4 4-4 4 M21 16H6 M10 12l-4 4 4 4", fill: false },
        "calculator": { d: "M7 3h10a3 3 0 0 1 3 3v12a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3V6a3 3 0 0 1 3-3z M8 7.5h8 M8 12h.01 M12 12h.01 M16 12h.01 M8 16h.01 M12 16h.01 M16 16h.01", fill: false },
        "backspace": { d: "M21 4H8l-7 8 7 8h13a1 1 0 0 0 1-1V5a1 1 0 0 0-1-1z M18 9l-6 6 M12 9l6 6", fill: false },
        "magnet": { d: "M4 3h4.5v10a3.5 3.5 0 0 0 7 0V3H20v10a8 8 0 0 1-16 0z M4 7h4.5 M15.5 7H20", fill: false },
        "tomato": { d: "M12 21a8 8 0 1 0 0-15.5 8 8 0 0 0 0 15.5z M12 5.5V3 M12 6c-1-1.5-3-2-5-1.2 M12 6c1-1.5 3-2 5-1.2", fill: false },
        "note": { d: "M15.5 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8.5L15.5 3z M14 3v6h7 M8 13h8 M8 17h5", fill: false },
        "thermometer": { d: "M12 9V4 M12 9a3 3 0 1 0 3 3 3 3 0 0 0-3-3z M14 9V4 M8 4h8", fill: false },
        "sun": { d: "M16 12a4 4 0 1 0-8 0a4 4 0 1 0 8 0 M12 2v2 M12 20v2 M4.2 4.2l1.4 1.4 M18.4 18.4l1.4 1.4 M2 12h2 M20 12h2 M4.2 19.8l1.4-1.4 M18.4 5.6l1.4-1.4", fill: false },
        "moon": { d: "M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z", fill: false },
        "cloud": { d: "M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9z", fill: false },
        "cloud-rain": { d: "M4 14.9A7 7 0 1 1 15.7 8h1.8a4.5 4.5 0 0 1 2.5 8.2 M16 14v5 M8 14v5 M12 16v5", fill: false },
        "cloud-snow": { d: "M4 14.9A7 7 0 1 1 15.7 8h1.8a4.5 4.5 0 0 1 2.5 8.2 M8 15h.01 M8 19h.01 M12 17h.01 M12 21h.01 M16 15h.01 M16 19h.01", fill: false },
        "cloud-lightning": { d: "M6 16.3A7 7 0 1 1 15.7 8h1.8a4.5 4.5 0 0 1 .5 9 M12 12l-3 5h4l-3 5", fill: false },
        "cloud-fog": { d: "M4 14.9A7 7 0 1 1 15.7 8h1.8a4.5 4.5 0 0 1 2.5 8.2 M16 17H7 M17 21H9", fill: false },
        "droplet": { d: "M12 3c3.5 4.2 5.5 7 5.5 9.5a5.5 5.5 0 0 1-11 0C6.5 10 8.5 7.2 12 3z", fill: false },
        "check": { d: "M20 6 9 17l-5-5", fill: false },
        "arrow-up": { d: "M12 19V5 M6 11l6-6 6 6", fill: false },
        "arrow-down": { d: "M12 5v14 M6 13l6 6 6-6", fill: false },
        "minus": { d: "M6 12h12", fill: false },
        "eye": { d: "M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z", fill: false },
        "search": { d: "M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14z M20 20l-4-4", fill: false },
        "expand": { d: "M15 3h6v6 M9 21H3v-6 M21 3l-7 7 M3 21l7-7", fill: false },
        "shrink": { d: "M4 14h6v6 M20 10h-6V4 M14 10l7-7 M3 21l7-7", fill: false },
        "terminal": { d: "M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z M7 10l3 2-3 2 M12 15h5", fill: false },
        "map-pin": { d: "M12 21s-6-5.6-6-11a6 6 0 0 1 12 0c0 5.4-6 11-6 11z M12 12.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z", fill: false },
        "webcam": { d: "M15 10l5-3v10l-5-3z M3 7h12v10H3z", fill: false },
        "webcam-off": { d: "M15 10l5-3v10l-5-3z M3 7h12v10H3z M2 3l20 18", fill: false },
        "leaf": { d: "M5 21c0-9 5-15 15-16-1 10-6 15-15 16z M5 21l8-8", fill: false },
        "gauge": { d: "M12 14l4-4 M3.5 18a9 9 0 1 1 17 0", fill: false },
        "spotify": { d: "M21 12a9 9 0 1 0-18 0a9 9 0 1 0 18 0 M7 9.2c3.4-1 7-.7 10 .9 M7.6 12.4c2.8-.8 5.6-.5 8 .8 M8.2 15.4c2.2-.6 4.3-.4 6.1.6", fill: false },
        "youtube": { d: "M2.8 8.2a2.6 2.6 0 0 1 2.3-2.4C7.4 5.6 9.7 5.5 12 5.5s4.6.1 6.9.3a2.6 2.6 0 0 1 2.3 2.4c.2 1.3.3 2.5.3 3.8s-.1 2.5-.3 3.8a2.6 2.6 0 0 1-2.3 2.4c-2.3.2-4.6.3-6.9.3s-4.6-.1-6.9-.3a2.6 2.6 0 0 1-2.3-2.4c-.2-1.3-.3-2.5-.3-3.8s.1-2.5.3-3.8z M10 9.2v5.6l4.8-2.8z", fill: false },
        "vlc": { d: "M12 3.5L18 17H6z M3.5 20.5h17 M9.3 10.5h5.4 M7.8 14h8.4", fill: false },
        "mpv": { d: "M21 12a9 9 0 1 0-18 0a9 9 0 1 0 18 0 M17 12a5 5 0 1 0-10 0a5 5 0 1 0 10 0 M10.8 9.8v4.4l3.6-2.2z", fill: false },
        "telegram": { d: "M21.2 3.6 2.9 10.7c-.9.4-.9 1.6 0 1.9l4.6 1.6 1.8 5.5c.2.7 1.1.9 1.6.4l2.7-2.5 4.8 3.5c.6.4 1.4.1 1.6-.6l2.9-15c.2-.9-.6-1.5-1.4-1.2z M7.5 14.2 17.6 7.6 10.2 15.4", fill: false },
        "localsend": { d: "M6.06 6.06c-0.965 0.934-1.375 2.078-1.331 2.122 0.748 0.612 1.85 0.502 2.462-0.246 0 0 0.189-0.226 0.354-0.39 0.165-0.165 0.391-0.354 0.391-0.354 0.748-0.612 0.858-1.714 0.246-2.462-0.041-0.049-1.132 0.341-2.122 1.331zm10.004 10.748c-0.748 0.612-0.858 1.714-0.246 2.462 0 0 1.185-0.362 2.122-1.331 0.99-0.99 1.331-2.122 1.331-2.122-0.748-0.611-1.85-0.501-2.462 0.246 0 0-0.189 0.226-0.353 0.391-0.165 0.165-0.391 0.354-0.391 0.354zm-10.004 1.13c0.934 0.965 2.078 1.375 2.122 1.331 0.612-0.748 0.502-1.849-0.246-2.462 0 0-0.226-0.189-0.39-0.354-0.165-0.164-0.354-0.391-0.354-0.391-0.612-0.748-1.714-0.858-2.462-0.246-0.049 0.04 0.341 1.132 1.331 2.122zm10.748-10.004c0.612 0.747 1.714 0.858 2.462 0.246 0 0-0.362-1.186-1.331-2.122-0.99-0.99-2.122-1.331-2.122-1.331-0.611 0.748-0.501 1.85 0.246 2.462 0 0 0.226 0.189 0.391 0.354 0.165 0.165 0.354 0.391 0.354 0.391zm-13.209 4.064c-0.021 1.343 0.497 2.442 0.559 2.442 0.961-0.097 1.663-0.953 1.567-1.915 0 0-0.026-0.293-0.026-0.526s0.026-0.526 0.026-0.526c0.096-0.962-0.605-1.819-1.567-1.915-0.064-0.006 -0.559 1.042-0.559 2.442zm14.674 0.526c-0.096 0.961 0.605 1.819 1.567 1.915 0 0 0.582-1.094 0.559-2.442 0-1.4-0.559-2.442-0.559-2.442-0.961 0.097-1.662 0.954-1.567 1.915 0 0 0.026 0.293 0.026 0.526s-0.026 0.526-0.026 0.526zm-6.274-8.926c-1.343-0.021-2.442 0.497-2.442 0.559 0.097 0.961 0.953 1.663 1.915 1.567 0 0 0.293-0.026 0.526-0.026s0.526 0.026 0.526 0.026c0.962 0.096 1.819-0.605 1.915-1.567 0.006 -0.064-1.042-0.559-2.442-0.559zm-0.526 14.674c-0.961-0.096-1.819 0.605-1.915 1.567 0 0 1.094 0.582 2.442 0.559 1.4 0 2.442-0.559 2.442-0.559-0.097-0.961-0.954-1.662-1.915-1.567 0 0-0.293 0.026-0.526 0.026s-0.526-0.026-0.526-0.026zM7.8 12a4.2 4.2 0 1 0 8.4 0 4.2 4.2 0 1 0-8.4 0z", fill: true },
        "more": { d: "M6 10c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm12 0c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm-6 0c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z", fill: true },
        "jellyfin": { d: "M10.7 4.6a1.5 1.5 0 0 1 2.6 0l7.6 13.2a1.5 1.5 0 0 1-1.3 2.2H4.4a1.5 1.5 0 0 1-1.3-2.2z M12 10.6l3.3 5.7H8.7z", fill: false },
        "usb": { d: "M12 3v13 M9 6l3-3 3 3 M12 21a2 2 0 1 0 0-4 2 2 0 0 0 0 4z M7 9v2.5l5 2.5 M17 8v3l-5 2.5", fill: false },
        "stopwatch": { d: "M10 2h4 M12 14V9 M19 7l1.5-1.5 M12 22a8 8 0 1 0 0-16 8 8 0 0 0 0 16z", fill: false },
        "type": { d: "M4 7V5h16v2 M12 5v14 M9 19h6", fill: false },
        "language": { d: "M3 5h8 M7 4v2c0 3.5-2 6-4 7 M4 9c0 2 2.5 4 6 4.5 M13 20l4-9 4 9 M14.5 17h5", fill: false },
        "palette": { d: "M12 2a10 10 0 1 0 0 20c1.1 0 2-.9 2-2v-1a2 2 0 0 1 2-2h1c1.1 0 2-.9 2-2a10 10 0 0 0-9-11z M7.5 11.5a1 1 0 1 0 .01 0 M9.5 7.5a1 1 0 1 0 .01 0 M14 6.5a1 1 0 1 0 .01 0 M17 10.5a1 1 0 1 0 .01 0", fill: false },
        "scaling": { d: "M3 7V3h4 M17 3h4v4 M21 17v4h-4 M7 21H3v-4 M9 12h6", fill: false },
        "waves": { d: "M2 8c2.5-3 5-3 7.5 0s5 3 7.5 0 M2 16c2.5-3 5-3 7.5 0s5 3 7.5 0", fill: false },
        "sparkles": { d: "M12 3l1.7 5.1 5.1 1.7-5.1 1.7L12 16.6l-1.7-5.1-5.1-1.7 5.1-1.7z M5 15.5l.7 2 2 .7-2 .7-.7 2-.7-2-2-.7 2-.7z", fill: false },
        // Dispositions des fenêtres (Super+Y) : cases égales, partage, principale + pile, défilant, une à la fois.
        "dispo-grille": { d: "M4 4h6.5v6.5H4z M13.5 4H20v6.5h-6.5z M4 13.5h6.5V20H4z M13.5 13.5H20V20h-6.5z", fill: false },
        "dispo-partage": { d: "M3 4.5h18v15H3z M12 4.5v15 M12 12h9 M16.5 12v7.5", fill: false },
        "dispo-principale": { d: "M3 4.5h18v15H3z M14 4.5v15 M14 9.5h7 M14 14.5h7", fill: false },
        "dispo-defilant": { d: "M2.5 6v12 M7 4.5h10v15H7z M21.5 6v12", fill: false },
        "dispo-monocle": { d: "M4 8.5h16v11H4z M7 4.5h10", fill: false },
        "app-window": { d: "M3 5h18a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z M2 9.5h20 M5.5 7h.01 M8 7h.01 M10.5 7h.01", fill: false },
        "equalizer": { d: "M18 10v8 M12 4v14 M6 14v4", fill: false },
        "tray": { d: "M5 4h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z M16 4h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z M5 15h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1z M17.5 13.5l3 3a1 1 0 0 1 0 1.4l-3 3a1 1 0 0 1-1.4 0l-3-3a1 1 0 0 1 0-1.4l3-3a1 1 0 0 1 1.4 0z", fill: false },
        "island": { d: "M8 8h8a4 4 0 0 1 0 8H8a4 4 0 0 1 0-8z", fill: false },
        "dock": { d: "M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z M7 14.5h10a1.5 1.5 0 0 1 0 3H7a1.5 1.5 0 0 1 0-3z", fill: false },
        "home": { d: "M3 10.5 12 3l9 7.5 M5 9v11a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9", fill: false },
        "grid": { d: "M5 4h4a1 1 0 0 1 1 1v4a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z M15 4h4a1 1 0 0 1 1 1v4a1 1 0 0 1-1 1h-4a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z M5 14h4a1 1 0 0 1 1 1v4a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1z M15 14h4a1 1 0 0 1 1 1v4a1 1 0 0 1-1 1h-4a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1z", fill: false },
        "windows": { d: "M8 3h12a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z M17 18v2a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V10a1 1 0 0 1 1-1h3", fill: false },
        "server": { d: "M4 3h16a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z M4 14h16a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1z M7 6.5h.01 M7 17.5h.01", fill: false },
        "shield": { d: "M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z M9 12l2 2 4-4", fill: false },
        "wrench": { d: "M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.8-3.8a6 6 0 0 1-7.9 7.9l-6.9 6.9a2.1 2.1 0 0 1-3-3l6.9-6.9a6 6 0 0 1 7.9-7.9z", fill: false },
        "package": { d: "M21 16V8a2 2 0 0 0-1-1.7l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.7l7 4a2 2 0 0 0 2 0l7-4a2 2 0 0 0 1-1.7z M3.3 7 12 12l8.7-5 M12 22V12 M7.5 4.2l9 5.2", fill: false },
        "info": { d: "M21 12a9 9 0 1 0-18 0a9 9 0 1 0 18 0 M12 16v-4 M12 8h.01", fill: false },
        "globe": { d: "M21 12a9 9 0 1 0-18 0a9 9 0 1 0 18 0 M3 12h18 M12 3a14 14 0 0 1 0 18 M12 3a14 14 0 0 0 0 18", fill: false },
        "mail": { d: "M4 5h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z M22 7l-10 6L2 7", fill: false },
        "image": { d: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z M9 10.5a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3z M21 15l-5-5L5 21", fill: false },
        "book-open": { d: "M2 4h6a4 4 0 0 1 4 4v13a3 3 0 0 0-3-3H2z M22 4h-6a4 4 0 0 0-4 4v13a3 3 0 0 1 3-3h7z", fill: false },
        "archive": { d: "M3 4h18v4H3z M5 8v11a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V8 M10 12h4", fill: false },
        "layers": { d: "M12.8 2.2a2 2 0 0 0-1.6 0L2.6 6.1a1 1 0 0 0 0 1.8l8.6 3.9a2 2 0 0 0 1.6 0l8.6-3.9a1 1 0 0 0 0-1.8z M2 17.6l8.6 3.9a2 2 0 0 0 1.6 0l8.6-3.9 M2 12.6l8.6 3.9a2 2 0 0 0 1.6 0l8.6-3.9", fill: false },
        "mouse": { d: "M12 2a6 6 0 0 0-6 6v8a6 6 0 0 0 12 0V8a6 6 0 0 0-6-6z M12 6v3.5", fill: false },
        "keyboard": { d: "M2.5 6h19a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-19a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1z M6 10h.01 M10 10h.01 M14 10h.01 M18 10h.01 M7.5 14h9", fill: false },
        // Rétroéclairage du clavier (OSD) : clavier surmonté de rayons ; pavé tactile actif / coupé (toggle-touchpad.sh). 23/12/2026.
        "kbd-light": { d: "M3.5 11h17a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-17a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z M7 14.5h.01 M12 14.5h.01 M17 14.5h.01 M8.5 17.5h7 M12 2.5v3 M6.4 4.4l1.6 2.2 M17.6 4.4l-1.6 2.2", fill: false },
        "touchpad": { d: "M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z M3 15h18 M12 15v5", fill: false },
        "touchpad-off": { d: "M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z M3 15h18 M12 15v5 M2.5 2.5l19 19", fill: false },
        "download": { d: "M12 3v12 M7.5 10.5l4.5 4.5 4.5-4.5 M5 21h14", fill: false },
        "monitor": { d: "M4 4h16a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-16a2 2 0 0 1-2-2v-9a2 2 0 0 1 2-2z M8 21h8 M12 17v4 M7 13c1.5-4 3-4 5-1s3.5 2 5-2", fill: false },
        "speaker": { d: "M4 9v6h4l5 4V5L8 9z M16 9.5a3 3 0 0 1 0 5 M18.5 7.5a6 6 0 0 1 0 9", fill: false },
        "speaker-low": { d: "M4 9v6h4l5 4V5L8 9z M16 9.5a3 3 0 0 1 0 5", fill: false },
        "speaker-off": { d: "M4 9v6h4l5 4V5L8 9z M17 9l4 6 M21 9l-4 6", fill: false },
        "mic": { d: "M9 9V6a3 3 0 0 1 6 0v6a3 3 0 0 1-6 0 M5 11a7 7 0 0 0 14 0 M12 18v3", fill: false },
        "mic-off": { d: "M9 9V6a3 3 0 0 1 6 0v3 M15 12v0a3 3 0 0 1-5.6 1.5 M5 11a7 7 0 0 0 11 5.5 M12 19v3 M3 3l18 18", fill: false },
        "unlock": { d: "M6 10h12a1.5 1.5 0 0 1 1.5 1.5v6a1.5 1.5 0 0 1-1.5 1.5H6a1.5 1.5 0 0 1-1.5-1.5v-6A1.5 1.5 0 0 1 6 10z M8.5 10V7a3.5 3.5 0 0 1 6.8-1.2", fill: false },
        "lock": { d: "M6 10h12a1.5 1.5 0 0 1 1.5 1.5v6a1.5 1.5 0 0 1-1.5 1.5H6a1.5 1.5 0 0 1-1.5-1.5v-6A1.5 1.5 0 0 1 6 10z M8.5 10V7a3.5 3.5 0 0 1 7 0v3", fill: false },
        "lock-round": { d: "M8 8.5H16A3 3 0 0 1 19 11.5V15.5A3 3 0 0 1 16 18.5H8A3 3 0 0 1 5 15.5V11.5A3 3 0 0 1 8 8.5Z M8.4 8.5V5.7A3.6 3.6 0 0 1 15.6 5.7V8.5", fill: false },
        "lock-outline": { d: "M6.4 9.5H17.6A2.4 2.4 0 0 1 20 11.9V17.6A2.4 2.4 0 0 1 17.6 20H6.4A2.4 2.4 0 0 1 4 17.6V11.9A2.4 2.4 0 0 1 6.4 9.5Z M7.5 9.5V6A4.5 4.5 0 0 1 16.5 6V9.5", fill: false },
        "logout": { d: "M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4 M16 17l5-5-5-5 M21 12H9", fill: false },
        "suspend": { d: "M21 12.8A9 9 0 1 1 11.2 3 7 7 0 0 0 21 12.8z", fill: false },
        "reboot": { d: "M21 12a9 9 0 1 1-2.6-6.4 M21 3v5h-5", fill: false },
        "undo": { d: "M3 12a9 9 0 1 0 2.6-6.4 M3 3v5h5", fill: false },
        "shutdown": { d: "M12 3v9 M7.8 6.3a8 8 0 1 0 8.4 0", fill: false },
        "mixer": { d: "M6 4v16M12 4v16M18 4v16M3.5 9h5M9.5 15h5M15.5 7h5", fill: false },
        "music": { d: "M9 18V5l12-2v13 M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0z M21 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z", fill: false },
        "play": { d: "M7 5l12 7-12 7z", fill: true },
        "pause": { d: "M8 5h3v14H8z M13 5h3v14h-3z", fill: true },
        "stop": { d: "M7 7h10v10H7z", fill: true },
        "next": { d: "M6 5l9 7-9 7z M16 5h2v14h-2z", fill: true },
        "prev": { d: "M18 5l-9 7 9 7z M6 5h2v14H6z", fill: true },
        "play-s": { d: "M8 5.5l10.5 6.5L8 18.5z", fill: false },
        "pause-s": { d: "M9 5.5v13 M15 5.5v13", fill: false },
        "next-s": { d: "M7 5.5l9 6.5-9 6.5z M17 5.5v13", fill: false },
        "prev-s": { d: "M17 5.5l-9 6.5 9 6.5z M7 5.5v13", fill: false },
        "shuffle": { d: "M16 3h5v5 M4 20L21 3 M21 16v5h-5 M15 15l6 6 M4 4l5 5", fill: false },
        "repeat": { d: "M17 1l4 4-4 4 M3 11V9a4 4 0 0 1 4-4h14 M7 23l-4-4 4-4 M21 13v2a4 4 0 0 1-4 4H3", fill: false },
        "dnd": { d: "M6 16V11a6 6 0 0 1 9.3-5M18 11v5M4 16h16M10.5 20a1.8 1.8 0 0 0 3 0M3 3l18 18", fill: false },
        "awake": { d: "M2 12s3.5-6 10-6 10 6 10 6-3.5 6-10 6-10-6-10-6zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z", fill: false },
        "eye-off": { d: "M2 12s3.5-6 10-6 10 6 10 6-3.5 6-10 6-10-6-10-6z M4 4l16 16", fill: false },
        "eye-slash": { d: "M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z M4 4l16 16", fill: false },
        "key": { d: "M21 2l-2 2m-7.61 7.61a5.5 5.5 0 1 1-7.778 7.778 5.5 5.5 0 0 1 7.777-7.777zm0 0L15.5 7.5m0 0l3 3L22 7l-3-3m-3.5 3.5L19 4", fill: false },
        "refresh": { d: "M23 4v6h-6 M20.49 15a9 9 0 1 1-2.12-9.36L23 10", fill: false },
        "chevron-left": { d: "M14 6l-6 6 6 6", fill: false },
        "chevron-right": { d: "M10 6l6 6-6 6", fill: false },
        "chevron-down": { d: "M6 10l6 6 6-6", fill: false },
        "chevron-up": { d: "M6 14l6-6 6 6", fill: false },
        "close": { d: "M6 6l12 12 M18 6l-12 12", fill: false },
        "trash": { d: "M3 6h18 M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6 M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2 M10 11v6 M14 11v6", fill: false },
        "return": { d: "M20 6v6a3 3 0 0 1-3 3H5 M9 11l-4 4 4 4", fill: false },
        "plane": { d: "M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z", fill: false },
        "wifi": { d: "M4 9.5C9 4.8 15 4.8 20 9.5 M7 13c3-2.8 7-2.8 10 0 M11 16.8a1.4 1.4 0 1 0 2 0a1.4 1.4 0 1 0-2 0", fill: false },
        "wifi-off": { d: "M4 9.5C9 4.8 15 4.8 20 9.5 M7 13c3-2.8 7-2.8 10 0 M11 16.8a1.4 1.4 0 1 0 2 0a1.4 1.4 0 1 0-2 0 M3 3l18 18", fill: false },
        "ethernet": { d: "M5 5h14a1.5 1.5 0 0 1 1.5 1.5v8a1.5 1.5 0 0 1-1.5 1.5H5a1.5 1.5 0 0 1-1.5-1.5v-8A1.5 1.5 0 0 1 5 5z M8 19h8 M12 16v3 M8 8.5v3.5 M12 8.5v3.5 M16 8.5v3.5", fill: false },
        "bluetooth": { d: "M12 2.8v18.4 M12 2.8l5.2 4.6-10.4 9 M12 21.2l5.2-4.6-10.4-9", fill: false },
        "bluetooth-off": { d: "M12 2.8v18.4 M12 2.8l5.2 4.6-10.4 9 M12 21.2l5.2-4.6-10.4-9 M4 3l16 18", fill: false },
        "headphones": { d: "M3.5 18v-6a8.5 8.5 0 0 1 17 0v6 M3.5 18h-1a1.5 1.5 0 0 1-1.5-1.5v-1a1.5 1.5 0 0 1 1.5-1.5h1z M20.5 15h1a1.5 1.5 0 0 1 1.5 1.5v1a1.5 1.5 0 0 1-1.5 1.5h-1z", fill: false },
        "phone": { d: "M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7 12.8 12.8 0 0 0 .7 2.8 2 2 0 0 1-.5 2.1L8.1 9.9a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.5 12.8 12.8 0 0 0 2.8.7 2 2 0 0 1 1.7 2z", fill: false },
        "watch": { d: "M15.5 16.2 16 21H8l.5-4.8 M15.5 7.8 16 3H8l.5 4.8 M12 13.5V9.5 M9.8 12h4.4", fill: false },
        "computer": { d: "M4 5.5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z M2 19h20", fill: false },
        "drive": { d: "M22 12H2 M5.5 5 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.5-7a2 2 0 0 0-1.8-1H7.3a2 2 0 0 0-1.8 1z M6 16h.01 M10 16h.01", fill: false },
        "tv": { d: "M20 7H4a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2z M16 3l-4 4-4-4", fill: false },
        "printer": { d: "M6 9V2h12v7 M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2 M6 14h12v8H6z", fill: false },
        "camera": { d: "M2 7.5l4-2 3-3h6l3 3 4 2V17a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z M12 16a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z", fill: false },
        "folder": { d: "M3 7a2 2 0 0 1 2-2h4l2 2.5h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z", fill: false },
        "plus": { d: "M12 5v14 M5 12h14", fill: false },
        "merge": { d: "M6 3v4a6 6 0 0 0 6 6 M18 3v4a6 6 0 0 1-6 6 M12 13v8 M8.5 17.5 12 21l3.5-3.5", fill: false },
        "inbox": { d: "M6 16v-5a6 6 0 0 1 12 0v5 M4 16h16 M10.5 20a1.8 1.8 0 0 0 3 0", fill: false },
        "battery": { d: "M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M6 10v4 M10 10v4", fill: false },
        "battery-low": { d: "M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M6 10v4", fill: false },
        "battery-full": { d: "M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M6 10v4 M10 10v4 M14 10v4", fill: false },
        "battery-charging": { d: "M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M11.5 9 9 12.2h3.5L10 15.5", fill: false },
        "alert": { d: "M10.3 3.9 2.4 17.5A2 2 0 0 0 4.1 20.5h15.8a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z M12 9v4.5 M12 17h.01", fill: false },
        "bolt": { d: "M13 2 4 13.5h6.5L11 22l9-11.5h-6.5z", fill: false },
        "hotspot": { d: "M12 12a1.3 1.3 0 1 0 0.01 0 M8.8 8.5A5 5 0 0 0 8.8 15.5 M15.2 8.5A5 5 0 0 1 15.2 15.5 M6 6A9 9 0 0 0 6 18 M18 6A9 9 0 0 1 18 18", fill: false },
        "cog": { d: "M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z", fill: false },
        "clock": { d: "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18z M12 7v5l3.5 2", fill: false },
        "cursor": { d: "M5 3l6 16 2-6 6-2L5 3z", fill: false },
        "video": { d: "M3 7.5a1.5 1.5 0 0 1 1.5-1.5h9A1.5 1.5 0 0 1 15 7.5v9A1.5 1.5 0 0 1 13.5 18h-9A1.5 1.5 0 0 1 3 16.5z M15 10l6-3v10l-6-3z", fill: false },
        "record": { d: "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16z", fill: true },
        "gamepad": { d: "M7 11h4 M9 9v4 M15.5 10h.01 M17.5 13h.01 M17 7H7a5 5 0 0 0-5 5l-.9 4.5A2.4 2.4 0 0 0 5.7 18L8 15h8l2.3 3a2.4 2.4 0 0 0 4.6-1.5L22 12a5 5 0 0 0-5-5z", fill: false },
        "wallpaper": { d: "M21 15l-4-4-6.5 6.5 M3 19l5.5-5.5 3 3 M19 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V5a2 2 0 0 0-2-2z M16 8h.01", fill: false },
        "clipboard": { d: "M9 5H7a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2h-2 M9 5a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v1a2 2 0 0 1-2 2h-2a2 2 0 0 1-2-2V5z", fill: false },
        "bell": { d: "M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9 M13.73 21a2 2 0 0 1-3.46 0", fill: false },
        "github": { d: "M15 22v-4a4.8 4.8 0 0 0-1-3.5c3 0 6-2 6-5.5.08-1.25-.27-2.48-1-3.5.28-1.15.28-2.35 0-3.5 0 0-1 0-3 1.5-2.64-.5-5.36-.5-8 0C6 2 5 2 5 2c-.3 1.15-.3 2.35 0 3.5A5.403 5.403 0 0 0 4 9c0 3.5 3 5.5 6 5.5-.39.49-.68 1.05-.85 1.65-.17.6-.22 1.23-.15 1.85v4 M9 18c-4.51 2-5-2-7-2", fill: false },
        "git": { d: "M6 3v12 M18 9a3 3 0 1 0 0-6a3 3 0 1 0 0 6 M6 21a3 3 0 1 0 0-6a3 3 0 1 0 0 6 M18 9a9 9 0 0 1-9 9", fill: false },
        "link": { d: "M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7.1-7.1l-1.7 1.7 M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7.1 7.1l1.7-1.7", fill: false },
        "pencil": { d: "M17 3a2.828 2.828 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5L17 3z", fill: false },
        "pin": { d: "M12 17v5 M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z", fill: false },
        "backup": { d: "M7 18a4.5 4.5 0 0 1-.6-8.96A6 6 0 0 1 17.9 8.6 4.7 4.7 0 0 1 17.5 18H7z M12 15v-5 M9.5 12.2 12 9.7l2.5 2.5", fill: false },
        // Logo Hyprland (tracé simplifié) : hexagone et « H ».
        "hyprland": { d: "M12 2.5 20.5 7.25v9.5L12 21.5l-8.5-4.75v-9.5z M8.7 8v8 M15.3 8v8 M8.7 12h6.6", fill: false },
        "checklist": { d: "M3 5l1.5 1.5L7 4 M3 12l1.5 1.5L7 11 M3 19l1.5 1.5L7 18 M11 5h10 M11 12h10 M11 19h10", fill: false },
        "list": { d: "M8 6h13 M8 12h13 M8 18h13 M3 6h.01 M3 12h.01 M3 18h.01", fill: false },
        "menu": { d: "M4 6h16 M4 12h16 M4 18h16", fill: false },
        "paperclip": { d: "m21.44 11.05-9.19 9.19a6 6 0 0 1-8.49-8.49l8.57-8.57A4 4 0 1 1 18 8.84l-8.59 8.57a2 2 0 0 1-2.83-2.83l8.49-8.48", fill: false },
        "bulb": { d: "M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5 M9 18h6 M10 22h4", fill: false },
        "detach": { d: "M15 3h6v6 M10 14 21 3 M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6", fill: false },
        "quote": { d: "M3 21c3 0 7-1 7-8V5c0-1.25-.756-2.017-2-2H4c-1.25 0-2 .75-2 1.972V11c0 1.25.75 2 2 2 1 0 1 0 1 1v1c0 1-1 2-2 2s-1 .003-1 1v1z M15 21c3 0 7-1 7-8V5c0-1.25-.757-2.017-2-2h-4c-1.25 0-2 .75-2 1.972V11c0 1.25.75 2 2 2h.75c0 2.25.25 4-2.75 4v3z", fill: false },
        "code": { d: "m16 18 6-6-6-6 M8 6l-6 6 6 6", fill: false },
        "hash": { d: "M4 9h16 M4 15h16 M10 3 8 21 M16 3l-2 18", fill: false },
        "arch": { d: "m11.998 1.132c-0.967 2.373-1.551 3.924-2.628 6.226 0.66 0.699 1.471 1.515 2.788 2.435-1.415-0.582-2.381-1.167-3.103-1.774-1.378 2.876-3.538 6.974-7.921 14.849 3.445-1.989 6.115-3.215 8.604-3.683-0.107-0.459-0.167-0.956-0.163-1.475l0.004-0.11c0.055-2.208 1.203-3.904 2.563-3.789 1.36 0.115 2.417 1.998 2.362 4.206-0.01 0.415-0.057 0.815-0.139 1.185 2.462 0.481 5.104 1.704 8.502 3.666-0.67-1.233-1.268-2.345-1.839-3.405-0.899-0.697-1.838-1.605-3.752-2.587 1.316 0.341 2.258 0.736 2.992 1.177-5.807-10.811-6.277-12.249-8.269-16.922z", fill: true },
        "calendar": { d: "M8 2v4 M16 2v4 M3 10h18 M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z", fill: false },
        "obsidian": { d: "M6 3h12l4 6-10 13L2 9Z M11 3 8 9l4 13 4-13-3-6 M2 9h20", fill: false },
        "wind": { d: "M2 8h11.5a2.5 2.5 0 1 0-2.4-3.2 M2 13h15.5a2.8 2.8 0 1 1-2.7 3.6 M2 18h9.5a2 2 0 1 1-1.9 2.6", fill: false }
    })

    /** Style Material : tracé rempli Material Design (MaterialGlyphs) quand il en existe un pour ce nom. */
    readonly property bool mat: (Ui.material || forceMaterial) && MaterialGlyphs.paths[name] !== undefined
    // Le tracé est relu ici : au changement de nom, `mat` peut encore porter un instant la valeur de l'ancienne icône.
    readonly property var g: {
        var trace = mat ? MaterialGlyphs.paths[name] : undefined;
        if (trace !== undefined)
            return { d: trace, fill: true };
        return glyphs[name] !== undefined ? glyphs[name] : { d: "", fill: false };
    }

    Shape {
        id: glyph

        width: 24
        height: 24
        scale: root.u
        transformOrigin: Item.TopLeft
        x: glyph.boundingRect.width > 0
           ? root.width / 2 - (glyph.boundingRect.x + glyph.boundingRect.width / 2) * root.u
           : (root.width - 24 * root.u) / 2
        y: glyph.boundingRect.height > 0
           ? root.height / 2 - (glyph.boundingRect.y + glyph.boundingRect.height / 2) * root.u
           : (root.height - 24 * root.u) / 2
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.g.fill ? "transparent" : root.color
            fillColor: root.g.fill ? root.color : "transparent"
            strokeWidth: root.stroke
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.g.d }
        }
    }
}
