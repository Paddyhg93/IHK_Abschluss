#!/bin/bash
# =============================================================================
# cleanup-old-files.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es löscht alte Dateien nach FESTEN Regeln – und nur in FESTEN Ordnern:
#
#     Ordner                   Dateien                            Älter als
#     /var/log/company-admin   daily-report-*.txt, log-report-*.txt   30 Tage
#     /backup/company          company_*.tar.gz                        7 Tage
#
#   Vorher und nachher wird die Anzahl der Dateien angezeigt.
#
# Aufruf:  sudo /opt/company/scripts/cleanup-old-files.sh          → löschen
#          sudo /opt/company/scripts/cleanup-old-files.sh --test   → nur anzeigen,
#                                                                    was gelöscht würde
# Automatisch: freitags 19:00 Uhr:  0 19 * * 5 /opt/company/scripts/cleanup-old-files.sh
# Logdatei:    /var/log/company-admin/cleanup-old-files.log
#
# Transferfrage: Warum sind feste Pfade und Schutzprüfungen wichtig?
#   Ein Fehler in einem Löschskript ist nicht rückgängig zu machen. Wäre ein
#   Pfad falsch oder leer, könnte im schlimmsten Fall das halbe System gelöscht
#   werden. Feste Pfade, feste Dateinamen-Muster und Prüfungen verhindern das.
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen – die Regeln stehen nur hier
# -----------------------------------------------------------------------------
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"   # für Cron

REPORT_DIR="/var/log/company-admin"
REPORT_TAGE=30
BACKUP_DIR="/backup/company"
BACKUP_TAGE=7

LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/cleanup-old-files.log"

# Testmodus: Mit "--test" wird nichts gelöscht, nur angezeigt.
TESTMODUS="nein"
if [ "${1:-}" = "--test" ]; then
    TESTMODUS="ja"
fi


# -----------------------------------------------------------------------------
# 2. Hilfsfunktion: anzeigen UND ins Log schreiben
# -----------------------------------------------------------------------------
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" | tee -a "$LOG_FILE"
}


# -----------------------------------------------------------------------------
# 3. Funktion: alte Dateien in EINEM Ordner aufräumen
# -----------------------------------------------------------------------------
# Aufruf: aufraeumen ORDNER TAGE MUSTER [MUSTER …]
#   ORDNER  – fester Ordner, in dem gelöscht werden darf
#   TAGE    – Dateien älter als so viele Tage werden gelöscht
#   MUSTER  – nur Dateien mit diesen Namen, z. B. "company_*.tar.gz"
aufraeumen() {
    local ORDNER="$1"
    local TAGE="$2"
    shift 2                      # die ersten zwei Argumente entfernen, Rest = Muster
    local MUSTER=("$@")

    # Schutzprüfung 1: Nur diese beiden Ordner sind erlaubt – nichts anderes.
    if [ "$ORDNER" != "/var/log/company-admin" ] && [ "$ORDNER" != "/backup/company" ]; then
        log FEHLER "Ordner '$ORDNER' ist nicht freigegeben – übersprungen"
        return 1
    fi

    # Schutzprüfung 2: Der Ordner muss existieren.
    if [ ! -d "$ORDNER" ]; then
        log FEHLER "Ordner $ORDNER existiert nicht – übersprungen"
        return 1
    fi

    # Tage in Minuten umrechnen (genauer als -mtime): Tage × 24 × 60
    local MINUTEN=$(( TAGE * 24 * 60 ))

    # Für find die Namensmuster mit "-o" (oder) verknüpfen:
    #   \( -name "a" -o -name "b" \)
    local NAMENS_FILTER=()
    for M in "${MUSTER[@]}"; do
        [ ${#NAMENS_FILTER[@]} -gt 0 ] && NAMENS_FILTER+=("-o")
        NAMENS_FILTER+=("-name" "$M")
    done

    # Anzahl der passenden Dateien VORHER
    #   -maxdepth 1 → keine Unterordner
    #   -type f     → nur Dateien, niemals Ordner
    local VORHER
    VORHER="$(find "$ORDNER" -maxdepth 1 -type f \( "${NAMENS_FILTER[@]}" \) | wc -l)"

    echo
    echo "Ordner: $ORDNER  (Regel: ${MUSTER[*]} älter als $TAGE Tage)"
    echo "  Dateien vorher:  $VORHER"

    # Zu alte Dateien einzeln löschen (oder im Testmodus nur anzeigen).
    local GELOESCHT=0
    while IFS= read -r DATEI; do
        if [ "$TESTMODUS" = "ja" ]; then
            echo "  würde gelöscht:  $DATEI"
            GELOESCHT=$(( GELOESCHT + 1 ))
        elif rm -f "$DATEI"; then
            log OK "Gelöscht: $DATEI"
            GELOESCHT=$(( GELOESCHT + 1 ))
        else
            log FEHLER "Konnte nicht löschen: $DATEI"
        fi
    done < <(find "$ORDNER" -maxdepth 1 -type f \( "${NAMENS_FILTER[@]}" \) -mmin +"$MINUTEN")

    # Anzahl NACHHER
    local NACHHER
    NACHHER="$(find "$ORDNER" -maxdepth 1 -type f \( "${NAMENS_FILTER[@]}" \) | wc -l)"
    echo "  Dateien nachher: $NACHHER"

    if [ "$TESTMODUS" = "ja" ]; then
        log INFO "$ORDNER: Testmodus – $GELOESCHT Datei(en) würden gelöscht ($VORHER vorhanden)"
    else
        log INFO "$ORDNER: $GELOESCHT Datei(en) gelöscht – vorher $VORHER, nachher $NACHHER"
    fi
}


# -----------------------------------------------------------------------------
# 4. Vorabprüfungen
# -----------------------------------------------------------------------------
if [ "$EUID" -ne 0 ]; then
    echo "Dieses Skript muss mit sudo ausgeführt werden."
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet (Testmodus: $TESTMODUS)"


# -----------------------------------------------------------------------------
# 5. Aufräumen nach den festen Regeln
# -----------------------------------------------------------------------------
FEHLER=0
aufraeumen "$REPORT_DIR" "$REPORT_TAGE" "daily-report-*.txt" "log-report-*.txt" || FEHLER=1
aufraeumen "$BACKUP_DIR" "$BACKUP_TAGE" "company_*.tar.gz"                     || FEHLER=1

echo
log INFO "Skript beendet"
exit "$FEHLER"