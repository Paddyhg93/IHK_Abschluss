#!/bin/bash
# =============================================================================
# ssh-audit.sh
# -----------------------------------------------------------------------------
# Was macht das Skript?
#   Es prüft die Sicherheit des SSH-Zugangs:
#     1. Läuft SSH und lauscht der Server auf Port 22?
#     2. Welche Anmeldungen waren erfolgreich?
#     3. Wie viele Anmeldungen sind fehlgeschlagen – und von welchen Adressen?
#     4. Wie ist der Root-Login eingestellt – ist das sicher?
#
# Aufruf:  sudo /opt/company/scripts/ssh-audit.sh          → letzte 24 Stunden
#          sudo /opt/company/scripts/ssh-audit.sh 168      → letzte 168 Stunden (7 Tage)
#
# Logdatei:     /var/log/company-admin/ssh-audit.log
# Rückgabewert: 0 = unauffällig, 1 = mindestens ein Hinweis/Warnung
#
# Transferfrage: Welche Hinweise auf Angriffe können SSH-Logs liefern?
#   Viele Fehlversuche von derselben Adresse deuten auf einen Brute-Force-
#   Angriff hin (Passwörter werden durchprobiert). Anmeldungen zu ungewohnten
#   Zeiten oder als unbekannte Benutzer ("Invalid user") sind ebenfalls
#   verdächtig. Ein erlaubter Root-Login per Passwort ist eine Fehlkonfiguration.
# =============================================================================


# -----------------------------------------------------------------------------
# 1. Einstellungen
# -----------------------------------------------------------------------------
# Fester Suchpfad: "sshd" liegt in /usr/sbin und wird sonst per Cron nicht gefunden.
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

STUNDEN="${1:-24}"            # Zeitraum: 1. Argument oder Standard 24 Stunden
FEHLVERSUCHE_GRENZE=10        # ab so vielen Fehlversuchen gibt es eine Warnung
LOG_DIR="/var/log/company-admin"
LOG_FILE="$LOG_DIR/ssh-audit.log"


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

# Zeitraum muss eine ganze Zahl sein (z. B. 24), sonst Abbruch.
if ! [[ "$STUNDEN" =~ ^[0-9]+$ ]]; then
    echo "Bitte den Zeitraum in Stunden als Zahl angeben, z. B.: sudo $0 24"
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet (Zeitraum: $STUNDEN Stunden)"

HINWEISE=0      # zählt alles, was auffällig ist

echo "SSH-Audit vom $(date '+%d.%m.%Y %H:%M') – Zeitraum: letzte $STUNDEN Stunden"
echo "=================================================================="


# -----------------------------------------------------------------------------
# 4. Zustand des SSH-Dienstes
# -----------------------------------------------------------------------------
echo
echo "1) Zustand des SSH-Dienstes"
echo "---------------------------"

# Dienst: ssh.service oder ssh.socket (neuere Ubuntu-Versionen) muss aktiv sein.
if systemctl is-active --quiet ssh || systemctl is-active --quiet ssh.socket; then
    echo "SSH-Dienst:        aktiv"
else
    echo "SSH-Dienst:        NICHT AKTIV"
    log FEHLER "SSH-Dienst ist nicht aktiv"
    HINWEISE=$(( HINWEISE + 1 ))
fi

# Port: "ss -tln" zeigt alle Ports, auf denen der Server Verbindungen annimmt.
if ss -tln | grep -q ':22 '; then
    echo "Port 22:           lauscht"
else
    echo "Port 22:           lauscht NICHT"
    log FEHLER "Port 22 lauscht nicht"
    HINWEISE=$(( HINWEISE + 1 ))
fi


# -----------------------------------------------------------------------------
# 5. SSH-Meldungen aus dem Journal holen
# -----------------------------------------------------------------------------
# journalctl liest das System-Log. -u ssh = nur Meldungen des SSH-Dienstes,
# --since = ab diesem Zeitpunkt. Alternative Quelle wäre /var/log/auth.log.
SSH_LOG="$(journalctl -u ssh --since "$STUNDEN hours ago" --no-pager -o short-iso 2>/dev/null)"


# -----------------------------------------------------------------------------
# 6. Erfolgreiche Anmeldungen
# -----------------------------------------------------------------------------
echo
echo "2) Erfolgreiche Anmeldungen"
echo "---------------------------"

# Erfolgreiche Logins stehen im Log als "Accepted publickey/password for ...".
ERFOLGREICH="$(grep "Accepted" <<< "$SSH_LOG")"
ANZAHL_OK="$(grep -c "Accepted" <<< "$SSH_LOG")"
echo "Anzahl: $ANZAHL_OK"

