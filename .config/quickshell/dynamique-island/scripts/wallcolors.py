#!/usr/bin/env python3
"""
Generate the rice colour set from a wallpaper and fan it out to the consumers.
One histogram pass yields both the area-dominant chromatic hue (binned by hue
family so a small vivid accent never hijacks the theme) and the mean lightness.
The mean lightness drives the pill's whole tone: a bright wallpaper makes a light
pill with dark text, a dark or OLED-black one makes a near-black pill with cream
text, so the surfaces and the text flip together for contrast across the full
range. The dominant hue tints every tier in HSL. An achromatic wallpaper drops to
a neutral grey ramp.

The terminal stays dark no matter the pill's tone: a near-black, hue-tinted
background with bright text tiers is built in HSL (matugen only shapes the 16
ANSI colour slots, with a hue-anchored fallback if it is missing), then every
emitted colour is checked against WCAG contrast so the readout stays legible even
where the wallpaper glows through blur and transparency. The pill JSON carries
surfaces, accent and the contrast-matched text.
"""
import colorsys
import json
import re
import subprocess
import sys
from pathlib import Path

CACHE = Path.home() / ".cache" / "dynamique-island"

SURF_NAMES = ["surface", "surface_container_low", "surface_container",
              "surface_container_high", "surface_container_highest", "outline_variant"]
DARK_STEPS = [0.0, 0.022, 0.038, 0.065, 0.100, 0.225]


