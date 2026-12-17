#!/bin/bash
# =============================================================================
# daily-admin-report.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es erstellt den täglichen Serverbericht für die Teamleitung (Admin-Fall 8).
#   Dazu ruft es die anderen Prüfskripte auf und fasst alles zusammen:
#     - Speicherplatz   (check-disk.sh)
#     - Dienste         (check-services.sh)
#     - SSH-Sicherheit  (ssh-audit.sh, letzte 24 Stunden)
#     - Logs            (log-report.sh, letzter Tag)
#     - Backupstatus    (wird hier direkt geprüft)
#
#   Ganz oben steht eine kurze Zusammenfassung mit OK / WARNUNG je Bereich.
#   Darunter folgen die Details – für den Fall, dass jemand nachsehen muss.
#
# Aufruf:       sudo /opt/company/scripts/daily-admin-report.sh
# Automatisch:  täglich 16:30 Uhr:  30 16 * * * /opt/company/scripts/daily-admin-report.sh
# Bericht:      /var/log/company-admin/daily-report-DATUM.txt
# Logdatei:     /var/log/company-admin/daily-admin-report.log
#
# Transferfrage: Welche Infos braucht ein Teamleiter täglich wirklich?
#   Keine langen Befehlsausgaben, sondern: Läuft alles? Gibt es ein Risiko?
#   Ist das Backup da? Deshalb steht oben eine kurze Ampel-Zusammenfassung.
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"   # für Cron

SKRIPT_DIR="/opt/company/scripts"
BACKUP_DIR="/backup/company"
BACKUP_MAX_STUNDEN=26     # Backup läuft täglich um 17:00 → darf höchstens ~1 Tag alt sein
LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/daily-admin-report.log"
REPORT="$LOG_DIR/daily-report-$(date '+%Y-%m-%d').txt"


# -----------------------------------------------------------------------------
# 2. Hilfsfunktionen
# -----------------------------------------------------------------------------
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" >> "$LOG_FILE"
}