if [ "$ANZAHL_OK" -gt 0 ]; then
    echo "Die letzten Anmeldungen (Zeit | Benutzer | von Adresse | Methode):"
    # awk sucht in jeder Zeile die Wörter nach "for", "from" und "Accepted"
    # und gibt nur diese Infos sauber aus.
    tail -n 10 <<< "$ERFOLGREICH" | awk '{
        for (i = 1; i <= NF; i++) {
            if ($i == "Accepted") methode = $(i+1)
            if ($i == "for")      benutzer = $(i+1)
            if ($i == "from")     adresse = $(i+1)
        }
        printf "  %s | %s | %s | %s\n", substr($1, 1, 16), benutzer, adresse, methode
    }'
fi


# -----------------------------------------------------------------------------
# 7. Fehlgeschlagene Anmeldungen
# -----------------------------------------------------------------------------
echo
echo "3) Fehlgeschlagene Anmeldungen"
echo "------------------------------"

# Zwei Arten von Fehlversuchen werden getrennt gezählt:
#   "Failed password" = falsches Passwort eingegeben
#   "Invalid user"    = jemand versucht es mit einem Benutzer, den es gar nicht gibt
# (Ein Versuch mit unbekanntem Benutzer erzeugt oft BEIDE Zeilen – deshalb
#  zählen wir sie getrennt und addieren sie nicht.)
ANZAHL_FEHLER="$(grep -c "Failed password" <<< "$SSH_LOG")"
ANZAHL_UNBEKANNT="$(grep -c "Invalid user" <<< "$SSH_LOG")"
echo "Falsches Passwort:           $ANZAHL_FEHLER"
echo "Unbekannter Benutzername:    $ANZAHL_UNBEKANNT"

if [ "$ANZAHL_FEHLER" -gt 0 ] || [ "$ANZAHL_UNBEKANNT" -gt 0 ]; then
    echo "Die häufigsten Absender-Adressen (Anzahl Log-Einträge):"
    # Adresse nach "from" herausziehen, zählen und die häufigsten zuerst zeigen.
    grep -E "Failed password|Invalid user" <<< "$SSH_LOG" \
        | grep -oE "from [0-9a-fA-F.:]+" | awk '{print $2}' \
        | sort | uniq -c | sort -rn | head -n 5 \
        | awk '{printf "  %4s  %s\n", $1, $2}'
fi

if [ "$ANZAHL_FEHLER" -ge "$FEHLVERSUCHE_GRENZE" ]; then
    echo "WARNUNG: Viele Fehlversuche – möglicher Brute-Force-Angriff!"
    log WARNUNG "$ANZAHL_FEHLER fehlgeschlagene Anmeldungen in $STUNDEN Stunden"
    HINWEISE=$(( HINWEISE + 1 ))
fi


# -----------------------------------------------------------------------------
# 8. Root-Login und Passwort-Login bewerten
# -----------------------------------------------------------------------------
echo
echo "4) Einstellungen und Bewertung"
echo "------------------------------"

# "sshd -T" zeigt die TATSÄCHLICH gültigen SSH-Einstellungen an
# (inklusive aller Zusatzdateien in /etc/ssh/sshd_config.d/).
ROOT_LOGIN="$(sshd -T 2>/dev/null | awk '/^permitrootlogin /{print $2}')"
PASSWORT_LOGIN="$(sshd -T 2>/dev/null | awk '/^passwordauthentication /{print $2}')"

case "$ROOT_LOGIN" in
    no)
        echo "Root-Login:        no                 → sicher, root kann sich nicht anmelden" ;;
    prohibit-password|without-password)
        echo "Root-Login:        prohibit-password  → akzeptabel, root nur mit Schlüssel" ;;
    yes)
        echo "Root-Login:        yes                → UNSICHER, root darf sich mit Passwort anmelden!"
        log WARNUNG "Root-Login per Passwort ist erlaubt"
        HINWEISE=$(( HINWEISE + 1 )) ;;
    *)
        echo "Root-Login:        unbekannt ('$ROOT_LOGIN') – bitte manuell prüfen"
        log WARNUNG "Root-Login-Einstellung konnte nicht gelesen werden"
        HINWEISE=$(( HINWEISE + 1 )) ;;
esac

if [ "$PASSWORT_LOGIN" = "no" ]; then
    echo "Passwort-Login:    no                 → sicher, nur Anmeldung mit Schlüssel"
else
    echo "Passwort-Login:    ${PASSWORT_LOGIN:-?}                → Hinweis: Anmeldung mit Passwort möglich"
fi


# -----------------------------------------------------------------------------
# 9. Ergebnis
# -----------------------------------------------------------------------------
echo
echo "=================================================================="
log INFO "Ergebnis: $ANZAHL_OK erfolgreiche Anmeldungen, $ANZAHL_FEHLER falsche Passwörter, $ANZAHL_UNBEKANNT unbekannte Benutzer, Root-Login: $ROOT_LOGIN"

if [ "$HINWEISE" -gt 0 ]; then
    echo "Ergebnis: $HINWEISE Auffälligkeit(en) – bitte prüfen."
    log INFO "Skript beendet mit $HINWEISE Auffälligkeit(en)"
    exit 1
fi

echo "Ergebnis: SSH unauffällig."
log INFO "Skript beendet – unauffällig"
exit 0