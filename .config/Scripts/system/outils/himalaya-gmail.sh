#!/usr/bin/env bash
# Configure himalaya pour un compte Gmail (IMAP + SMTP).
# Le mot de passe d'application est rangé dans le trousseau GNOME (secret-tool),
# jamais écrit en clair dans la config.
set -u

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/himalaya/config.toml"
SECRET=(service himalaya account gmail)

if [ -e "$CONF" ]; then
    echo "Une config existe déjà : $CONF"
    read -rp "La remplacer ? [o/N] " r
    [[ "$r" =~ ^[oOyY]$ ]] || exit 0
    cp "$CONF" "$CONF.avant-$(date +%Y%m%d-%H%M%S)"
fi

read -rp "Adresse Gmail : " email
[[ "$email" == *@* ]] || { echo "Adresse invalide."; exit 1; }
read -rp "Nom affiché comme expéditeur [SRIKANTHAN Sabiran] : " nom
nom=${nom:-SRIKANTHAN Sabiran}
read -rsp "Mot de passe d'application (16 lettres, espaces acceptés) : " pw; echo
pw=${pw// /}
[ ${#pw} -ge 16 ] || { echo "Trop court : il faut le mot de passe d'application, pas celui du compte."; exit 1; }

printf %s "$pw" | secret-tool store --label "Himalaya – Gmail" "${SECRET[@]}" \
    || { echo "Échec de l'enregistrement dans le trousseau (est-il déverrouillé ?)."; exit 1; }
unset pw

mkdir -p "$(dirname "$CONF")"
cat > "$CONF" <<EOF
[accounts.gmail]
default = true
email = "$email"
display-name = "$nom"

imap.server = "imaps://imap.gmail.com:993"
imap.sasl.plain.username = "$email"
imap.sasl.plain.password.command = "secret-tool lookup ${SECRET[*]}"

smtp.server = "smtps://smtp.gmail.com:465"
smtp.sasl.plain.username = "$email"
smtp.sasl.plain.password.command = "secret-tool lookup ${SECRET[*]}"

mailbox.alias.inbox = "INBOX"
EOF
chmod 600 "$CONF"

echo "Test de la connexion…"
if ! himalaya account check -a gmail; then
    echo "La connexion a échoué. Vérifie l'adresse et le mot de passe d'application, puis relance."
    exit 1
fi

# Gmail nomme ses dossiers spéciaux selon la langue du compte (anglais ou français).
boites=$(himalaya mailbox list 2>/dev/null)
alias_si() { # $1 = alias, puis noms possibles
    local a=$1; shift
    for n in "$@"; do
        if grep -qF "[Gmail]/$n" <<<"$boites"; then
            echo "mailbox.alias.$a = \"[Gmail]/$n\"" >> "$CONF"; return
        fi
    done
}
alias_si sent    "Sent Mail" "Messages envoyés"
alias_si drafts  "Drafts" "Brouillons"
alias_si trash   "Trash" "Corbeille"
alias_si archive "All Mail" "Tous les messages"
alias_si spam    "Spam"

echo
echo "C'est prêt. Essaie :"
echo "  himalaya envelope list"
