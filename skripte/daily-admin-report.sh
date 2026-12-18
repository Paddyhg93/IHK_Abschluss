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
# Zwei Betriebsarten:
#   MENÜ (von Hand im Terminal):
#     sudo /opt/company/scripts/daily-admin-report.sh
#       1) Neuen Tagesbericht erstellen
#       2) Heutigen Bericht anzeigen
#       3) Älteren Bericht auswählen und anzeigen
#       4) Beenden
#
#   AUTOMATISCH (Cronjob, ohne Menü):
#     Cron hat kein Terminal. Das Skript erkennt das selbst und erstellt
#     den Bericht sofort, ohne auf eine Eingabe zu warten. Die Cron-Zeile
#     bleibt deshalb unverändert:
#       30 16 * * * /opt/company/scripts/daily-admin-report.sh >> /var/log/company-admin/cron.log 2>&1
#     Von Hand ohne Menü:  sudo /opt/company/scripts/daily-admin-report.sh --auto
#
# Ergebnisse ansehen:
#   Berichte:   sudo ls -l /var/log/company-admin/daily-report-*.txt
#   Bericht:    sudo cat /var/log/company-admin/daily-report-JJJJ-MM-TT.txt
#   Logdatei:   sudo tail -n 20 /var/log/company-admin/daily-admin-report.log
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

# Wartet, bis Enter gedrückt wird (damit man die Ausgabe in Ruhe lesen kann).
weiter() {
    echo
    read -r -p "Weiter mit Enter ... " _
}


# -----------------------------------------------------------------------------
# 3. Bericht erstellen (wird vom Menü und vom Cronjob benutzt)
# -----------------------------------------------------------------------------
bericht_erstellen() {
    # Dateiname mit dem heutigen Datum. Wird der Bericht am selben Tag
    # mehrmals erstellt, wird der Bericht von heute ersetzt.
    REPORT="$LOG_DIR/daily-report-$(date '+%Y-%m-%d').txt"
    log INFO "Bericht wird erstellt"
    echo "Prüfungen laufen, bitte kurz warten ..."

    # --- Alle Prüfungen ausführen ---
    pruefung check-disk.sh;       DISK_ERGEBNIS="$ERGEBNIS";     DISK_AUSGABE="$AUSGABE"
    pruefung check-services.sh;   DIENSTE_ERGEBNIS="$ERGEBNIS";  DIENSTE_AUSGABE="$AUSGABE"
    pruefung ssh-audit.sh 24;     SSH_ERGEBNIS="$ERGEBNIS";      SSH_AUSGABE="$AUSGABE"
    pruefung log-report.sh 1;     LOGS_ERGEBNIS="$ERGEBNIS";     LOGS_AUSGABE="$AUSGABE"

    # --- Backupstatus prüfen ---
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

    # --- Gesamtbewertung ---
    # Ist irgendein Bereich nicht OK, ist der Gesamtstatus "HANDLUNGSBEDARF".
    GESAMT="ALLES IN ORDNUNG"
    for E in "$DISK_ERGEBNIS" "$DIENSTE_ERGEBNIS" "$SSH_ERGEBNIS" "$LOGS_ERGEBNIS" "$BACKUP_ERGEBNIS"; do
        if [ "$E" != "OK" ]; then
            GESAMT="HANDLUNGSBEDARF"
        fi
    done

    # --- Bericht schreiben ---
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

    # --- Ergebnis prüfen und protokollieren ---
    if [ ! -s "$REPORT" ]; then
        echo "FEHLER: Tagesbericht konnte nicht erstellt werden."
        log FEHLER "Bericht $REPORT ist leer oder fehlt"
        return 1
    fi

    chmod 640 "$REPORT"
    echo "Tagesbericht erstellt: $REPORT  (Gesamtstatus: $GESAMT)"
    log OK "Bericht erstellt: $REPORT (Gesamtstatus: $GESAMT)"
    return 0
}


