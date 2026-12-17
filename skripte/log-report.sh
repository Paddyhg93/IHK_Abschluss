#!/bin/bash
# =============================================================================
# log-report.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es fasst die wichtigsten Logs zu einem LESBAREN Bericht zusammen:
#     1. Systemmeldungen (Fehler)
#     2. SSH-Meldungen (erfolgreiche Anmeldungen)
#     3. Fehlgeschlagene Anmeldungen
#     4. Aktive Benutzer
#     5. Wichtige Dienste
#   Der Bericht wird angezeigt und als Datei gespeichert.
#
# Aufruf:  sudo /opt/company/scripts/log-report.sh      → letzte 7 Tage
#          sudo /opt/company/scripts/log-report.sh 1    → letzter Tag
# Automatisch: freitags 18:00 Uhr:  0 18 * * 5 /opt/company/scripts/log-report.sh
#
# Bericht:  /var/log/company-admin/log-report-DATUM_X-tage.txt
# Logdatei: /var/log/company-admin/log-report.log
#
# Transferfrage: Unterschied zwischen roher Logausgabe und Admin-Bericht?
#   Rohe Logs sind vollständig, aber lang und schwer lesbar. Ein Bericht
#   filtert das Wichtige heraus, zählt und bewertet es – so erkennt man
#   Probleme auf einen Blick.
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"   # für Cron

TAGE="${1:-7}"                                 # Zeitraum in Tagen (Standard 7)
LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/log-report.log"
REPORT="$LOG_DIR/log-report-$(date '+%Y-%m-%d')_${TAGE}-tage.txt"
DIENSTE=("ssh" "cron" "ufw")


# -----------------------------------------------------------------------------
# 2. Hilfsfunktion: nur ins Log schreiben
# -----------------------------------------------------------------------------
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

if ! [[ "$TAGE" =~ ^[0-9]+$ ]] || [ "$TAGE" -lt 1 ]; then
    echo "Bitte den Zeitraum in Tagen als Zahl angeben, z. B.: sudo $0 7"
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet (Zeitraum: $TAGE Tage)"

SEIT="$TAGE days ago"     # für journalctl --since

# SSH-Meldungen einmal holen und mehrfach auswerten.
SSH_LOG="$(journalctl -u ssh --since "$SEIT" --no-pager -o short-iso 2>/dev/null)"


# -----------------------------------------------------------------------------
# 4. Bericht erstellen
# -----------------------------------------------------------------------------
# Alles zwischen { und } wird gemeinsam in die Berichtsdatei geschrieben.
{
    echo "LOG-BERICHT – Server $(hostname)"
    echo "Erstellt:  $(date '+%d.%m.%Y %H:%M')"
    echo "Zeitraum:  letzte $TAGE Tag(e)"
    echo "=================================================================="

    # --- 1. Systemmeldungen ------------------------------------------------
    # -p err = nur Meldungen mit Priorität "Fehler" oder schlimmer.
    echo
    echo "1) Systemmeldungen (Fehler)"
    echo "---------------------------"
    ANZAHL_SYS="$(journalctl -p err --since "$SEIT" --no-pager -q 2>/dev/null | grep -vc '^--')"
    echo "Anzahl Fehlermeldungen: $ANZAHL_SYS"
    if [ "$ANZAHL_SYS" -gt 0 ]; then
        echo "Die letzten 10:"
        journalctl -p err --since "$SEIT" --no-pager -q -n 10 -o short 2>/dev/null | sed 's/^/  /'
    fi

    # --- 2. SSH-Meldungen --------------------------------------------------
    echo
    echo "2) SSH: erfolgreiche Anmeldungen"
    echo "--------------------------------"
    echo "Anzahl: $(grep -c "Accepted" <<< "$SSH_LOG")"
    echo "Anmeldungen je Benutzer:"
    # Wort nach "for" = Benutzername; zählen und sortieren.
    grep "Accepted" <<< "$SSH_LOG" | grep -oE "for [^ ]+" | awk '{print $2}' \
        | sort | uniq -c | sort -rn | awk '{printf "  %-15s %s Anmeldung(en)\n", $2, $1}'

    # --- 3. Fehlgeschlagene Anmeldungen -----------------------------------
    echo
    echo "3) Fehlgeschlagene Anmeldungen"
    echo "------------------------------"
    echo "Falsches Passwort:           $(grep -c "Failed password" <<< "$SSH_LOG")"
    echo "Unbekannter Benutzername:    $(grep -c "Invalid user" <<< "$SSH_LOG")"
    echo "Häufigste Absender-Adressen (Anzahl Log-Einträge):"
    grep -E "Failed password|Invalid user" <<< "$SSH_LOG" | grep -oE "from [0-9a-fA-F.:]+" \
        | awk '{print $2}' | sort | uniq -c | sort -rn | head -n 5 \
        | awk '{printf "  %4s  %s\n", $1, $2}'

    # --- 4. Aktive Benutzer -----------------------------------------------
    echo
    echo "4) Aktive Benutzer"
    echo "------------------"
    echo "Gerade angemeldet (who):"
    ANGEMELDET="$(who)"
    echo "${ANGEMELDET:-(niemand angemeldet)}" | sed 's/^/  /'
    echo "Letzte Anmeldungen (last):"
    LETZTE="$(last -n 5 2>/dev/null | grep -v '^$' | grep -v '^wtmp')"
    echo "${LETZTE:-(keine Einträge)}" | sed 's/^/  /'

    # --- 5. Wichtige Dienste ----------------------------------------------
    echo
    echo "5) Wichtige Dienste"
    echo "-------------------"
    for DIENST in "${DIENSTE[@]}"; do
        # Bei ssh zählt auch ssh.socket (neuere Ubuntu-Versionen, siehe check-services.sh).
        if systemctl is-active --quiet "$DIENST" \
           || { [ "$DIENST" = "ssh" ] && systemctl is-active --quiet ssh.socket; }; then
            printf "  %-6s : aktiv\n" "$DIENST"
        else
            printf "  %-6s : NICHT AKTIV\n" "$DIENST"
        fi
    done

    echo
    echo "=================================================================="
    echo "Ende des Berichts"
} > "$REPORT"


# -----------------------------------------------------------------------------
# 5. Bericht anzeigen und Ergebnis protokollieren
# -----------------------------------------------------------------------------
if [ ! -s "$REPORT" ]; then
    echo "FEHLER: Bericht konnte nicht erstellt werden."
    log FEHLER "Bericht $REPORT ist leer oder fehlt"
    exit 1
fi

cat "$REPORT"
chmod 640 "$REPORT"       # Bericht nur für root (und Gruppe) lesbar – enthält Benutzernamen und IPs
log OK "Bericht erstellt: $REPORT"
log INFO "Skript beendet"
exit 0