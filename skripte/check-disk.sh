#!/bin/bash
# =============================================================================
# check-disk.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es prüft den Speicherplatz aller echten Festplatten-Bereiche (Dateisysteme)
#   und zeigt für jeden Bereich Größe, belegt, frei und Prozent an.
#   Ab 80 Prozent Belegung gibt es eine WARNUNG, die auch ins Log geschrieben wird.
#
# Aufruf:       sudo /opt/company/scripts/check-disk.sh
# Automatisch:  jede Stunde per Cronjob:  0 * * * * /opt/company/scripts/check-disk.sh
# Logdatei:     /var/log/company-admin/check-disk.log
#
# Rückgabewert: 0 = alles in Ordnung, 1 = mindestens eine Warnung
#               (daily-admin-report.sh wertet das für die Zusammenfassung aus)
#
# Transferfrage: Was passiert bei vollem Speicher?
#   Backups und Logs können nicht mehr geschrieben werden, Dienste stürzen ab,
#   Benutzer können keine Dateien mehr speichern – im schlimmsten Fall steht
#   der ganze Server.
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
# Suchpfad fest setzen: Cron startet Skripte mit einem sehr kurzen PATH.
# Ohne diese Zeile findet ein Cronjob manche Befehle nicht (siehe Admin-Fall 6).
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

SCHWELLE=80                                   # ab hier wird gewarnt (Prozent)
LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/check-disk.log"


# -----------------------------------------------------------------------------
# 2. Hilfsfunktion: nur ins Log schreiben
# -----------------------------------------------------------------------------
# Die Bildschirmausgabe machen wir getrennt mit echo, damit sie übersichtlich
# bleibt (sie wird auch in den Tagesbericht übernommen).
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" >> "$LOG_FILE"
}


# -----------------------------------------------------------------------------
# 3. Vorabprüfungen
# -----------------------------------------------------------------------------
if [ "$EUID" -ne 0 ]; then
    echo "Dieses Skript muss mit sudo ausgeführt werden."
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet"


# -----------------------------------------------------------------------------
# 4. Speicherplatz auslesen
# -----------------------------------------------------------------------------
# df zeigt die Belegung der Dateisysteme an.
#   -h         lesbare Größen (G = Gigabyte, M = Megabyte)
#   --output=  nur diese Spalten: Einhängepunkt, Größe, belegt, frei, Prozent
#   -x TYP     diese Typen auslassen. tmpfs & Co. liegen nur im Arbeitsspeicher
#              und sind für die Festplattenprüfung uninteressant.
DF_AUSGABE="$(df -h --output=target,size,used,avail,pcent \
              -x tmpfs -x devtmpfs -x squashfs -x efivarfs 2>/dev/null | tail -n +2)"

if [ -z "$DF_AUSGABE" ]; then
    echo "FEHLER: Speicherplatz konnte nicht gelesen werden."
    log FEHLER "df lieferte keine Daten"
    exit 1
fi


# -----------------------------------------------------------------------------
# 5. Jeden Bereich bewerten und ausgeben
# -----------------------------------------------------------------------------
WARNUNGEN=0

echo "Speicherplatz-Prüfung vom $(date '+%d.%m.%Y %H:%M') (Warnung ab $SCHWELLE %)"
echo "------------------------------------------------------------------------"
printf "%-20s %8s %8s %8s %8s  %s\n" "Bereich" "gesamt" "belegt" "frei" "Prozent" "Status"

# Jede Zeile von df einzeln lesen und in Variablen aufteilen.
while read -r BEREICH GROESSE BELEGT FREI PROZENT; do
    # "73%" → "73": das Prozentzeichen am Ende entfernen, damit wir rechnen können.
    ZAHL="${PROZENT%\%}"

    if [ "$ZAHL" -ge "$SCHWELLE" ]; then
        STATUS="WARNUNG"
        WARNUNGEN=$(( WARNUNGEN + 1 ))
        log WARNUNG "$BEREICH ist zu $PROZENT belegt (frei: $FREI von $GROESSE)"
    else
        STATUS="OK"
        log OK "$BEREICH ist zu $PROZENT belegt (frei: $FREI von $GROESSE)"
    fi

    printf "%-20s %8s %8s %8s %8s  %s\n" "$BEREICH" "$GROESSE" "$BELEGT" "$FREI" "$PROZENT" "$STATUS"
done <<< "$DF_AUSGABE"

echo "------------------------------------------------------------------------"


# -----------------------------------------------------------------------------
# 6. Ergebnis
# -----------------------------------------------------------------------------
if [ "$WARNUNGEN" -gt 0 ]; then
    echo "Ergebnis: $WARNUNGEN Bereich(e) über $SCHWELLE % – bitte aufräumen oder Speicher erweitern!"
    log INFO "Skript beendet mit $WARNUNGEN Warnung(en)"
    exit 1
fi

echo "Ergebnis: Speicherplatz in Ordnung."
log INFO "Skript beendet – alles in Ordnung"
exit 0
