#!/bin/bash
# =============================================================================
# setup-users.sh
# Legt Gruppen und Benutzer aus groups.csv und users.csv an.
# Idempotent: Vorhandene Gruppen/Benutzer werden übersprungen.
# Alle Aktionen werden in /var/log/setup-users.log protokolliert.
#
# Aufruf: sudo ./setup-users.sh [groups.csv] [users.csv]
# =============================================================================

set -u

GROUPS_CSV="${1:-daten/groups.csv}"
USERS_CSV="${2:-daten/users.csv}"
LOGFILE="/var/log/setup-users.log"

# Schreibt eine Zeile mit Zeitstempel ins Terminal und in die Logdatei
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [$1] $2" | tee -a "$LOGFILE"
}

# --- Vorabprüfungen: root-Rechte und CSV-Dateien vorhanden ---
if [[ $EUID -ne 0 ]]; then
    echo "Bitte mit sudo ausführen." >&2
    exit 1
fi

for datei in "$GROUPS_CSV" "$USERS_CSV"; do
    if [[ ! -f "$datei" ]]; then
        echo "CSV-Datei nicht gefunden: $datei" >&2
        exit 1
    fi
done

log INFO "Skript gestartet"

# --- Gruppen anlegen (vor den Benutzern, da diese eine Hauptgruppe brauchen) ---
# tail -n +2 überspringt die Kopfzeile der CSV
tail -n +2 "$GROUPS_CSV" | while IFS=';' read -r gruppe beschreibung; do
    gruppe=${gruppe%$'\r'}          # Windows-Zeilenende (CRLF) entfernen
    [[ -z "$gruppe" ]] && continue

    if getent group "$gruppe" > /dev/null; then
        log SKIP "Gruppe $gruppe existiert bereits"
    elif groupadd "$gruppe"; then
        log OK "Gruppe $gruppe angelegt"
    else
        log FEHLER "Gruppe $gruppe konnte nicht angelegt werden"
    fi
done

# --- Benutzer anlegen und Zusatzgruppen zuweisen ---
tail -n +2 "$USERS_CSV" | while IFS=';' read -r user vorname nachname hauptgruppe zusatzgruppen; do
    zusatzgruppen=${zusatzgruppen%$'\r'}
    [[ -z "$user" ]] && continue

    if id "$user" &> /dev/null; then
        log SKIP "Benutzer $user existiert bereits"
    elif useradd -m -s /bin/bash -c "$vorname $nachname" -g "$hauptgruppe" "$user"; then
        log OK "Benutzer $user angelegt (Hauptgruppe: $hauptgruppe)"
    else
        log FEHLER "Benutzer $user konnte nicht angelegt werden"
        continue
    fi

    # -a ergänzt die Gruppen, ohne bestehende Mitgliedschaften zu entfernen
    if [[ -n "$zusatzgruppen" ]]; then
        if usermod -aG "$zusatzgruppen" "$user"; then
            log OK "$user ist Mitglied in: $zusatzgruppen"
        else
            log FEHLER "Zusatzgruppen für $user konnten nicht gesetzt werden"
        fi
    fi
done

log INFO "Skript beendet"