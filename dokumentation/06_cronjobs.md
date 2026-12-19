# 06 – Cronjobs

Cron ist der Zeitplaner von Linux. Er startet Skripte automatisch zu festen Zeiten.
Die Jobs stehen in der **crontab von root**, weil alle Skripte Root-Rechte brauchen.

## Eingetragene Jobs

```bash
sudo crontab -e      # bearbeiten (Editor: nano)
sudo crontab -l      # anzeigen
```

```
30 16 * * * /opt/company/scripts/daily-admin-report.sh >> /var/log/company-admin/cron.log 2>&1
0 17 * * * /opt/company/scripts/backup-company.sh >> /var/log/company-admin/cron.log 2>&1
0 * * * * /opt/company/scripts/check-disk.sh >> /var/log/company-admin/cron.log 2>&1
0 18 * * 5 /opt/company/scripts/log-report.sh >> /var/log/company-admin/cron.log 2>&1
0 19 * * 5 /opt/company/scripts/cleanup-old-files.sh >> /var/log/company-admin/cron.log 2>&1
```

| Zeitpunkt | Skript | Zweck |
|---|---|---|
| täglich 16:30 | `daily-admin-report.sh` | Tagesbericht für die Teamleitung |
| täglich 17:00 | `backup-company.sh` | Backup von `/company` |
| jede volle Stunde | `check-disk.sh` | Speicherplatz überwachen |
| freitags 18:00 | `log-report.sh` | Wöchentliche Logauswertung |
| freitags 19:00 | `cleanup-old-files.sh` | Alte Reports und Backups löschen |

## So liest man eine Cron-Zeile

```
30   16   *   *   *    Befehl
│    │    │   │   └── Wochentag (0–7, 0 und 7 = Sonntag, 5 = Freitag)
│    │    │   └────── Monat (1–12)
│    │    └────────── Tag im Monat (1–31)
│    └─────────────── Stunde (0–23)
└──────────────────── Minute (0–59)
```

`*` bedeutet „jeder Wert“. `30 16 * * *` heißt also: jeden Tag um 16:30 Uhr.

`>> /var/log/company-admin/cron.log 2>&1` hängt die normale Ausgabe **und** Fehlermeldungen (`2>&1`) an eine Datei an. Ohne diese Umleitung will Cron die Ausgabe per Mail verschicken – ohne Mailserver geht sie verloren.

## Begründung der Zeiten

- **Tagesbericht vor dem Backup (16:30 / 17:00):** Der Bericht prüft das Backup vom Vortag. Es darf höchstens 26 Stunden alt sein.
- **Backup um 17:00:** Ende des Arbeitstags, die Daten des Tages sind gesichert.
- **Stündliche Speicherprüfung:** Ein voller Datenträger stoppt Logs, Backups und Dienste – lieber früh warnen.
- **Bereinigung nach der Logauswertung (18:00 → 19:00):** Erst auswerten, dann aufräumen.

## Nachweis

```bash
sudo crontab -l                                      # Einträge
sudo systemctl status cron --no-pager                # Dienst aktiv
grep CRON /var/log/syslog | tail -n 10               # wer hat wann welchen Job gestartet
sudo tail -n 20 /var/log/company-admin/cron.log      # Ausgabe der Jobs
```

Ergebnis am 18.12.2026: Im Syslog steht um 17:00 Uhr `(root) CMD (/opt/company/scripts/backup-company.sh …)`, in `cron.log` das automatisch erstellte Backup `company_2026-12-18_17-00-03.tar.gz` (Testfall 10).

## Fehler, die dabei aufgetreten sind

| Fehler | Ursache | Lösung |
|---|---|---|
| Im Syslog `(pkeutner) CMD …` und `No MTA installed, discarding output` | Jobs zusätzlich mit `crontab -e` **ohne sudo** eingetragen – dort fehlen Root-Rechte | Einträge in der crontab von pkeutner gelöscht (`crontab -e`), Admin-Jobs nur noch bei root (Admin-Fall 4) |
| Backup mit falschem Datum (`2026-12-12` statt `2026-12-17`) | Uhr der VM stand nach einer Pause falsch, Zeitzone UTC | `timedatectl set-timezone Europe/Berlin`, Zeit korrigiert – sonst laufen Jobs zur falschen Zeit |
| Skript läuft von Hand, aber nicht per Cron (Admin-Fall 6) | Cron kennt nur einen kurzen PATH, keine Root-Rechte in Benutzer-crontab | volle Pfade, eigene `PATH`-Zeile in jedem Skript, Jobs in der root-crontab |

## Transferfrage

**Warum sind Cronjobs gefährlich, wenn sie nicht protokolliert werden?** Sie laufen unbeobachtet. Schlägt ein Job fehl, merkt es niemand – bis zum Ernstfall, z. B. wenn das Backup gebraucht wird und seit Wochen keines mehr erstellt wurde. Deshalb schreibt jeder Job in `cron.log`, jedes Skript in sein eigenes Log, und der Tagesbericht prüft das Alter des Backups.