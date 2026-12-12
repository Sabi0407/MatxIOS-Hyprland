#!/usr/bin/env bash
# doublons.sh — cherche les fichiers en double : CONTENU identique, jamais seulement le même nom
# (deux fichiers « video (1).mp4 » et « video (2).mp4 » de contenus différents ne sont pas des doublons).
#
#   doublons.sh [options] DOSSIER...
#     -m TAILLE   ignorer les fichiers plus petits (défaut 1M ; 0 = tout)
#     -c          ranger les doubles : garde un exemplaire de chaque groupe et DÉPLACE les autres dans
#                 ~/Téléchargements/doublons/<date>/ (un sous-dossier par groupe, avec un lien vers
#                 l'exemplaire gardé, un rapport et un script « remettre.sh » pour tout annuler), après
#                 confirmation : tu vérifies à la main, rien n'est effacé
#     -g          avec -c : mettre les doubles à la corbeille au lieu de les déplacer
#     -k DOSSIER  dossier protégé (répétable) : ses fichiers sont gardés en priorité et ne sont
#                 JAMAIS mis à la corbeille (ex. la bibliothèque de référence)
#     -a SECONDES ignorer les fichiers modifiés depuis moins de N secondes (défaut 120 :
#                 téléchargement ou copie en cours)
#     -x MOTIF    ignorer les chemins qui correspondent à ce motif shell (répétable)
#     -H          parcourir aussi les dossiers cachés (.config, .local… : ignorés par défaut)
#     -T          parcourir aussi les exports Telegram / pages web enregistrées (ignorés par défaut :
#                 leurs fichiers sont appelés par nom depuis les pages HTML / JSON de l'export)
#     -o FICHIER  écrire aussi le rapport dans FICHIER
#
# Méthode (rapide même sur des centaines de Go) :
#   1. regroupe par taille exacte (un fichier de taille unique n'a pas de double) ;
#   2. parmi les mêmes tailles, empreinte rapide (début + milieu + fin, 3 × 64 Kio) ;
#   3. confirme par l'empreinte SHA-256 complète (un fichier modifié pendant la lecture est écarté) ;
#   4. avant toute suppression : comparaison octet par octet.
#
# Garde-fous (un « faux » double ne doit jamais être écarté) :
#   • le nom ne compte jamais pour décider que deux fichiers sont identiques, seul le contenu compte ;
#   • les liens physiques (même fichier sous deux noms) et les chemins vus deux fois (dossiers qui
#     se recouvrent) ne sont pas des doublons : les supprimer ne libérerait rien ;
#   • liens symboliques, dossiers cachés, .git, node_modules, dossiers de synchro (.stfolder,
#     .stversions) et téléchargements en cours (.part, .crdownload…) sont ignorés ;
#   • un dossier contenant l'index d'un export (messages*.html, result.json, export_results.html) est
#     ignoré en entier (-T pour l'inclure) ;
#   • à la suppression, deux catégories : les COPIES (même nom, à « (1) », « - Copie » près : proposées
#     d'office) et les doubles de NOM DIFFÉRENT (même contenu, autre nom : jamais sans une réponse
#     explicite « t »), car un fichier peut être appelé par son nom ailleurs ;
#   • avant chaque déplacement : l'exemplaire gardé existe encore, le double n'a pas changé
#     depuis l'analyse, ce n'est pas le même fichier, et les deux sont identiques octet par octet ;
#   • le dossier « doublons » n'est jamais re-analysé ; un dossier protégé (-k) n'est jamais touché ;
#     rien n'est déplacé sans -c ni sans confirmation.
set -u
MIN="1M"; CLEAN=0; OUT=""; AGE=120; HIDDEN=0; EXPORTS=0; TRASH=0
KEEP=(); EXCL=()
while getopts "m:cgk:a:x:HTo:h" o; do
    case "$o" in
        m) MIN="$OPTARG" ;;
        c) CLEAN=1 ;;
        g) TRASH=1 ;;
        k) KEEP+=("$OPTARG") ;;
        a) AGE="$OPTARG" ;;
        x) EXCL+=("$OPTARG") ;;
        H) HIDDEN=1 ;;
        T) EXPORTS=1 ;;
        o) OUT="$OPTARG" ;;
        *) sed -n '2,42p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    esac
