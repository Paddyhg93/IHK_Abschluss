# 05 – Skripte

Alle Skripte liegen im Repo unter `skripte/` und auf dem Server unter `/opt/company/scripts/`.
Sie werden auf dem PC geschrieben, per Git übertragen und auf dem Server ausführbar gemacht:

```bash
cd ~/IHK-Abschluss && git pull
sudo cp skripte/*.sh /opt/company/scripts/
sudo chmod +x /opt/company/scripts/*.sh
```

Aufruf immer mit vollem Pfad, z. B. `sudo /opt/company/scripts/backup-company.sh`.
Ohne Pfad kommt `command not found`, weil `/opt/company/scripts` nicht im Suchpfad (PATH) liegt.

## Übersicht

| Skript | Aufgabe | Logdatei / Ergebnis | AP |
|---|---|---|---|
| `setup-users.sh` | Gruppen und Benutzer aus `groups.csv` und `users.csv` anlegen | `setup-users.log` | 4 |
| `setup-folders.sh` | `/company`-Ordner, Besitzer, Rechte (2770/700) und ACL für die IT setzen | `setup-folders.log` | 5 |
| `backup-company.sh` | `/company` als `company_DATUM_UHRZEIT.tar.gz` sichern, prüfen, alte Backups (> 7 Tage) löschen | `backup-company.log` | 7 |
| `restore-company.sh` | Datei oder Ordner aus einem Backup zurückholen | `restore-company.log` | 7 |
| `check-disk.sh` | Speicherplatz prüfen, Warnung ab 80 % | `check-disk.log` | 8 |
| `check-services.sh` | Dienste ssh, cron und ufw prüfen | `services.log` | 8 |
| `ssh-audit.sh` | SSH-Dienst, Logins, Fehlversuche, Root- und Passwort-Login bewerten | `ssh-audit.log` | 8 |
| `log-report.sh` | Lesbaren Logbericht erstellen (Standard: 7 Tage) | `log-report-DATUM_X-tage.txt` | 8 |
| `cleanup-old-files.sh` | Reports > 30 Tage und Backups > 7 Tage löschen, Testmodus `--test` | `cleanup-old-files.log` | 9 |
| `daily-admin-report.sh` | Tagesbericht mit Ampel aus allen Prüfungen, Menü bei Handstart | `daily-report-DATUM.txt` | 9 |

Alle Logdateien und Berichte liegen in `/var/log/company-admin/`.

## Gemeinsame Qualitätsregeln

Jedes Skript erfüllt die Mindestqualität aus Abschnitt 10 des Aufgabenblatts:

| Regel | Umsetzung |
|---|---|
| Shebang | erste Zeile `#!/bin/bash` |
| Kopfkommentar | Zweck, Aufruf, Logdatei, Transferfrage |
| Root-Prüfung | `if [ "$EUID" -ne 0 ]` → Meldung „muss mit sudo ausgeführt werden“, Abbruch mit Exit-Code 1 |
| Logging | jede Aktion mit Zeitstempel: `[2026-12-18 17:00:03] [OK] …` |
| Feste Pfade | Pfade oben im Skript als Variablen, gelöscht wird nur in geprüften Ordnern |
| Idempotent | vorhandene Benutzer, Gruppen, Ordner → `[SKIP]`, nur Abweichungen werden korrigiert |
| Fehlercode | bei Fehlern Exit-Code ungleich 0 – das sehen Cron und der Tagesbericht |
| Cron-tauglich | eigene `PATH`-Zeile, weil Cron nur einen sehr kurzen Suchpfad hat (Admin-Fall 6) |

## Die Skripte im Detail

