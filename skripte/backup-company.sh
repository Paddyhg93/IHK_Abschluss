#!/bin/bash
# =============================================================================
# backup-company.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   1. Es sichert den kompletten Firmenordner /company in ein Archiv (.tar.gz).
#      Der Dateiname enthält Datum und Uhrzeit, z. B.
#      company_2026-12-11_17-00-00.tar.gz
#   2. Es prüft, ob das Backup wirklich erfolgreich war.
#   3. Es schreibt alle Schritte in eine Logdatei.
#   4. Es löscht Backups, die älter als 7 Tage sind.
#
# Speicherorte (Vorgabe aus dem Aufgabenblatt, Abschnitt 9):
#   Quelle:    /company                                    (Firmenordner)
#   Ziel:      /backup/company                             (Ablage der Backups)
#   Logdatei:  /var/log/company-admin/backup-company.log
#
# Aufruf von Hand:   sudo /opt/company/scripts/backup-company.sh
# Automatisch:       täglich um 17:00 Uhr per Cronjob (sudo crontab -e)
#                    0 17 * * * /opt/company/scripts/backup-company.sh
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
# Alle Pfade stehen fest an einer Stelle. So sieht man sofort, womit das
# Skript arbeitet, und vertippt sich nicht weiter unten im Skript.

# Suchpfad fest setzen: Cron startet Skripte mit einem sehr kurzen PATH.
# So werden alle Befehle sicher gefunden (siehe Admin-Fall 6).
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

QUELLE="/company"                          # Was wird gesichert?
BACKUP_DIR="/backup/company"               # Wohin wird gesichert?
LOG_DIR="/var/log/company-admin"           # Ordner für alle Logdateien
LOG_FILE="$LOG_DIR/backup-company.log"     # Logdatei dieses Skripts
AUFBEWAHRUNG_TAGE=7                        # Wie lange Backups behalten werden

# Zeitstempel für den Dateinamen, z. B. 2026-12-11_17-00-00
# (Doppelpunkte vermeiden wir, weil sie in Dateinamen Probleme machen können.)
ZEITSTEMPEL="$(date '+%Y-%m-%d_%H-%M-%S')"
BACKUP_DATEI="$BACKUP_DIR/company_$ZEITSTEMPEL.tar.gz"


# -----------------------------------------------------------------------------
# 2. Hilfsfunktion zum Protokollieren
# -----------------------------------------------------------------------------
# log STATUS "Text"
# Schreibt eine Zeile mit Datum, Uhrzeit und Status ins Terminal UND in die
# Logdatei. "tee -a" bedeutet: anzeigen und an die Datei anhängen.
# Beispiel: [2026-12-11 17:00:01] [OK] Backup erstellt

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" | tee -a "$LOG_FILE"
}


# -----------------------------------------------------------------------------
# 3. Vorabprüfungen – erst wenn alles passt, wird gesichert
# -----------------------------------------------------------------------------

# 3a) Root-Rechte prüfen.
#     Nur root darf alle Abteilungsordner lesen und nach /backup schreiben.
#     $EUID ist die Benutzer-ID des Ausführenden; root hat immer die 0.
if [ "$EUID" -ne 0 ]; then
    echo "Dieses Skript muss mit sudo ausgeführt werden."
    exit 1
fi

# 3b) Log-Ordner anlegen, falls er noch nicht existiert.
#     -p bedeutet: keine Fehlermeldung, wenn der Ordner schon da ist.
mkdir -p "$LOG_DIR"

log INFO "Skript gestartet"

# 3c) Gibt es den Firmenordner überhaupt?
#     -d prüft, ob ein Ordner existiert. Das ! dreht die Bedingung um.
if [ ! -d "$QUELLE" ]; then
    log FEHLER "Quellordner $QUELLE existiert nicht – Backup abgebrochen"
    exit 1
fi

# 3d) Gibt es den Backup-Ordner?
#     Wir legen ihn bewusst NICHT automatisch an. Er wird von setup-folders.sh
#     mit den richtigen Rechten (700, nur root) erstellt. Fehlt er, stimmt
#     etwas am Server nicht – das soll auffallen und nicht still "repariert"
#     werden.
if [ ! -d "$BACKUP_DIR" ]; then
    log FEHLER "Backup-Ordner $BACKUP_DIR fehlt – bitte setup-folders.sh ausführen"
    exit 1
fi

# 3e) Darf in den Backup-Ordner geschrieben werden?
#     -w prüft Schreibrechte.
if [ ! -w "$BACKUP_DIR" ]; then
    log FEHLER "Keine Schreibrechte für $BACKUP_DIR – Backup abgebrochen"
    exit 1
fi


# -----------------------------------------------------------------------------
# 4. Backup erstellen
# -----------------------------------------------------------------------------
# tar packt viele Dateien zu einem Archiv, gzip (Option z) komprimiert es.
#
#   -c        neues Archiv erstellen (create)
#   -z        mit gzip komprimieren  → Endung .tar.gz
#   -p        Rechte der Dateien mitsichern (permissions)
#   -f DATEI  Name der Archivdatei (file)
#   --acls    auch die ACLs sichern (z. B. die Zusatzrechte der IT)
#   -C /      vorher in den Ordner "/" wechseln und von dort "company" sichern
#
# Durch "-C / company" stehen die Pfade im Archiv als "company/sales/..."
# statt "/company/sales/...". Das ist sicherer und macht den Restore einfacher.

