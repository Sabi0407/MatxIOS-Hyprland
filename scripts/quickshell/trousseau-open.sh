#!/usr/bin/env bash
# Ouvre le trousseau dans l'île (surface « trousseau »), à la place de Seahorse.
# Un fichier en argument (clé .gpg/.pem...) reste confié à Seahorse.
if [ $# -gt 0 ]; then exec seahorse "$@"; fi
exec qs -c dynamique-island ipc call dynamique-island page "" trousseau
