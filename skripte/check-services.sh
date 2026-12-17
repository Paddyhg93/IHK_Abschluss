#!/bin/bash
# =============================================================================
# check-services.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es prüft die drei wichtigen Dienste des Servers und gibt für jeden
#   "aktiv" oder "nicht aktiv" aus:
#     ssh   – Fernzugriff für die Administration
#     cron  – führt die automatischen Aufgaben aus (Backup, Berichte …)
#     ufw   – die Firewall
#
# Aufruf:       sudo /opt/company/scripts/check-services.sh
# Logdatei:     /var/log/company-admin/services.log   (Vorgabe aus dem Aufgabenblatt)
# Rückgabewert: 0 = alle Dienste aktiv, 1 = mindestens ein Dienst nicht aktiv
#
# Transferfrage: Warum reicht es nicht, nur zu prüfen, ob der Server läuft?
#   Ein eingeschalteter Server kann trotzdem nutzlos oder unsicher sein:
#   ohne ssh keine Verwaltung, ohne cron keine Backups, ohne ufw keine Firewall.
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
# Fester Suchpfad, damit der Befehl "ufw" (liegt in /usr/sbin) auch per Cron
# gefunden wird (siehe Admin-Fall 6).
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

DIENSTE=("ssh" "cron" "ufw")                  # diese Dienste werden geprüft
LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/services.log"


# -----------------------------------------------------------------------------
# 2. Hilfsfunktion: nur ins Log schreiben
# -----------------------------------------------------------------------------
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" >> "$LOG_FILE"
}


# -----------------------------------------------------------------------------
# 3. Funktion: Ist ein Dienst aktiv?
# -----------------------------------------------------------------------------
# Gibt 0 zurück, wenn der Dienst läuft, sonst 1.
# "systemctl is-active --quiet NAME" prüft das, ohne etwas auszugeben.
dienst_ist_aktiv() {
    case "$1" in
        ssh)
            # Neuere Ubuntu-Versionen starten SSH bei Bedarf über "ssh.socket".
            # Dann kann ssh.service kurz inaktiv sein, obwohl SSH erreichbar ist.
            # Deshalb zählt SSH als aktiv, wenn EINES von beiden läuft.
            systemctl is-active --quiet ssh || systemctl is-active --quiet ssh.socket
            ;;
        ufw)
            # Beim Dienst ufw reicht systemctl allein nicht: Er kann "active"
            # melden, obwohl die Firewall ausgeschaltet ist. Deshalb prüfen wir
            # zusätzlich "ufw status". LC_ALL=C sorgt für englische Ausgabe,
            # damit "Status: active" sicher gefunden wird.
            systemctl is-active --quiet ufw && LC_ALL=C ufw status | grep -q "Status: active"
            ;;
        *)
            systemctl is-active --quiet "$1"
            ;;
    esac
}


# -----------------------------------------------------------------------------
# 4. Vorabprüfungen
# -----------------------------------------------------------------------------
# Root ist nötig, weil "ufw status" nur mit Administratorrechten funktioniert
# und die Logdatei unter /var/log liegt.
if [ "$EUID" -ne 0 ]; then
    echo "Dieses Skript muss mit sudo ausgeführt werden."
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet"


# -----------------------------------------------------------------------------
# 5. Alle Dienste prüfen
# -----------------------------------------------------------------------------
INAKTIV=0

echo "Dienste-Prüfung vom $(date '+%d.%m.%Y %H:%M')"
echo "-------------------------------------"

for DIENST in "${DIENSTE[@]}"; do
    if dienst_ist_aktiv "$DIENST"; then
        printf "%-6s : aktiv\n" "$DIENST"
        log OK "$DIENST ist aktiv"
    else
        printf "%-6s : NICHT AKTIV\n" "$DIENST"
        log FEHLER "$DIENST ist nicht aktiv"
        INAKTIV=$(( INAKTIV + 1 ))
    fi
done

echo "-------------------------------------"


# -----------------------------------------------------------------------------
# 6. Ergebnis
# -----------------------------------------------------------------------------
if [ "$INAKTIV" -gt 0 ]; then
    echo "Ergebnis: $INAKTIV Dienst(e) nicht aktiv – prüfen mit: systemctl status <dienst>"
    log INFO "Skript beendet – $INAKTIV Dienst(e) nicht aktiv"
    exit 1
fi

echo "Ergebnis: Alle Dienste sind aktiv."
log INFO "Skript beendet – alle Dienste aktiv"
exit 0