log INFO "Starte Backup von $QUELLE nach $BACKUP_DATEI"

tar -czpf "$BACKUP_DATEI" --acls -C / company 2>> "$LOG_FILE"
TAR_ERGEBNIS=$?     # $? enthält den Rückgabewert des letzten Befehls (0 = alles ok)


# -----------------------------------------------------------------------------
# 5. Erfolg prüfen – ein Backup gilt erst als gut, wenn es überprüft wurde
# -----------------------------------------------------------------------------

# 5a) Hat tar einen Fehler gemeldet?
if [ "$TAR_ERGEBNIS" -ne 0 ]; then
    log FEHLER "tar meldet Fehlercode $TAR_ERGEBNIS – Backup fehlgeschlagen"
    rm -f "$BACKUP_DATEI"    # unvollständige Datei entfernen (fester Pfad)
    exit 1
fi

# 5b) Existiert die Datei und ist sie größer als 0 Byte?
#     -s prüft genau das: Datei vorhanden UND nicht leer.
if [ ! -s "$BACKUP_DATEI" ]; then
    log FEHLER "Backup-Datei fehlt oder ist leer – Backup fehlgeschlagen"
    exit 1
fi

# 5c) Lässt sich das Archiv vollständig lesen?
#     tar -tzf listet den Inhalt nur auf, ohne etwas zu entpacken.
#     Klappt das, ist das Archiv nicht beschädigt.
if ! tar -tzf "$BACKUP_DATEI" > /dev/null 2>> "$LOG_FILE"; then
    log FEHLER "Archiv $BACKUP_DATEI ist beschädigt – Backup fehlgeschlagen"
    exit 1
fi

# Backup-Datei zusätzlich schützen: Nur root darf sie lesen und schreiben (600).
# Ein Backup enthält die Daten ALLER Abteilungen – es darf nicht für alle
# lesbar sein, sonst wäre das ganze Rechtekonzept umgangen.
chmod 600 "$BACKUP_DATEI"

# Alles geprüft: Größe und Anzahl der gesicherten Einträge ins Log schreiben.
GROESSE="$(du -h "$BACKUP_DATEI" | cut -f1)"
ANZAHL="$(tar -tzf "$BACKUP_DATEI" | wc -l)"
log OK "Backup erstellt und geprüft: $BACKUP_DATEI ($GROESSE, $ANZAHL Einträge)"


# -----------------------------------------------------------------------------
# 6. Alte Backups löschen (älter als 7 Tage)
# -----------------------------------------------------------------------------
# Löschen ist gefährlich. Deshalb gibt es mehrere Schutzmaßnahmen:
#   - Es wird NUR im fest eingetragenen Ordner /backup/company gelöscht.
#   - Es werden NUR Dateien gelöscht, die wie unsere Backups heißen
#     (company_*.tar.gz). Andere Dateien bleiben unangetastet.
#   - -maxdepth 1: keine Unterordner durchsuchen.
#   - -type f: nur Dateien, keine Ordner.

# Schutzprüfung: Steht in BACKUP_DIR wirklich der erwartete Pfad?
# (Falls jemand oben im Skript versehentlich etwas anderes einträgt.)
if [ "$BACKUP_DIR" != "/backup/company" ]; then
    log FEHLER "Unerwarteter Backup-Pfad '$BACKUP_DIR' – Löschen übersprungen"
    exit 1
fi

# 7 Tage in Minuten umrechnen: 7 × 24 Stunden × 60 Minuten = 10080 Minuten.
# Mit -mmin ist "älter als 7 Tage" genauer als mit -mtime.
MAX_ALTER_MINUTEN=$(( AUFBEWAHRUNG_TAGE * 24 * 60 ))

ANZAHL_VORHER="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'company_*.tar.gz' | wc -l)"

# Jede zu alte Datei einzeln löschen und dabei ins Log schreiben.
GELOESCHT=0
while IFS= read -r ALTE_DATEI; do
    if rm -f "$ALTE_DATEI"; then
        log OK "Altes Backup gelöscht: $ALTE_DATEI"
        GELOESCHT=$(( GELOESCHT + 1 ))
    else
        log FEHLER "Konnte altes Backup nicht löschen: $ALTE_DATEI"
    fi
done < <(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'company_*.tar.gz' -mmin +"$MAX_ALTER_MINUTEN")

ANZAHL_NACHHER="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name 'company_*.tar.gz' | wc -l)"
log INFO "Aufräumen: $GELOESCHT alte(s) Backup(s) gelöscht – vorher $ANZAHL_VORHER, jetzt $ANZAHL_NACHHER Backup(s)"


# -----------------------------------------------------------------------------
# 7. Ende
# -----------------------------------------------------------------------------
log INFO "Skript beendet"
exit 0