def analyze(wallpaper):
    out = subprocess.run(
        ["magick", wallpaper, "-alpha", "off", "-resize", "200x200", "-colors", "48",
         "-format", "%c", "histogram:info:-"],
        capture_output=True, text=True).stdout
    buckets, total, lum, chroma = {}, 0, 0.0, 0
    for line in out.splitlines():
        m = re.search(r"\s*(\d+):\s*\([^)]*\)\s*#([0-9A-Fa-f]{6})", line)
        if not m:
            continue
        count, hex_str = int(m.group(1)), m.group(2)
        r, g, b = (int(hex_str[i:i + 2], 16) / 255 for i in (0, 2, 4))
        h, l, s = colorsys.rgb_to_hls(r, g, b)
        total += count
        lum += count * l
        if s < 0.15 or l < 0.05 or l > 0.92:
            continue
        chroma += count
        bucket = buckets.setdefault((int(h * 360) // 30) % 12, {"wsat": 0.0, "best": None})
        bucket["wsat"] += count * s
        score = count * s * (1 if 0.12 < l < 0.55 else 0.4)
        if not bucket["best"] or score > bucket["best"][0]:
            bucket["best"] = (score, h, s)
    mean_l = lum / total if total else 0.0
    if not buckets or chroma < 0.08 * total:
        return None, 0.0, mean_l
    win = max(buckets.values(), key=lambda v: v["wsat"])
    return win["best"][1], win["best"][2], mean_l


def matugen_scheme():
    """Style de palette choisi dans Réglages › Apparence › Matugen (flags.json)."""
    try:
        flags = Path.home() / ".local" / "state" / "dynamique-island" / "flags.json"
        scheme = json.loads(flags.read_text()).get("matugenScheme", "")
    except (OSError, ValueError):
        return "scheme-tonal-spot"
    return scheme if re.fullmatch(r"scheme-[a-z-]+", scheme or "") else "scheme-tonal-spot"


def matugen_json(args):
    if "-t" not in args:
        args = [*args, "-t", matugen_scheme()]
    out = subprocess.run(
        ["matugen", *args, "-j", "hex", "--dry-run"],
        capture_output=True, text=True, check=True,
    )
    return json.loads(out.stdout)


def tint(hue, sat, light):
    r, g, b = colorsys.hls_to_rgb(hue % 1.0, max(0.0, min(1.0, light)), max(0.0, min(1.0, sat)))
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def lerp(x, x0, x1, y0, y1):
    t = max(0.0, min(1.0, (x - x0) / (x1 - x0)))
    return y0 + t * (y1 - y0)


def rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def to_hex(v):
    return "#%02x%02x%02x" % tuple(round(c * 255) for c in v)


def lum(h):
    lin = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb(h)]
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


def contrast(a, b):
    l1, l2 = lum(a), lum(b)
    lo, hi = min(l1, l2), max(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def mix(c1, c2, t):
    a, b = rgb(c1), rgb(c2)
    return to_hex(tuple(a[i] + (b[i] - a[i]) * t for i in range(3)))


def material_pill(data, mode):
    """
    Map matugen's Material role names onto the flat keys Dyn.qml expects.
    Surfaces/primary/outline come straight from matugen (real HCT contrast
    guarantees instead of hand-tinted HSL). The handful of island-only text
    tiers with no Material equivalent (bright/subtle/dim/faint/tick_rest) are
    derived from on_surface/on_surface_variant with the same relative ordering
    the old hand-tuned ramp used.
    """
    colors = data["colors"]
    role = lambda name: colors[name][mode]["color"]
    pill = {
        "surface": role("surface"),
        "surface_container": role("surface_container"),
        "surface_container_low": role("surface_container_low"),
        "surface_container_high": role("surface_container_high"),
        "surface_container_highest": role("surface_container_highest"),
        "primary": role("primary"),
        "primary_container": role("primary_container"),
        "on_primary_container": role("on_primary_container"),
        "outline": role("outline"),
        "outline_variant": role("outline_variant"),
    }
    on_surface = role("on_surface")
    on_surface_variant = role("on_surface_variant")
    pill["cream"] = on_surface
    pill["bright"] = mix(on_surface, "#ffffff", 0.15)
    pill["icon_dim"] = on_surface_variant
    pill["tick_rest"] = mix(on_surface, on_surface_variant, 0.5)
    pill["subtle"] = mix(on_surface, pill["surface"], 0.30)
    pill["dim"] = mix(on_surface, pill["surface"], 0.50)
    pill["faint"] = mix(on_surface, pill["surface"], 0.65)
    return pill


def generate_pill_material(manual, hue, sat, chromatic, mode, wallpaper):
    # scheme-monochrome garde un gris neutre pur (aucune teinte), reserve au
    # cas vraiment achromatique (curseur Manuel a 0, photo sans couleur
    # dominante). Le defaut (tonal-spot) ailleurs donne un accent bien plus vif
    # que scheme-neutral (teste : bleu vif vs gris-bleu delave) tout en gardant
    # des surfaces tres sombres et peu saturees en mode noir profond.
    args_extra = ["-t", "scheme-monochrome"] if not chromatic else []
    if manual:
        seed = tint(hue, sat, 0.5) if chromatic else "#787878"
        data = matugen_json(["color", "hex", seed, "-m", mode, *args_extra])
    else:
        data = matugen_json(["image", wallpaper, "-m", mode,
                              "--source-color-index", "0", *args_extra])
    return material_pill(data, mode)


def ensure_contrast(color, bg, ratio):
    """Brighten a colour until it clears ratio:1 against bg, keeping its hue."""
    if contrast(color, bg) >= ratio:
        return color
    h, l, s = colorsys.rgb_to_hls(*rgb(color))
    lo, hi = l, 1.0
    for _ in range(28):
        mid = (lo + hi) / 2
        if contrast(to_hex(colorsys.hls_to_rgb(h, mid, s)), bg) >= ratio:
            hi = mid
        else:
            lo = mid
    return to_hex(colorsys.hls_to_rgb(h, hi, s))


def render_fastfetch(pill):
    """
    Recolour the fastfetch readout from the same pill palette. fastfetch has no
    daemon, so writing the rendered config is enough, the next run picks it up.
    The accent drives the keys and the torii, the surface ramp the lantern body,
    and a dim text tone the section rules, so it tracks the wallpaper like the
    pill and terminal do.
    """
    ff = Path.home() / ".config" / "fastfetch"
    tmpl = ff / "config.jsonc.in"
    if not tmpl.is_file():
        return
    seq = lambda h: "%d;%d;%d" % tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
    repl = {
        "__LANTERN__": str(ff / "lantern.txt"),
        "__KEYS__": seq(pill["primary"]),
        "__SEP__": seq(pill["dim"]),
        "__LOGO1__": seq(pill["primary"]),
        "__LOGO2__": seq(pill["on_primary_container"]),
        "__LOGO3__": seq(pill["surface_container"]),
        "__LOGO4__": seq(pill["surface_container_high"]),
        "__LOGO5__": seq(pill["subtle"]),
        "__LOGO6__": seq(pill["outline"]),
        "__LOGO7__": seq(pill["bright"]),
    }
    out = tmpl.read_text()
    for key, val in repl.items():
        out = out.replace(key, val)
    (ff / "config.jsonc").write_text(out)


def render_gtk(pill):
    """Couleurs GTK3/GTK4 (thème adw-gtk3 + libadwaita) tirées de la même
    palette matugen que l'île : ~/.cache/dynamique-island/gtk-colors.css, importé
    par ~/.config/gtk-3.0/gtk.css et ~/.config/gtk-4.0/gtk.css."""
    p = pill
    roles = {
        "accent_color": p["primary"],
        "accent_bg_color": p["primary"],
        "accent_fg_color": p["surface"],
        "window_bg_color": p["surface"],
        "window_fg_color": p["cream"],
        "view_bg_color": p["surface_container_low"],
        "view_fg_color": p["cream"],
        "headerbar_bg_color": p["surface_container"],
        "headerbar_fg_color": p["cream"],
        "headerbar_border_color": p["outline_variant"],
        "headerbar_backdrop_color": p["surface"],
        "headerbar_shade_color": "rgba(0, 0, 0, 0.36)",
        "sidebar_bg_color": p["surface_container_low"],
        "sidebar_fg_color": p["cream"],
        "sidebar_backdrop_color": p["surface"],
        "secondary_sidebar_bg_color": p["surface_container_low"],
        "secondary_sidebar_fg_color": p["cream"],
        "card_bg_color": p["surface_container"],
        "card_fg_color": p["cream"],
        "card_shade_color": "rgba(0, 0, 0, 0.36)",
        "dialog_bg_color": p["surface_container_high"],
        "dialog_fg_color": p["cream"],
        "popover_bg_color": p["surface_container_high"],
        "popover_fg_color": p["cream"],
        "popover_shade_color": "rgba(0, 0, 0, 0.25)",
        "thumbnail_bg_color": p["surface_container_high"],
        "thumbnail_fg_color": p["cream"],
        "shade_color": "rgba(0, 0, 0, 0.36)",
        "scrollbar_outline_color": "rgba(0, 0, 0, 0.5)",
        "borders": p["outline_variant"],
        # Noms GTK3 classiques (thèmes et gtk.css perso)
        "theme_bg_color": p["surface"],
        "theme_fg_color": p["cream"],
        "theme_base_color": p["surface_container_low"],
        "theme_text_color": p["cream"],
        "theme_selected_bg_color": p["primary"],
        "theme_selected_fg_color": p["surface"],
        "theme_unfocused_bg_color": p["surface"],
        "theme_unfocused_fg_color": p["subtle"],
        "insensitive_fg_color": p["dim"],
        "background": p["surface"],
        "foreground": p["cream"],
    }
    css = "/* Généré par wallcolors.py (palette matugen de l'île) — ne pas éditer. */\n"
    css += "".join("@define-color %s %s;\n" % kv for kv in roles.items())
    (CACHE / "gtk-colors.css").write_text(css)
    # GTK ≥ 4.16 / libadwaita ≥ 1.6 lisent aussi des variables CSS (accent…).
    v4 = ["accent_color", "accent_bg_color", "accent_fg_color", "window_bg_color",
          "window_fg_color", "view_bg_color", "view_fg_color", "headerbar_bg_color",
          "headerbar_fg_color", "headerbar_backdrop_color", "sidebar_bg_color",
          "sidebar_fg_color", "card_bg_color", "card_fg_color", "dialog_bg_color",
          "dialog_fg_color", "popover_bg_color", "popover_fg_color"]
    css4 = css + ":root {\n" + "".join("    --%s: %s;\n" % (k.replace("_", "-"), roles[k]) for k in v4) + "}\n"
    (CACHE / "gtk4-colors.css").write_text(css4)


def render_qt(pill):
    """Thème Qt tiré de la palette matugen de l'île :
    - Kvantum « matugen » : le thème catppuccin mauve (kvantum-template/)
      dont les couleurs catppuccin sont remplacées par la palette ;
    - schémas qt5ct/qt6ct « matugen » (palette Qt standard)."""
    p = pill
    home = Path.home()
    tpl = Path(__file__).resolve().parent / "kvantum-template"
    cat = {
        "#1E1E2E": p["surface_container_low"], "#181825": p["surface"],
        "#11111B": p["surface"], "#313244": p["surface_container_high"],
        "#45475A": p["surface_container_highest"], "#585B70": p["outline_variant"],
        "#6C7086": p["faint"], "#7F849C": p["dim"], "#9399B2": p["dim"],
        "#A6ADC8": p["subtle"], "#BAC2DE": p["icon_dim"], "#CDD6F4": p["cream"],
        "#CBA6F7": p["primary"], "#F5E0DC": p["on_primary_container"],
        "#89B4FA": p["on_primary_container"],
    }
    rx = re.compile("|".join(re.escape(k) for k in cat), re.I)
    sub = lambda s: rx.sub(lambda m: cat[m.group(0).upper()], s)
    out = home / ".config/Kvantum/matugen"
    out.mkdir(parents=True, exist_ok=True)
    (out / "matugen.svg").write_text(sub((tpl / "template.svg").read_text()))
    (out / "matugen.kvconfig").write_text(sub((tpl / "template.kvconfig").read_text()))

    # Ordre Qt : WindowText, Button, Light, Midlight, Dark, Mid, Text,
    # BrightText, ButtonText, Base, Window, Shadow, Highlight, HighlightedText,
    # Link, LinkVisited, AlternateBase, NoRole, ToolTipBase, ToolTipText, PlaceholderText
    def row(fg, txt):
        return ", ".join([fg, p["surface_container_high"], p["surface_container_highest"],
                          p["outline_variant"], p["surface"], p["surface_container"], txt,
                          p["bright"], fg, p["surface_container_low"], p["surface"], "#000000",
                          p["primary"], p["surface"], p["primary"], p["on_primary_container"],
                          p["surface_container"], p["surface"], p["surface_container_high"],
                          p["cream"], p["dim"]])
    scheme = ("[ColorScheme]\nactive_colors=%s\ndisabled_colors=%s\ninactive_colors=%s\n"
              % (row(p["cream"], p["cream"]), row(p["dim"], p["dim"]), row(p["cream"], p["cream"])))
    for d in ("qt5ct", "qt6ct"):
        c = home / ".config" / d / "colors"
        c.mkdir(parents=True, exist_ok=True)
        (c / "matugen.conf").write_text(scheme)


# Mode « Sombre » de l'île (--black) : même accent matugen que GTK/Qt
# (Thunar…), mais la pilule garde son fond noir neutre. Les apps reçoivent la
# palette matugen normale ; seul colors.json prend ces surfaces.
BLACK_SURFACES = {
    "surface": "#0a0a0a", "surface_container_low": "#101010",
    "surface_container": "#151515", "surface_container_high": "#1c1c1d",
    "surface_container_highest": "#262626", "outline_variant": "#2f2f2f",
    "outline": "#4a4b4b",
}


def obsidian_banner(wallpaper):
    """Bandeau de la page de garde Obsidian : le fond d'écran réduit, très flouté et assombri, en JPEG léger
    (~10 Ko) encodé en data: URI dans matugen-obsidian.css (variable --accueil-fond). « none » si PIL ou l'image manque."""
    import base64
    import io
    if not wallpaper:
        return "none"
    try:
        from PIL import Image, ImageEnhance, ImageFilter
        im = Image.open(wallpaper).convert("RGB")
        w, h = im.size
        tw, th = 960, 200
        k = max(tw / w, th / h)
        im = im.resize((max(tw, round(w * k)), max(th, round(h * k))))
        l, t = (im.width - tw) // 2, (im.height - th) // 2
        im = im.crop((l, t, l + tw, t + th)).filter(ImageFilter.GaussianBlur(16))
        im = ImageEnhance.Brightness(im).enhance(0.7)
        buf = io.BytesIO()
        im.save(buf, "JPEG", quality=55, optimize=True)
        return 'url("data:image/jpeg;base64,%s")' % base64.b64encode(buf.getvalue()).decode("ascii")
    except Exception:
        return "none"


def render_obsidian(pill, wallpaper=None):
    """Couleurs Obsidian : matugen-obsidian.css (variables --mat-* + variables
    natives d'Obsidian) écrit dans le dossier snippets de chaque vault déclaré
    dans ~/.config/obsidian/obsidian.json, plus la copie de
    obsidian-template/obsidian-esthetique.css (typographie, callouts, tableaux)."""
    import os
    import shutil
    import tempfile
    p = pill

    def trip(h):
        return "%d, %d, %d" % tuple(round(c * 255) for c in rgb(h))

    def hsl(h):
        r, g, b = rgb(h)
        hh, ll, ss = colorsys.rgb_to_hls(r, g, b)
        return round(hh * 360), round(ss * 100), round(ll * 100)

    # Couleurs sémantiques des callouts, tirées vers l'accent pour rester harmonieuses.
    sem = {}
    for name, hue in (("info", 215), ("success", 150), ("warning", 38), ("danger", 4)):
        sem[name] = mix(tint(hue / 360.0, 0.62, 0.68), p["primary"], 0.15)
    ah, as_, al = hsl(p["primary"])
    v = {
        "surface": p["surface"],
        "surface-low": p["surface_container_low"],
        "surface-container": p["surface_container"],
        "surface-high": p["surface_container_high"],
        "surface-highest": p["surface_container_highest"],
        "outline": p["outline"],
        "outline-variant": p["outline_variant"],
        "primary": p["primary"],
        "primary-container": p["primary_container"],
        "on-primary-container": p["on_primary_container"],
        "text": p["cream"],
        "text-bright": p["bright"],
        "text-muted": p["subtle"],
        "text-dim": p["dim"],
        "text-faint": p["faint"],
    }
    lines = ["/* Généré par wallcolors.py (palette matugen de l'île) — ne pas éditer. */",
             "body, body.theme-dark {"]
    lines += ["  --mat-%s: %s;" % kv for kv in v.items()]
    lines += ["  --mat-primary-rgb: %s;" % trip(p["primary"])]
    for name, col in sem.items():
        lines += ["  --mat-%s: %s;" % (name, col), "  --mat-%s-rgb: %s;" % (name, trip(col))]
    lines += [
        "  --accent-h: %d; --accent-s: %d%%; --accent-l: %d%%;" % (ah, as_, al),
        "  --color-accent: var(--mat-primary);",
        "  --color-accent-1: color-mix(in srgb, var(--mat-primary) 85%, white);",
        "  --color-accent-2: color-mix(in srgb, var(--mat-primary) 70%, white);",
        "  --interactive-accent: var(--mat-primary);",
        "  --interactive-accent-hover: color-mix(in srgb, var(--mat-primary) 85%, white);",
        "  --interactive-normal: var(--mat-surface-high);",
        "  --interactive-hover: var(--mat-surface-highest);",
        "  --text-on-accent: var(--mat-surface);",
        "  --text-accent: var(--mat-primary);",
        "  --text-accent-hover: color-mix(in srgb, var(--mat-primary) 80%, white);",
        "  --text-normal: var(--mat-text);",
        "  --text-muted: var(--mat-text-muted);",
        "  --text-faint: var(--mat-text-dim);",
        "  --text-selection: color-mix(in srgb, var(--mat-primary) 30%, transparent);",
        "  --background-primary: var(--mat-surface);",
        "  --background-primary-alt: var(--mat-surface-low);",
        "  --background-secondary: var(--mat-surface-low);",
        "  --background-secondary-alt: var(--mat-surface-container);",
        "  --background-modifier-border: var(--mat-outline-variant);",
        "  --background-modifier-border-hover: var(--mat-outline);",
        "  --background-modifier-border-focus: var(--mat-primary);",
        "  --background-modifier-hover: color-mix(in srgb, var(--mat-primary) 9%, transparent);",
        "  --background-modifier-active-hover: color-mix(in srgb, var(--mat-primary) 16%, transparent);",
        "  --background-modifier-form-field: var(--mat-surface-container);",
        "  --background-modifier-cover: color-mix(in srgb, var(--mat-surface) 70%, transparent);",
        "  --divider-color: var(--mat-outline-variant);",
        "  --titlebar-background: var(--mat-surface);",
        "  --titlebar-background-focused: var(--mat-surface);",
        "  --tab-container-background: var(--mat-surface);",
        "  --code-background: var(--mat-surface-container);",
        "  --code-normal: var(--mat-text);",
        "  --blockquote-border-color: var(--mat-primary);",
        "  --link-color: var(--mat-primary);",
        "  --link-external-color: var(--mat-primary);",
        "  --graph-line: var(--mat-outline-variant);",
        "  --graph-node: var(--mat-text-dim);",
        "  --graph-node-focused: var(--mat-primary);",
        "  --graph-node-tag: var(--mat-success);",
        "  --graph-node-attachment: var(--mat-warning);",
        "  --accueil-fond: %s;" % obsidian_banner(wallpaper),
        "}", ""]
    css = "\n".join(lines)

    template = Path(__file__).resolve().parent / "obsidian-template" / "obsidian-esthetique.css"
    cfg = Path.home() / ".config" / "obsidian" / "obsidian.json"
    try:
        vaults = [Path(x["path"]) for x in json.loads(cfg.read_text()).get("vaults", {}).values()]
    except (OSError, ValueError):
        return
    for vault in vaults:
        snip = vault / ".obsidian" / "snippets"
        if not (vault / ".obsidian").is_dir():
            continue
        snip.mkdir(exist_ok=True)
        target = snip / "matugen-obsidian.css"
        if not target.exists() or target.read_text() != css:
            fd, tmp = tempfile.mkstemp(dir=str(snip), prefix=".matugen.", suffix=".tmp")
            with os.fdopen(fd, "w") as f:
                f.write(css)
            os.chmod(tmp, 0o644)
            os.replace(tmp, target)
        if template.is_file():
            dest = snip / "obsidian-esthetique.css"
            if not dest.exists() or dest.read_text() != template.read_text():
                shutil.copyfile(template, dest)


def render_kuma(pill):
    """Thème de la page de statut Uptime Kuma (kuma.example.com/status/homelab) :
    variables --d-* tirées de la palette + gabarit kuma-template/kuma-esthetique.css,
    et un logo SVG aux mêmes couleurs, écrits dans ~/.cache/dynamique-island/kuma/.
    L'envoi vers Caddy (CT 107) se fait en arrière-plan par kuma-theme-push.sh,
    qui ne fait rien si rien n'a changé ou si le homelab est injoignable."""
    import os
    p = pill
    out = CACHE / "kuma"
    out.mkdir(parents=True, exist_ok=True)
    template = Path(__file__).resolve().parent / "kuma-template" / "kuma-esthetique.css"
    if not template.is_file():
        return

    def trip(h):
        return "%d, %d, %d" % tuple(round(c * 255) for c in rgb(h))

    # Couleurs d'état de l'île (Theme.stateGood/Mid/Bad), à peine tirées vers l'accent.
    good = mix("#63c27f", p["primary"], 0.10)
    mid = mix("#eea24a", p["primary"], 0.10)
    bad = mix("#e0533f", p["primary"], 0.10)
    info = mix(tint(215 / 360.0, 0.62, 0.68), p["primary"], 0.15)
    v = {
        "bg": p["surface"],
        "bg-low": p["surface_container_low"],
        "card": p["surface_container"],
        "card-high": p["surface_container_high"],
        "card-highest": p["surface_container_highest"],
        "line": p["outline_variant"],
        "outline": p["outline"],
        "accent": p["primary"],
        "accent-rgb": trip(p["primary"]),
        "accent-deep": p["primary_container"],
        "accent-deep-rgb": trip(p["primary_container"]),
        "on-accent-deep": p["on_primary_container"],
        "text": p["cream"],
        "text-bright": p["bright"],
        "text-soft": p["subtle"],
        "text-dim": p["dim"],
        "text-faint": p["faint"],
        "good": good, "good-rgb": trip(good),
        "mid": mid, "mid-rgb": trip(mid),
        "bad": bad, "bad-rgb": trip(bad),
        "info": info, "info-rgb": trip(info),
    }
    head = ["/* Généré par wallcolors.py (render_kuma) : ne pas modifier ici. */", ":root {"]
    head += ["  --d-%s: %s;" % (k, val) for k, val in v.items()]
    head += ["}", ""]
    css = "\n".join(head) + template.read_text()

    # Logo : carré arrondi dégradé (accent profond) et trois baies de serveur.
    logo = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{deep}"/>
      <stop offset="1" stop-color="{card}"/>
    </linearGradient>
  </defs>
  <rect x="2" y="2" width="92" height="92" rx="28" fill="url(#g)"/>
  <rect x="2.5" y="2.5" width="91" height="91" rx="27.5" fill="none" stroke="{accent}" stroke-opacity=".35"/>
  <g fill="{on}">
    <rect x="24" y="24" width="48" height="12" rx="6" fill-opacity=".95"/>
    <rect x="24" y="42" width="48" height="12" rx="6" fill-opacity=".75"/>
    <rect x="24" y="60" width="48" height="12" rx="6" fill-opacity=".55"/>
  </g>
  <g fill="{accent}">
    <circle cx="63" cy="30" r="3"/>
    <circle cx="63" cy="48" r="3"/>
    <circle cx="63" cy="66" r="3"/>
  </g>
</svg>
""".format(deep=p["primary_container"], card=p["surface_container_high"],
           accent=p["primary"], on=p["on_primary_container"])

    for name, content in (("theme.css", css), ("logo.svg", logo)):
        target = out / name
        if not target.exists() or target.read_text() != content:
            target.write_text(content)

    push = Path.home() / ".config" / "Scripts" / "system" / "homelab" / "kuma-theme-push.sh"
    if push.is_file() and os.access(push, os.X_OK):
        subprocess.Popen([str(push)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)


def write_pill(pill):
    """colors.json écrit atomiquement, sous le même verrou que
    generate-dynamique-island-colors.sh (jamais deux écrivains à la fois)."""
    import fcntl
    import os
    import tempfile
    out = CACHE / "colors.json"
    with open(CACHE / ".colors.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        fd, tmp = tempfile.mkstemp(dir=str(CACHE), prefix=".colors.", suffix=".json")
        with os.fdopen(fd, "w") as f:
            f.write(json.dumps(pill, indent=2) + "\n")
        os.chmod(tmp, 0o644)
        os.replace(tmp, out)


def main():
    black = "--black" in sys.argv
    if black:
        sys.argv.remove("--black")
    # Plus de thème clair : l'ancien argument est ignoré.
    if "--light" in sys.argv:
        sys.argv.remove("--light")
    if len(sys.argv) < 2:
        return 1
    manual = sys.argv[1] == "--hue"
    if manual:
        hue = (float(sys.argv[2]) % 360) / 360.0
        mode = sys.argv[3] if len(sys.argv) > 3 else "dark"
        sat = float(sys.argv[4]) if len(sys.argv) > 4 else 0.5
        sat = max(0.0, min(1.0, sat))
        mean_l = 0.05
        chromatic = sat > 0.02
    else:
        wallpaper = sys.argv[1]
        if not Path(wallpaper).is_file():
            return 0
        hue, sat, mean_l = analyze(wallpaper)
        chromatic = hue is not None
        if not chromatic:
            hue, sat = 0.09, 0.0
    CACHE.mkdir(parents=True, exist_ok=True)

    # Toujours sombre (plus de thème clair) : mean_l nuance seulement la base de la palette sombre plus bas.
    material_mode = "dark"

    try:
        pill = generate_pill_material(manual, hue, sat, chromatic, material_mode,
                                       None if manual else wallpaper)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pill = None

    if pill is None:
        # Repli sur l'ancien ramp HSL fait main si matugen est absent ou echoue.
        # Manual mode honours the user's own saturation slider down to 0 (a true
        # neutral deep black at low values) instead of the wallpaper path's floor,
        # which exists only to keep a muted photo from collapsing to flat grey.
        if manual:
            surf_sat = min(sat, 0.45)
        else:
            surf_sat = min(max(sat, 0.30 if chromatic else 0.0), 0.45)
        acc_sat = min(max(sat, 0.30) + 0.12, 0.82) if chromatic else 0.05
        base = lerp(mean_l, 0.0, 0.40, 0.045, 0.20)
        steps, text, acc_l, deep_l, glow_l = DARK_STEPS, DARK_TEXT, 0.70, 0.34, 0.86

        pill = {name: tint(hue, surf_sat, base + step) for name, step in zip(SURF_NAMES, steps)}
        pill["primary"] = tint(hue, acc_sat, acc_l)
        pill["primary_container"] = tint(hue, min(acc_sat + 0.08, 0.9), deep_l)
        pill["on_primary_container"] = tint(hue, min(acc_sat, 0.45), glow_l)
        pill["outline"] = tint(hue, surf_sat, base + 0.35)
        for key, (lit, st) in zip(TEXT_KEYS, text):
            pill[key] = tint(hue, st, lit)

    if black:
        write_pill(dict(pill, **BLACK_SURFACES))
    else:
        write_pill(pill)
    render_fastfetch(pill)
    try:
        render_gtk(pill)
    except (OSError, KeyError):
        pass
    try:
        render_qt(pill)
    except (OSError, KeyError):
        pass
    try:
        render_obsidian(pill, None if manual else wallpaper)
    except (OSError, KeyError, ValueError):
        pass
    try:
        render_kuma(pill)
    except (OSError, KeyError, ValueError):
        pass

    if black:
        # Sombre : terminal, bordures Hyprland et ghostty restent sur pywal
        # (generate-kitty/hyprland-colors.sh), comme avant.
        return 0
    try:
        # Terminal ramp: always a near-black, hue-tinted background with bright
        # text tiers, so a transparent + blurred terminal stays legible no matter
        # what the wallpaper glows through the gaps. base04 clears ~4.5:1 and the
        # text tiers above it ~7:1 on the background.
        ramp = [(0.035, 0.045), (0.07, 0.05), (0.14, 0.05), (0.33, 0.06),
                (0.47, 0.06), (0.62, 0.06), (0.76, 0.05), (0.90, 0.05)]
        b = {"base%02x" % i: tint(hue, s, l) for i, (l, s) in enumerate(ramp)}
        b00 = b["base00"]
        # matugen shapes the 16 ANSI slots; a hue-anchored ramp covers its absence.
        try:
            seed = tint(hue, sat, 0.45) if chromatic else "#787878"
            theme = matugen_json(["color", "hex", seed, "-m", "dark"])
            ansi = [theme["base16"]["base%02x" % i]["dark"]["color"]
                    for i in range(8, 16)]
        except (OSError, ValueError, KeyError, subprocess.SubprocessError):
            ansi = [tint(h, s, l) for (h, s, l) in (
                (0.00, 0.55, 0.70), (0.062, 0.55, 0.68), (0.14, 0.50, 0.70),
                (0.33, 0.47, 0.68), (0.50, 0.45, 0.65), (0.60, 0.50, 0.70),
                (0.76, 0.50, 0.70), (0.083, 0.60, 0.60))]
        for i, c in enumerate(ansi):
            b["base%02x" % (8 + i)] = ensure_contrast(c, b00, 3.0)

        (CACHE / "hypr-colors.lua").write_text(
            'return {\n    active = "%s",\n    inactive = "%s",\n}\n'
            % (pill["primary"], b["base01"]))

        lines = [
            f'background = {b["base00"]}',
            f'foreground = {b["base07"]}',
            f'cursor-color = {pill["primary"]}',
            f'selection-background = {b["base02"]}',
            f'selection-foreground = {b["base07"]}',
        ]
        for i in range(16):
            lines.append(f'palette = {i}={b["base%02x" % i]}')
        (CACHE / "ghostty-colors").write_text("\n".join(lines) + "\n")

        kitty_lines = [
            f'background {b["base00"]}',
            f'foreground {b["base07"]}',
            f'cursor {pill["primary"]}',
            f'selection_background {b["base02"]}',
            f'selection_foreground {b["base07"]}',
        ]
        for i in range(16):
            kitty_lines.append(f'color{i} {b["base%02x" % i]}')
        (CACHE / "kitty-colors").write_text("\n".join(kitty_lines) + "\n")
    except (OSError, subprocess.SubprocessError):
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