### setup-users.sh
- Liest beide CSV-Dateien aus `/opt/company/data/`, überspringt die Kopfzeile und entfernt Windows-Zeilenenden (`tr -d '\r'`).
- Legt fehlende Gruppen an, dann Benutzer mit Hauptgruppe und Zusatzgruppe.
- Ungültige Zeilen (z. B. Benutzername mit Leerzeichen) → `[FEHLER]`, die anderen Zeilen laufen trotzdem weiter.
- **Nachweis:** zweiter Lauf zeigt nur `[SKIP]` (Testfall 6); neuer Mitarbeiter sales03 → `[OK]` (Admin-Fall 3).

### setup-folders.sh
- Ordnerliste im Format `pfad|gruppe|rechte`, z. B. `/company/sales|sales|2770`, `/backup/company|root|700`.
- Vergleicht Besitzer und Rechte mit `stat` und korrigiert nur, was abweicht.
- Setzt für sales, accounting, management und public die ACL `g:it:rwx` (auch als Standard-ACL für neue Dateien).
- **Nachweis:** Übersichtstabelle am Ende (Testfall 7); korrigiert falsche Rechte automatisch (Fehlerfall 1).

### backup-company.sh
- `tar -czpf … --acls -C / company` – Rechte und ACLs werden mitgesichert.
- Prüft danach: Datei vorhanden, nicht leer, mit `tar -tzf` lesbar. Danach `chmod 600`.
- Der Zielordner wird bewusst **nicht** selbst angelegt – fehlt er, meldet das Skript einen Fehler (Fehlerfall 4).
- **Nachweis:** `[OK] Backup erstellt und geprüft: …company_2026-12-12_06-22-36.tar.gz (4.0K, 12 Einträge)`.

### restore-company.sh
- Ohne Argument: Hilfe und Liste aller Backups.
- `restore-company.sh /company/sales/test.txt [BACKUP]` – zuerst **was**, dann optional **aus welchem** Backup.
- Vorhandene Dateien werden nicht überschrieben, sondern in `….vor-restore-DATUM` umbenannt.
- Nur Pfade unter `/company`, kein `..` – schützt vor Fehlbedienung.
- **Nachweis:** Restore-Test aus dem Backup vom 17.12.2026 (Testfall 9, Admin-Fall 7).

### check-disk.sh / check-services.sh / ssh-audit.sh / log-report.sh
Siehe `08_logauswertung.md`.

### cleanup-old-files.sh
- Löscht nur in zwei fest eingetragenen Ordnern: Reports in `/var/log/company-admin` (> 30 Tage) und Backups in `/backup/company` (> 7 Tage).
- `--test` zeigt nur an, was gelöscht würde.
- Zählt vorher und nachher – fremde Dateien bleiben unberührt.

### daily-admin-report.sh
- Ruft check-disk, check-services, ssh-audit (24 h) und log-report (1 Tag) auf und prüft das Alter des letzten Backups (höchstens 26 Stunden).
- Oben steht der Gesamtstatus (`ALLES IN ORDNUNG` / `HANDLUNGSBEDARF`) mit OK/WARNUNG je Bereich, darunter die Details.
- Von Hand gestartet: Menü (1 erstellen, 2 heute anzeigen, 3 älteren Bericht wählen, 4 beenden).
- Per Cron oder mit `--auto`: Bericht wird direkt ohne Menü erstellt (das Skript erkennt, dass kein Terminal da ist).
- **Nachweis:** Bericht vom 18.12.2026, Gesamtstatus ALLES IN ORDNUNG (Testfall 15, Admin-Fall 8).

## Transferfragen

**Was macht ein Skript wartbar?** Klare Struktur (Einstellungen oben, dann Prüfungen, dann Arbeit), Kommentare, sprechende Variablennamen, ein Log und feste Pfade an einer Stelle.

**Warum dürfen Löschskripte nicht unkontrolliert laufen?** Ein falscher Pfad oder eine leere Variable kann wichtige Daten löschen. Deshalb löscht `cleanup-old-files.sh` nur in zwei geprüften Ordnern, nur nach Dateimuster und bietet einen Testmodus.