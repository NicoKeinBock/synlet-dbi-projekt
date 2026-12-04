#!/usr/bin/env bash
# Lädt build/*.csv mit SQL*Loader in Oracle. Voraussetzung: sql/schema.sql wurde ausgeführt
# und python3 scripts/prepare_import.py hat build/ erzeugt.
#
# Aufruf aus dem Repo-Ordner:
#   scripts/load_oracle.sh BENUTZER@//HOST:PORT/SERVICE
# Das Passwort wird einmal abgefragt und über eine nur für dich lesbare Parameterdatei an
# sqlldr übergeben (nicht über die Kommandozeile). sqlldr ist Teil von Oracle Instant Client
# (Paket "Tools") bzw. jeder Oracle-Datenbank-Installation.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ $# -ne 1 ] || [[ "$1" != *@* ]]; then
    echo "Aufruf: $0 BENUTZER@//HOST:PORT/SERVICE" >&2
    exit 1
fi
user="${1%%@*}"
connect="${1#*@}"
if [[ "$user" == */* ]]; then          # Passwort schon angegeben (BENUTZER/PASSWORT@...)
    userid="$1"
else
    read -r -s -p "Passwort für $user: " password
    echo
    userid="$user/\"$password\"@$connect"
fi

parfile="$(mktemp)"
trap 'rm -f "$parfile"' EXIT
chmod 600 "$parfile"
printf 'userid=%s\n' "$userid" > "$parfile"

mkdir -p build/log
# Reihenfolge wegen der Fremdschlüssel
for t in gene gene_identifier publication interaction orthology essentiality essentiality_evidence; do
    echo "== $t"
    if ! sqlldr parfile="$parfile" control="sql/load/$t.ctl" log="build/log/$t.log" \
                bad="build/log/$t.bad" silent=all > /dev/null; then
        echo "Fehler beim Laden von $t, siehe build/log/$t.log" >&2
        exit 1
    fi
    grep -m1 -E "Rows? successfully loaded|Zeilen erfolgreich geladen" "build/log/$t.log" || true
done