done
shift $((OPTIND - 1))
(( $# )) || { echo "usage : doublons.sh [-m 1M] [-c [-g]] [-k protégé] [-a 120] [-x motif] [-H] [-T] [-o rapport.txt] DOSSIER..." >&2; exit 2; }
[[ "$AGE" =~ ^[0-9]+$ ]] || { echo "-a attend un nombre de secondes" >&2; exit 2; }
for d in "$@" ${KEEP[@]+"${KEEP[@]}"}; do [[ -d "$d" ]] || { echo "Dossier introuvable : $d" >&2; exit 1; }; done
if (( CLEAN )); then
    for d in "$@"; do
        r="$(realpath -- "$d")"
        if [[ "$r" == "/" || "$r" == "$HOME" || "$r" == "/home" || "$r" == "/usr" || "$r" == "/etc" || "$r" == "/var" ]]; then
            echo "Refus de supprimer depuis « $r » : choisis un sous-dossier." >&2; exit 1
        fi
    done
fi

B=$'\e[1m'; D=$'\e[2m'; G=$'\e[32m'; Y=$'\e[33m'; R=$'\e[0m'
[[ -t 1 ]] || { B=""; D=""; G=""; Y=""; R=""; }

# Dossiers protégés et motifs d'exclusion passent par l'environnement (un par ligne).
DBL_KEEP="$(printf '%s\n' ${KEEP[@]+"${KEEP[@]}"})" DBL_EXCL="$(printf '%s\n' ${EXCL[@]+"${EXCL[@]}"})" DBL_EXPORTS="$EXPORTS" DBL_TRASH="$TRASH" \
python3 -I - "$MIN" "$CLEAN" "$OUT" "$AGE" "$HIDDEN" "$B" "$D" "$G" "$Y" "$R" "$@" <<'PY'
import collections, fnmatch, filecmp, hashlib, os, re, shutil, subprocess, sys, time
mn, clean, out, age, hidden, B, D, G, Y, R, *dirs = sys.argv[1:]
clean = clean == "1"; age = int(age); hidden = hidden == "1"
with_exports = os.environ.get("DBL_EXPORTS") == "1"
use_trash = os.environ.get("DBL_TRASH") == "1"
try:
    dl = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip()
except OSError:
    dl = ""
DEST_ROOT = os.path.realpath(os.environ.get("DBL_DEST") or os.path.join(
    dl if dl and dl != os.path.expanduser("~") else os.path.expanduser("~/Téléchargements"), "doublons"))
keep_dirs = [os.path.realpath(x) for x in os.environ.get("DBL_KEEP", "").split("\n") if x]
excl = [x for x in os.environ.get("DBL_EXCL", "").split("\n") if x]
units = {"K": 1 << 10, "M": 1 << 20, "G": 1 << 30}
mn = mn.upper().rstrip("O").rstrip("B")
minsize = int(float(mn[:-1]) * units[mn[-1]]) if mn and mn[-1] in units else int(mn or 0)
C = 64 * 1024
SKIP_DIRS = {".git", ".svn", ".hg", "node_modules", "lost+found", ".stfolder", ".stversions", "__pycache__"}
SKIP_EXT = (".part", ".crdownload", ".tmp", ".temp", ".!qb", ".aria2", ".download", ".partial", ".swp")
EXPORT_INDEX = re.compile(r"^(messages\d*\.html|result\.json|export_results\.html)$", re.I)
now = time.time()

def human(b):
    for u in ("o", "Ko", "Mo", "Go", "To"):
        if b < 1024 or u == "To":
            return f"{b:.1f} {u}".replace(".0 ", " ").replace(".", ",")
        b /= 1024

def status(msg):
    if sys.stderr.isatty():
        sys.stderr.write("\r\033[K" + msg[:110]); sys.stderr.flush()

def protected(p):
    rp = os.path.realpath(p)
    return any(rp == k or rp.startswith(k + os.sep) for k in keep_dirs)

COPY = re.compile(r"(\s*\(\d+\)|\s*[-_]?\s*(copie|copy)(\s*\(?\d+\)?)?)+$", re.I)
def norm(path):
    """Nom « de base » : sans les suffixes de copie ('(1)', ' - Copie', ' copy 2'), insensible à la casse."""
    stem, ext = os.path.splitext(os.path.basename(path))
    return (COPY.sub("", stem).strip() or stem).lower() + ext.lower()

# 1. inventaire : tailles. Un fichier n'est compté qu'une fois (même inode = lien physique ou dossier vu deux fois).
bysize = collections.defaultdict(list); n = 0
seen_ino = {}; linked = 0; skipped_new = 0; unreadable = []; export_dirs = []
roots = []
for d in dirs + keep_dirs:                      # les dossiers protégés sont analysés aussi (comme références)
    rd = os.path.realpath(d)
    if rd not in roots: roots.append(rd)
for root in roots:
    for dp, dn, fn in os.walk(root, onerror=lambda e: unreadable.append(e.filename)):
        if dp == DEST_ROOT or dp.startswith(DEST_ROOT + os.sep):      # déjà rangés : jamais re-analysés
            dn[:] = []; continue
        if not with_exports and any(EXPORT_INDEX.match(f) for f in fn):
            export_dirs.append(dp); dn[:] = []; continue
        dn[:] = [x for x in dn if x not in SKIP_DIRS and not x.startswith(".Trash")
                 and (hidden or not x.startswith("."))]
        for f in fn:
            p = os.path.join(dp, f)
            if f.lower().endswith(SKIP_EXT) or (not hidden and f.startswith(".")):
                continue
            if excl and any(fnmatch.fnmatch(p, m) or fnmatch.fnmatch(f, m) for m in excl):
                continue
            try:
                st = os.stat(p, follow_symlinks=False)
            except OSError:
                unreadable.append(p); continue
            if os.path.islink(p) or not os.path.isfile(p) or st.st_size < max(1, minsize):
                continue
            if now - st.st_mtime < age:
                skipped_new += 1; continue
            key = (st.st_dev, st.st_ino)
            if key in seen_ino:
                linked += 1; continue
            seen_ino[key] = p
            bysize[st.st_size].append((p, st.st_mtime_ns, st.st_ino)); n += 1
            if n % 500 == 0: status(f"Inventaire : {n} fichiers…")
cands = {s: ps for s, ps in bysize.items() if len(ps) > 1}

# 2. empreinte rapide (filtre seulement : la décision se prend sur SHA-256 puis comparaison octet par octet)
def quick(p, s):
    h = hashlib.blake2b(digest_size=16)
    with open(p, "rb") as f:
        for off in (0, max(0, s // 2 - C // 2), max(0, s - C)):
            f.seek(off); h.update(f.read(C))
    return h.digest()
# 3. empreinte complète
def full(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        while chunk := f.read(4 << 20):
            h.update(chunk)
    return h.hexdigest()

def meta(p):
    st = os.stat(p, follow_symlinks=False)
    return (st.st_size, st.st_mtime_ns, st.st_ino)

groups = []; done = 0; changed = 0; total = sum(len(v) for v in cands.values())
for s, ents in sorted(cands.items(), reverse=True):
    q = collections.defaultdict(list)
    for p, mt, ino in ents:
        done += 1; status(f"Comparaison {done}/{total} : {os.path.basename(p)}")
        try: q[quick(p, s)].append((p, mt, ino))
        except OSError: unreadable.append(p)
    for qs in q.values():
        if len(qs) < 2: continue
        fh = collections.defaultdict(list)
        for p, mt, ino in qs:
            status(f"Vérification SHA-256 : {os.path.basename(p)} ({human(s)})")
            try:
                h = full(p)
                if meta(p) != (s, mt, ino):      # modifié pendant la lecture : écarté
                    changed += 1; continue
                fh[h].append((p, mt, ino))
            except OSError:
                unreadable.append(p)
        for h, same in fh.items():
            if len(same) > 1:
                # À garder : d'abord un exemplaire d'un dossier protégé, puis le plus ancien, puis chemin le plus court.
                same.sort(key=lambda e: (0 if protected(e[0]) else 1, e[1], len(e[0]), e[0]))
                groups.append((s, h, same))
status(""); sys.stderr.write("\r\033[K") if sys.stderr.isatty() else None

def kind(keep_path, p):
    return "protégé" if protected(p) else ("copie" if norm(p) == norm(keep_path) else "autre")

lines = []
if not groups:
    lines.append(f"{G}Aucun doublon{R} parmi {n} fichiers (≥ {human(minsize)}).")
else:
    g_copy = sum(s for s, _, v in groups for e in v[1:] if kind(v[0][0], e[0]) == "copie")
    g_other = sum(s for s, _, v in groups for e in v[1:] if kind(v[0][0], e[0]) == "autre")
    lines.append(f"{B}{len(groups)} groupe(s) de doublons{R} parmi {n} fichiers · "
                 f"{B}{human(g_copy)}{R} de copies (même nom)"
                 + (f" + {B}{human(g_other)}{R} de doubles à nom différent" if g_other else "") + "\n")
    for i, (s, h, v) in enumerate(groups, 1):
        lines.append(f"{B}{i}. {human(s)}{R}  {D}sha256 {h[:16]}…{R}")
        for j, (p, mt, ino) in enumerate(v):
            when = time.strftime("%d/%m/%Y", time.localtime(mt / 1e9))
            if j == 0:
                tag = f"{G}garder   {R}"
            else:
                k = kind(v[0][0], p)
                tag = {"protégé": f"{D}protégé  {R}", "copie": f"{Y}copie    {R}", "autre": f"{Y}autre nom{R}"}[k]
            lines.append(f"   {tag} {D}{when}{R}  {p}")
        lines.append("")
notes = []
if linked: notes.append(f"{linked} lien(s) physique(s) / chemin(s) vu(s) deux fois ignoré(s) (même fichier, pas un doublon)")
if export_dirs: notes.append(f"{len(export_dirs)} dossier(s) d'export (index HTML/JSON) ignoré(s) : leurs fichiers sont appelés par nom (-T pour les inclure)")
if skipped_new: notes.append(f"{skipped_new} fichier(s) modifié(s) il y a moins de {age} s ignoré(s)")
if changed: notes.append(f"{changed} fichier(s) modifié(s) pendant l'analyse écarté(s)")
if unreadable: notes.append(f"{len(unreadable)} élément(s) illisible(s) (droits ?) : couverture partielle")
for t in notes: lines.append(f"{D}· {t}{R}")
print("\n".join(lines))
if out:
    with open(out, "w") as f:
        f.write(re.sub(r"\x1b\[[0-9;]*m", "", "\n".join(lines)) + "\n")
    print(f"{D}Rapport écrit dans {out}{R}")

if clean and groups:
    # (garde, double, taille, catégorie, n° du groupe) : jamais un fichier protégé, jamais l'exemplaire gardé.
    todo = [(v[0], e, s, kind(v[0][0], e[0]), gi) for gi, (s, _, v) in enumerate(groups, 1) for e in v[1:]]
    copies = [t for t in todo if t[3] == "copie"]
    others = [t for t in todo if t[3] == "autre"]
    if not copies and not others:
        print("Rien à ranger : tous les doubles sont dans un dossier protégé."); sys.exit(0)
    verbe = "mettre à la corbeille" if use_trash else "déplacer dans « " + DEST_ROOT.replace(os.path.expanduser("~"), "~") + " »"
    q = (f"\n{verbe[:1].upper() + verbe[1:]} {len(copies)} copie(s) de même nom ({human(sum(t[2] for t in copies))}) ? [o/N" if copies
         else "\nAucune copie de même nom. [N")
    if others:
        q += f"/t = {'aussi ' if copies else ''}{verbe} les {len(others)} double(s) de nom différent, {human(sum(t[2] for t in others))}"
    q += "] "
    try:
        with open("/dev/tty", "w") as tw, open("/dev/tty") as tr:
            tw.write(q); tw.flush()
            ans = tr.readline().strip().lower()
    except OSError:
        ans = ""
    chosen = copies + others if ans in ("t", "tout", "tous") else (copies if ans in ("o", "oui", "y", "yes") else [])
    if chosen:
        run = os.path.join(DEST_ROOT, time.strftime("%Y-%m-%d_%H%M%S"))
        ok = 0; refused = 0; moved = []
        for keep, (p, mt, ino), s, cat, gi in chosen:
            kp = keep[0]
            try:
                # 1. le gardé existe encore et n'a pas changé ; 2. le double non plus ; 3. pas le même fichier ; 4. octet par octet.
                if meta(kp) != (s, keep[1], keep[2]) or meta(p) != (s, mt, ino) or os.path.samefile(kp, p) \
                        or not filecmp.cmp(kp, p, shallow=False):
                    raise ValueError("a changé depuis l'analyse")
            except (OSError, ValueError) as e:
                refused += 1; print(f"{Y}ignoré :{R} {p} ({e})"); continue
            if use_trash:
                if subprocess.run(["gio", "trash", "--", p]).returncode == 0: ok += 1
                else: print(f"{Y}impossible :{R} {p}")
                continue
            try:
                gdir = os.path.join(run, f"{gi:02d}")
                os.makedirs(gdir, exist_ok=True)
                link = os.path.join(gdir, "_GARDÉ")
                if not os.path.lexists(link): os.symlink(kp, link)      # le lien n'est jamais pris pour un fichier
                dst = os.path.join(gdir, os.path.basename(p)); k = 1
                while os.path.lexists(dst):
                    stem, ext = os.path.splitext(os.path.basename(p)); dst = os.path.join(gdir, f"{stem} [{k}]{ext}"); k += 1
                try:
                    os.rename(p, dst)                                    # même disque : instantané
                except OSError:                                          # autre disque : copie vérifiée puis retrait
                    shutil.copy2(p, dst)
                    if os.path.getsize(dst) != s or not filecmp.cmp(p, dst, shallow=False):
                        os.unlink(dst); raise OSError("copie non conforme")
                    os.unlink(p)
                moved.append((dst, p, kp, cat)); ok += 1
            except OSError as e:
                print(f"{Y}impossible :{R} {p} ({e})")
        if moved:
            with open(os.path.join(run, "rapport.txt"), "w") as f:
                f.write("Doublons déplacés par doublons.sh — à vérifier à la main.\n"
                        "Chaque sous-dossier = un groupe : le double + un lien « _GARDÉ » vers l'exemplaire resté en place.\n"
                        "Tout est identique octet par octet à l'exemplaire gardé. Pour tout remettre : bash remettre.sh\n\n")
                for dst, orig, kp, cat in moved:
                    f.write(f"[{cat}] {os.path.relpath(dst, run)}\n   origine : {orig}\n   gardé   : {kp}\n")
            with open(os.path.join(run, "remettre.sh"), "w") as f:
                f.write("#!/usr/bin/env bash\n# Remet chaque double à sa place d'origine (ne remplace jamais un fichier existant).\ncd \"$(dirname \"$0\")\" || exit 1\n")
                for dst, orig, kp, cat in moved:
                    q1 = lambda x: "'" + x.replace("'", "'\\''") + "'"
                    f.write(f"mkdir -p -- {q1(os.path.dirname(orig))} && mv -n -- {q1(os.path.relpath(dst, run))} {q1(orig)}\n")
            os.chmod(os.path.join(run, "remettre.sh"), 0o755)
        if use_trash:
            print(f"{G}{ok} fichier(s) mis à la corbeille{R} (récupérables depuis la corbeille)."
                  + (f" {refused} ignoré(s) par sécurité." if refused else ""))
        else:
            print(f"{G}{ok} fichier(s) déplacé(s){R} dans {run}" + (f" ({refused} ignoré(s) par sécurité)." if refused else ".")
                  + f"\nRapport et « remettre.sh » (pour tout annuler) y sont aussi.")
    else:
        print("Rien déplacé.")
PY