# -----------------------------------------------------------------------------
# 4. Berichte anzeigen (nur im Menü)
# -----------------------------------------------------------------------------
# Zeigt den Bericht von heute. Gibt es noch keinen, wird ein Hinweis angezeigt.
heutigen_bericht_anzeigen() {
    local HEUTE
    HEUTE="$LOG_DIR/daily-report-$(date '+%Y-%m-%d').txt"
    if [ -f "$HEUTE" ]; then
        echo
        cat "$HEUTE"
    else
        echo "Für heute gibt es noch keinen Bericht. Bitte zuerst Punkt 1 wählen."
    fi
}

# Listet alle vorhandenen Berichte (neueste zuerst) mit Nummer auf.
# Nach Eingabe der Nummer wird der Bericht angezeigt.
alten_bericht_anzeigen() {
    # Liste der Berichte in ein Array einlesen.
    # ls -1r = umgekehrt sortiert; da das Datum im Namen steht, ist der neueste oben.
    local BERICHTE=()
    mapfile -t BERICHTE < <(ls -1r "$LOG_DIR"/daily-report-*.txt 2>/dev/null)

    if [ "${#BERICHTE[@]}" -eq 0 ]; then
        echo "Es sind noch keine Berichte vorhanden. Bitte zuerst Punkt 1 wählen."
        return
    fi

    echo
    echo "Vorhandene Berichte (neueste zuerst):"
    local NR=1
    for B in "${BERICHTE[@]}"; do
        echo "  $NR) $(basename "$B")"
        NR=$((NR + 1))
    done
    echo "  0) Zurück zum Menü"
    echo

    local WAHL
    read -r -p "Nummer des Berichts: " WAHL

    # Nur ganze Zahlen von 1 bis Anzahl der Berichte sind gültig
    if [ "$WAHL" = "0" ]; then
        return
    elif [[ "$WAHL" =~ ^[0-9]+$ ]] && [ "$WAHL" -ge 1 ] && [ "$WAHL" -le "${#BERICHTE[@]}" ]; then
        echo
        cat "${BERICHTE[$((WAHL - 1))]}"
    else
        echo "Ungültige Eingabe: '$WAHL'"
    fi
}


# -----------------------------------------------------------------------------
# 5. Vorabprüfungen
# -----------------------------------------------------------------------------
if [ "$EUID" -ne 0 ]; then
    echo "Dieses Skript muss mit sudo ausgeführt werden."
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet"


# -----------------------------------------------------------------------------
# 6. Automatischer Modus (Cron oder --auto)
# -----------------------------------------------------------------------------
# [ -t 0 ] prüft, ob das Skript in einem Terminal läuft (Tastatur vorhanden).
# Bei Cron ist das nicht der Fall → Bericht sofort erstellen, kein Menü.
if [ "${1:-}" = "--auto" ] || [ ! -t 0 ]; then
    bericht_erstellen
    ERGEBNIS_CODE=$?
    log INFO "Skript beendet"
    exit "$ERGEBNIS_CODE"
fi


# -----------------------------------------------------------------------------
# 7. Menü (von Hand im Terminal)
# -----------------------------------------------------------------------------
# Das Menü wird so lange wiederholt, bis "4" (Beenden) gewählt wird.
while true; do
    echo
    echo "=========================================="
    echo "  TAGESBERICHT – Server $(hostname)"
    echo "=========================================="
    echo "  1) Neuen Tagesbericht erstellen"
    echo "  2) Heutigen Bericht anzeigen"
    echo "  3) Älteren Bericht auswählen und anzeigen"
    echo "  4) Beenden"
    echo "=========================================="
    read -r -p "Auswahl (1-4): " AUSWAHL

    case "$AUSWAHL" in
        1) bericht_erstellen;          weiter ;;
        2) heutigen_bericht_anzeigen;  weiter ;;
        3) alten_bericht_anzeigen;     weiter ;;
        4) echo "Programm beendet."
           log INFO "Skript beendet"
           exit 0 ;;
        *) echo "Ungültige Auswahl. Bitte 1, 2, 3 oder 4 eingeben." ;;
    esac
done