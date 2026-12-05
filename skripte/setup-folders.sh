#!/bin/bash
# Erstellt die Firmenordner unter /company und den Backup-Ordner,
# setzt Besitzer, Gruppen und Rechte und gibt am Ende eine Übersicht aus.
# Idempotent: Vorhandene Ordner werden geprüft und nur bei Abweichungen korrigiert.
# Alle Aktionen werden in /var/log/company-admin/setup-folders.log protokolliert.
#
# Voraussetzung: Die Gruppen wurden vorher mit setup-users.sh angelegt.
# Aufruf: sudo /opt/company/scripts/setup-folders.sh

set -u

LOG_DIR="/var/log/company-admin"
LOGFILE="$LOG_DIR/setup-folders.log"
FEHLER=0

# Rechtekonzept: Ordner | Gruppe | Rechte  (Besitzer ist immer root)
# 2770 = SetGID + Besitzer und Gruppe alles, alle anderen nichts
ORDNER=(
    "/company|root|755"
    "/company/it|it|2770"
    "/company/sales|sales|2770"
    "/company/accounting|accounting|2770"
    "/company/management|management|2770"
    "/company/public|employees|2770"
    "/backup/company|root|700"
)

# Abteilungsordner, die die IT zusätzlich per ACL verwalten darf
IT_VERWALTET=(
    "/company/sales"
    "/company/accounting"
    "/company/management"
    "/company/public"
)

# Zeigt Meldungen im Terminal an und schreibt sie zusätzlich ins Protokoll.
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [$1] $2" | tee -a "$LOGFILE"
}

# Das Skript benötigt Root-Rechte für mkdir, chown, chmod und setfacl.
if [[ $EUID -ne 0 ]]; then
    echo "Bitte mit sudo ausführen." >&2
    exit 1
fi

mkdir -p "$LOG_DIR"
log INFO "Skript gestartet"

# --- Ordner anlegen, Besitzer/Gruppe und Rechte prüfen bzw. korrigieren ---
for eintrag in "${ORDNER[@]}"; do
    IFS='|' read -r pfad gruppe rechte <<< "$eintrag"

    # Ohne die Gruppe kann der Ordner nicht korrekt eingerichtet werden.
    if ! getent group "$gruppe" > /dev/null; then
        log FEHLER "Gruppe $gruppe fehlt – $pfad übersprungen (zuerst setup-users.sh ausführen)"
        FEHLER=1
        continue
    fi

    if [[ -d "$pfad" ]]; then
        log SKIP "Ordner $pfad existiert bereits"
    elif mkdir -p "$pfad"; then
        log OK "Ordner $pfad angelegt"
    else
        log FEHLER "Ordner $pfad konnte nicht angelegt werden"
        FEHLER=1
        continue
    fi

    # Besitzer und Gruppe nur ändern, wenn sie nicht stimmen.
    ist_besitz="$(stat -c '%U:%G' "$pfad")"
    if [[ "$ist_besitz" == "root:$gruppe" ]]; then
        log SKIP "$pfad gehört bereits root:$gruppe"
    elif chown "root:$gruppe" "$pfad"; then
        log OK "$pfad: Besitz $ist_besitz -> root:$gruppe"
    else
        log FEHLER "$pfad: Besitz konnte nicht gesetzt werden"
        FEHLER=1
    fi

    # Rechte nur ändern, wenn sie nicht stimmen.
    ist_rechte="$(stat -c '%a' "$pfad")"
    if [[ "$ist_rechte" == "$rechte" ]]; then
        log SKIP "$pfad hat bereits Rechte $rechte"
    elif chmod "$rechte" "$pfad"; then
        log OK "$pfad: Rechte $ist_rechte -> $rechte"
    else
        log FEHLER "$pfad: Rechte konnten nicht gesetzt werden"
        FEHLER=1
    fi
done

# --- IT darf alle Abteilungsbereiche verwalten (ACL) ---
if ! command -v setfacl > /dev/null; then
    log FEHLER "setfacl nicht gefunden – Paket acl installieren: sudo apt install acl"
    FEHLER=1
else
    for pfad in "${IT_VERWALTET[@]}"; do
        [[ -d "$pfad" ]] || continue
        if getfacl -p "$pfad" 2>/dev/null | grep -q '^default:group:it:rwx'; then
            log SKIP "$pfad: ACL für Gruppe it bereits gesetzt"
        elif setfacl -m g:it:rwx "$pfad" && setfacl -d -m g:it:rwx "$pfad"; then
            log OK "$pfad: ACL für Gruppe it gesetzt (rwx, auch für neue Dateien)"
        else
            log FEHLER "$pfad: ACL für Gruppe it konnte nicht gesetzt werden"
            FEHLER=1
        fi
    done
fi

# --- Lesbare Übersicht ---
echo
echo "Übersicht der Firmenordner"
echo "--------------------------------------------------------------"
printf "%-22s %-6s %-12s %-12s %s\n" "Ordner" "Besitz" "Gruppe" "Rechte" "IT-ACL"
for eintrag in "${ORDNER[@]}"; do
    IFS='|' read -r pfad gruppe rechte <<< "$eintrag"
    [[ -d "$pfad" ]] || continue
    acl="-"
    if command -v getfacl > /dev/null && getfacl -p "$pfad" 2>/dev/null | grep -q '^group:it:rwx'; then
        acl="ja"
    fi
    printf "%-22s %-6s %-12s %-12s %s\n" \
        "$pfad" "$(stat -c '%U' "$pfad")" "$(stat -c '%G' "$pfad")" "$(stat -c '%A' "$pfad")" "$acl"
done
echo "--------------------------------------------------------------"
echo

log INFO "Skript beendet"
exit "$FEHLER"
