#!/bin/bash
# =============================================================================
# restore-company.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es holt eine einzelne Datei oder einen Ordner aus einem Backup zurück
#   (Admin-Fall 7: "Eine wichtige Datei wurde gelöscht").
#
## Aufruf:
#   sudo /opt/company/scripts/restore-company.sh
#       → zeigt eine kurze Hilfe und alle vorhandenen Backups
#   sudo /opt/company/scripts/restore-company.sh /company/sales/angebot.txt
#       → stellt die Datei aus dem NEUESTEN Backup wieder her
#   sudo /opt/company/scripts/restore-company.sh /company/sales/angebot.txt /backup/company/company_2026-12-11_17-00-00.tar.gz
#       → stellt die Datei aus einem BESTIMMTEN Backup wieder her
#
# Sicherheit (Transferfrage: Warum darf ein Restore nicht unüberlegt laufen?):
#   Ein Restore überschreibt sonst die aktuelle Version einer Datei – und damit
#   alle Änderungen seit dem Backup. Deshalb gilt in diesem Skript:
#   - Gibt es die Datei noch, wird sie NICHT überschrieben, sondern vorher
#     umbenannt in  <name>.vor-restore-<Datum_Uhrzeit>.
#   - Es kann nur etwas unterhalb von /company wiederhergestellt werden.
#
# Logdatei: /var/log/company-admin/restore-company.log
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
BACKUP_DIR="/backup/company"
LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/restore-company.log"


# -----------------------------------------------------------------------------
# 2. Hilfsfunktion: Meldung anzeigen UND ins Log schreiben
# -----------------------------------------------------------------------------
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" | tee -a "$LOG_FILE"
}


# -----------------------------------------------------------------------------
# 3. Vorabprüfungen
# -----------------------------------------------------------------------------
# Nur root darf in /company zurückschreiben und die Backups lesen.
if [ "$EUID" -ne 0 ]; then
    echo "Dieses Skript muss mit sudo ausgeführt werden."
    exit 1
fi

mkdir -p "$LOG_DIR"

# Ohne Angabe einer Datei: Hilfe und Liste der Backups anzeigen, dann Ende.
# $# ist die Anzahl der Argumente beim Aufruf.
if [ $# -eq 0 ]; then
    echo "Aufruf:   sudo $0 <pfad> [backup-datei]"
    echo "Beispiel: sudo $0 /company/sales/angebot.txt"
    echo
    echo "Vorhandene Backups (neuestes zuerst):"
    # ls -1t: eine Datei pro Zeile, nach Zeit sortiert (neueste oben)
    ls -1t "$BACKUP_DIR"/company_*.tar.gz 2>/dev/null || echo "  keine Backups gefunden"
    exit 0
fi


# -----------------------------------------------------------------------------
# 4. Gewünschten Pfad prüfen
# -----------------------------------------------------------------------------
# Im Backup stehen die Pfade OHNE führenden Schrägstrich, also
# "company/sales/angebot.txt" statt "/company/sales/angebot.txt".
# ${1#/}  entfernt einen Schrägstrich am Anfang,
# ${X%/}  entfernt einen Schrägstrich am Ende (bei Ordnern).
PFAD_IM_ARCHIV="${1#/}"
PFAD_IM_ARCHIV="${PFAD_IM_ARCHIV%/}"
ORIGINAL="/$PFAD_IM_ARCHIV"            # dort soll die Datei wieder liegen

# Schutz 1: Nur Inhalte unterhalb von /company sind erlaubt.
case "$PFAD_IM_ARCHIV" in
    company/*) ;;                       # passt – weiter
    *)
        log FEHLER "Nur Dateien unter /company können wiederhergestellt werden: $1"
        exit 1
        ;;
esac

# Schutz 2: ".." im Pfad würde aus /company herausführen – verboten.
if [[ "$PFAD_IM_ARCHIV" == *..* ]]; then
    log FEHLER "Der Pfad darf kein '..' enthalten: $1"
    exit 1
fi


# -----------------------------------------------------------------------------
# 5. Backup-Datei auswählen
# -----------------------------------------------------------------------------
# Wurde eine Backup-Datei angegeben ($2), nehmen wir diese.
# Sonst das neueste Backup (ls -1t sortiert nach Zeit, head -n 1 nimmt das erste).
if [ -n "${2:-}" ]; then
    BACKUP_DATEI="$2"
else
    BACKUP_DATEI="$(ls -1t "$BACKUP_DIR"/company_*.tar.gz 2>/dev/null | head -n 1)"
fi

if [ -z "$BACKUP_DATEI" ] || [ ! -f "$BACKUP_DATEI" ]; then
    log FEHLER "Kein Backup gefunden (gesucht in $BACKUP_DIR)"
    exit 1
fi

log INFO "Restore gestartet: $ORIGINAL aus $BACKUP_DATEI"


# -----------------------------------------------------------------------------
# 6. Ist die gesuchte Datei überhaupt im Backup?
# -----------------------------------------------------------------------------
# tar -tzf listet den Inhalt des Archivs auf, ohne etwas zu entpacken.
# grep -Fxq sucht die Zeile exakt (-x), als festen Text (-F), ohne Ausgabe (-q).
# Ordner stehen im Archiv mit "/" am Ende, deshalb suchen wir beide Varianten.
if ! tar -tzf "$BACKUP_DATEI" | grep -Fxq -e "$PFAD_IM_ARCHIV" -e "$PFAD_IM_ARCHIV/"; then
    log FEHLER "$ORIGINAL ist in diesem Backup nicht enthalten"
    exit 1
fi


# -----------------------------------------------------------------------------
# 7. Vorhandene Version sichern statt überschreiben
# -----------------------------------------------------------------------------
# -e prüft, ob es die Datei oder den Ordner noch gibt.
if [ -e "$ORIGINAL" ]; then
    ALTE_VERSION="$ORIGINAL.vor-restore-$(date '+%Y-%m-%d_%H-%M-%S')"
    if mv "$ORIGINAL" "$ALTE_VERSION"; then
        log INFO "Vorhandene Version umbenannt in: $ALTE_VERSION"
    else
        log FEHLER "Vorhandene Version konnte nicht gesichert werden – Restore abgebrochen"
        exit 1
    fi
fi


# -----------------------------------------------------------------------------
# 8. Wiederherstellen
# -----------------------------------------------------------------------------
#   -x        entpacken (extract)
#   -z        gzip-Archiv
#   -p        Rechte wiederherstellen
#   -f DATEI  aus diesem Archiv
#   --acls    auch die ACLs wiederherstellen
#   -C /      nach "/" entpacken → aus "company/sales/x" wird "/company/sales/x"
# Am Ende steht nur der gewünschte Pfad – es wird NICHT das ganze Backup entpackt.
tar -xzpf "$BACKUP_DATEI" --acls -C / "$PFAD_IM_ARCHIV" 2>> "$LOG_FILE"

if [ $? -ne 0 ] || [ ! -e "$ORIGINAL" ]; then
    log FEHLER "Wiederherstellen von $ORIGINAL fehlgeschlagen"
    exit 1
fi

# Nachweis: Datei mit Besitzer und Rechten anzeigen.
log OK "Wiederhergestellt: $(ls -ld "$ORIGINAL")"
log INFO "Skript beendet"
exit 0