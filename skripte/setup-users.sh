#!/bin/bash
# Erstellt Gruppen und Benutzer aus den CSV-Dateien im Ordner daten.
# Vorhandene Gruppen und Benutzer werden nicht erneut erstellt.
# Zusatzgruppen werden mit | voneinander getrennt.
# Aufruf: sudo ./setup-users.sh [groups.csv] [users.csv]

set -u

# CSV-Dateien standardmäßig relativ zum Speicherort dieses Skripts suchen.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="$SCRIPT_DIR/../daten"
GROUPS_CSV="${1:-$DATA_DIR/groups.csv}"
USERS_CSV="${2:-$DATA_DIR/users.csv}"
LOGFILE="/var/log/setup-users.log"
FEHLER=0

# Zeigt Meldungen im Terminal an und schreibt sie zusätzlich ins Protokoll.
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [$1] $2" | tee -a "$LOGFILE"
}

# Das Skript benötigt Root-Rechte, um Gruppen und Benutzer anzulegen.
if [[ $EUID -ne 0 ]]; then
    echo "Bitte mit sudo ausführen." >&2
    exit 1
fi

# Beide CSV-Dateien müssen vorhanden sein.
for datei in "$GROUPS_CSV" "$USERS_CSV"; do
    if [[ ! -f "$datei" ]]; then
        echo "CSV-Datei nicht gefunden: $datei" >&2
        exit 1
    fi
done

log INFO "Skript gestartet"

# Gruppen zuerst anlegen, weil Benutzer eine Hauptgruppe benötigen.
# Die erste Zeile ist die Kopfzeile; tr entfernt Windows-Zeilenenden.
while IFS=',' read -r gruppe beschreibung; do
    [[ -z "$gruppe" ]] && continue

    if getent group "$gruppe" > /dev/null; then
        log SKIP "Gruppe $gruppe existiert bereits"
    elif groupadd "$gruppe"; then
        log OK "Gruppe $gruppe angelegt ($beschreibung)"
    else
        log FEHLER "Gruppe $gruppe konnte nicht angelegt werden"
        FEHLER=1
    fi
done < <(tail -n +2 "$GROUPS_CSV" | tr -d '\r')

# Benutzer anlegen und anschließend den Zusatzgruppen zuweisen.
while IFS=',' read -r user hauptgruppe zusatzgruppen kommentar; do
    [[ -z "$user" ]] && continue

    if id "$user" &> /dev/null; then
        log SKIP "Benutzer $user existiert bereits"
    elif useradd -m -s /bin/bash -c "$kommentar" -g "$hauptgruppe" "$user"; then
        log OK "Benutzer $user angelegt (Hauptgruppe: $hauptgruppe)"
    else
        log FEHLER "Benutzer $user konnte nicht angelegt werden"
        FEHLER=1
        continue
    fi

    # Nur Gruppen hinzufügen, in denen der Benutzer noch kein Mitglied ist.
    IFS='|' read -ra liste <<< "$zusatzgruppen"
    for zg in "${liste[@]}"; do
        [[ -z "$zg" ]] && continue
        if id -nG "$user" | grep -Fqw "$zg"; then
            log SKIP "$user ist bereits Mitglied in $zg"
        elif usermod -aG "$zg" "$user"; then
            log OK "$user zur Gruppe $zg hinzugefügt"
        else
            log FEHLER "$user konnte nicht zur Gruppe $zg hinzugefügt werden"
            FEHLER=1
        fi
    done
done < <(tail -n +2 "$USERS_CSV" | tr -d '\r')

log INFO "Skript beendet"
exit "$FEHLER"