# pruefung SKRIPT [ARGUMENT]
# Führt ein Prüfskript aus und merkt sich Ausgabe und Ergebnis.
#   AUSGABE  = was das Skript anzeigt
#   ERGEBNIS = OK (Rückgabewert 0), WARNUNG (anderer Wert) oder FEHLT
pruefung() {
    local SKRIPT="$SKRIPT_DIR/$1"
    shift
    if [ ! -x "$SKRIPT" ]; then
        AUSGABE="Skript $SKRIPT fehlt oder ist nicht ausführbar."
        ERGEBNIS="FEHLT"
        log FEHLER "$SKRIPT fehlt oder ist nicht ausführbar"
        return
    fi
    # 2>&1 → auch Fehlermeldungen des Skripts mit aufnehmen
    AUSGABE="$("$SKRIPT" "$@" 2>&1)"
    if [ $? -eq 0 ]; then
        ERGEBNIS="OK"
    else
        ERGEBNIS="WARNUNG"
    fi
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
# 4. Alle Prüfungen ausführen
# -----------------------------------------------------------------------------
pruefung check-disk.sh;       DISK_ERGEBNIS="$ERGEBNIS";     DISK_AUSGABE="$AUSGABE"
pruefung check-services.sh;   DIENSTE_ERGEBNIS="$ERGEBNIS";  DIENSTE_AUSGABE="$AUSGABE"
pruefung ssh-audit.sh 24;     SSH_ERGEBNIS="$ERGEBNIS";      SSH_AUSGABE="$AUSGABE"
pruefung log-report.sh 1;     LOGS_ERGEBNIS="$ERGEBNIS";     LOGS_AUSGABE="$AUSGABE"


# -----------------------------------------------------------------------------
# 5. Backupstatus prüfen
# -----------------------------------------------------------------------------
# Neuestes Backup suchen (ls -1t = nach Zeit sortiert, neuestes oben).
NEUESTES_BACKUP="$(ls -1t "$BACKUP_DIR"/company_*.tar.gz 2>/dev/null | head -n 1)"

if [ -z "$NEUESTES_BACKUP" ]; then
    BACKUP_ERGEBNIS="FEHLER"
    BACKUP_AUSGABE="Es wurde kein Backup in $BACKUP_DIR gefunden!"
else
    # Alter berechnen: jetzt minus Änderungszeit der Datei (beides in Sekunden).
    # date +%s = jetzt in Sekunden, stat -c %Y = Änderungszeit in Sekunden
    ALTER_STUNDEN=$(( ( $(date +%s) - $(stat -c %Y "$NEUESTES_BACKUP") ) / 3600 ))
    GROESSE="$(du -h "$NEUESTES_BACKUP" | cut -f1)"
    ANZAHL_BACKUPS="$(ls -1 "$BACKUP_DIR"/company_*.tar.gz 2>/dev/null | wc -l)"

    BACKUP_AUSGABE="Neuestes Backup: $(basename "$NEUESTES_BACKUP")
Alter:           $ALTER_STUNDEN Stunde(n)
Größe:           $GROESSE
Backups gesamt:  $ANZAHL_BACKUPS"

    if [ "$ALTER_STUNDEN" -le "$BACKUP_MAX_STUNDEN" ]; then
        BACKUP_ERGEBNIS="OK"
    else
        BACKUP_ERGEBNIS="WARNUNG"
        BACKUP_AUSGABE="$BACKUP_AUSGABE
Das letzte Backup ist älter als $BACKUP_MAX_STUNDEN Stunden – Cronjob und Log prüfen!"
    fi
fi


# -----------------------------------------------------------------------------
# 6. Gesamtbewertung
# -----------------------------------------------------------------------------
# Ist irgendein Bereich nicht OK, ist der Gesamtstatus "HANDLUNGSBEDARF".
GESAMT="ALLES IN ORDNUNG"
for E in "$DISK_ERGEBNIS" "$DIENSTE_ERGEBNIS" "$SSH_ERGEBNIS" "$LOGS_ERGEBNIS" "$BACKUP_ERGEBNIS"; do
    if [ "$E" != "OK" ]; then
        GESAMT="HANDLUNGSBEDARF"
    fi
done


# -----------------------------------------------------------------------------
# 7. Bericht schreiben
# -----------------------------------------------------------------------------
{
    echo "=================================================================="
    echo " TAGESBERICHT SERVER $(hostname)  –  $(date '+%d.%m.%Y %H:%M')"
    echo "=================================================================="
    echo
    echo " Gesamtstatus: $GESAMT"
    echo
    printf "   %-16s %s\n" "Speicherplatz"  "$DISK_ERGEBNIS"
    printf "   %-16s %s\n" "Dienste"        "$DIENSTE_ERGEBNIS"
    printf "   %-16s %s\n" "SSH-Sicherheit" "$SSH_ERGEBNIS"
    printf "   %-16s %s\n" "Backup"         "$BACKUP_ERGEBNIS"
    printf "   %-16s %s\n" "Log-Auswertung" "$LOGS_ERGEBNIS"
    echo
    echo "=================================================================="
    echo " DETAILS"
    echo "=================================================================="
    echo
    echo "### Speicherplatz"
    echo "$DISK_AUSGABE"
    echo
    echo "### Dienste"
    echo "$DIENSTE_AUSGABE"
    echo
    echo "### Backup"
    echo "$BACKUP_AUSGABE"
    echo
    echo "### SSH-Sicherheit"
    echo "$SSH_AUSGABE"
    echo
    echo "### Log-Auswertung (letzter Tag)"
    echo "$LOGS_AUSGABE"
    echo
    echo "=================================================================="
    echo " Ende des Tagesberichts"
} > "$REPORT"


# -----------------------------------------------------------------------------
# 8. Ergebnis prüfen und protokollieren
# -----------------------------------------------------------------------------
if [ ! -s "$REPORT" ]; then
    echo "FEHLER: Tagesbericht konnte nicht erstellt werden."
    log FEHLER "Bericht $REPORT ist leer oder fehlt"
    exit 1
fi

chmod 640 "$REPORT"
echo "Tagesbericht erstellt: $REPORT  (Gesamtstatus: $GESAMT)"
log OK "Bericht erstellt: $REPORT (Gesamtstatus: $GESAMT)"
log INFO "Skript beendet"
exit 0