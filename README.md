# Linux-Firmenserver – Farben Müller GmbH

Abschlussprojekt Linux-Systemadministration · Patrick Keutner · Projektzeitraum 4 Wochen, Abgabe Dezember 2026

## 1. Projektbeschreibung

Die Farben Müller GmbH hat keine zentrale Serverstruktur: Dateien liegen verteilt, Berechtigungen sind nicht geregelt,
Backups werden nicht geprüft und es gibt keine täglichen Berichte. In diesem Projekt wird eine Ubuntu-VM als
Firmenserver `server01` aufgebaut und per SSH vom eigenen PC verwaltet.

**Ziele**
- Benutzer und Gruppen automatisch aus CSV-Dateien anlegen
- Abteilungsordner unter `/company` mit begründetem Rechtekonzept
- Tägliches, geprüftes Backup mit getestetem Restore
- Automatische Prüfungen (Speicher, Dienste, SSH, Logs) per Cron
- Täglicher Admin-Bericht für die Teamleitung

**Umgebung:** Ubuntu Server 26.04.1 LTS in VirtualBox · NAT mit Portweiterleitung Host 2222 → Gast 22 · SSH mit Ed25519-Schlüssel · Firewall UFW

## 2. Projektstruktur

```
IHK_Abschluss/                      (Projektordner nach Vorgabe „linux-admin-projekt/“)
├── README.md
├── dokumentation/
│   ├── 01_projektbeschreibung.md
│   ├── 02_systemaufbau.md
│   ├── 03_ssh_zugriff.md
│   ├── 04_benutzer_gruppen_rechte.md
│   ├── 05_skripte.md
│   ├── 06_cronjobs.md
│   ├── 07_backup_restore.md
│   ├── 08_logauswertung.md
│   ├── 09_testprotokoll.md
│   └── 10_fehlerprotokoll.md
├── skripte/
│   ├── setup-users.sh
│   ├── setup-folders.sh
│   ├── backup-company.sh
│   ├── restore-company.sh
│   ├── check-disk.sh
│   ├── check-services.sh
│   ├── ssh-audit.sh
│   ├── log-report.sh
│   ├── cleanup-old-files.sh
│   └── daily-admin-report.sh
├── daten/
│   ├── users.csv
│   └── groups.csv
├── konfiguration/
│   ├── sshd_config_notizen.txt
│   └── crontab.txt
├── screenshots/
└── praesentation/
```

## 3. Projektplanung

### Eigene Reihenfolge

Die 12 Arbeitspakete werden in vier Phasen bearbeitet. Jede Phase baut auf der vorherigen auf:
Ohne erreichbaren Server keine Benutzer, ohne Benutzer und Ordner kein sinnvolles Backup, ohne laufende Skripte keine Tests.

| Phase | Arbeitspakete | Inhalt |
|---|---|---|
| 1 – Grundlage | AP 1–3 | Projektordner und Git, Ubuntu-Grundsystem, Netzwerk und SSH-Zugang |
| 2 – Benutzer und Rechte | AP 4–6 | Benutzer aus CSV, Ordner und Rechte, Rechtefehler (Admin-Fälle 1–3) |
| 3 – Betrieb | AP 7–10 | Backup und Restore, Logs und Systemzustand, Cron, UFW, Daily Report, Störungen (Admin-Fälle 4–10) |
| 4 – Abschluss | AP 11–12 | Tests, Fehlerprotokoll, Dokumentation, Präsentation, Live-Demo |

### Meilensteine

| Meilenstein | Erreicht, wenn … | Status |
|---|---|---|
| M1 – Server erreichbar | VM läuft als server01, SSH-Login mit Schlüssel vom PC klappt | ✓ |
| M2 – Benutzer und Rechte stehen | setup-users.sh und setup-folders.sh laufen, Zugriffstests bestanden | ✓ 05.12.2026 |
| M3 – Betrieb automatisiert | Backup und Restore getestet, alle Prüfskripte laufen, Cronjobs aktiv, UFW an | ✓ 18.12.2026 |
| M4 – Abgabe fertig | 16 Tests, 8 Fehlerfälle, Dokumentation, Präsentation, Demo geprobt | in Arbeit |

### Arbeitsweise

- Skripte und Dokumentation entstehen auf dem PC in VS Code und werden mit Git versioniert.
- Der Server holt den Stand über einen Deploy Key mit reinem Lesezugriff (`git pull`) und kopiert die Skripte nach `/opt/company/scripts`.
- Jeder Arbeitsschritt wird direkt getestet und mit Screenshot belegt.
- Commit-Nachrichten beschreiben fachlich, was sich geändert hat, z. B. „Benutzerkonzept ergänzt“, „Backup-Skript getestet“, „Fehlerfall Cronjob dokumentiert“.

## 4. Fortschritt

| AP | Arbeitspaket | Status |
|---|---|---|
| 1 | Projektstart, Git, README, Planung | ✓ |
| 2 | Ubuntu-Grundsystem, Hostname, Grundpakete | ✓ |
| 3 | Netzwerk (NAT + Portweiterleitung), SSH, SSH-Key | ✓ |
| 4 | Benutzer und Gruppen aus CSV (setup-users.sh) | ✓ |
| 5 | Firmenordner, Rechte, ACL (setup-folders.sh) | ✓ |
| 6 | Rechtefehler – Admin-Fälle 1–3 | ✓ |
| 7 | Backup und Restore, Restore-Test | ✓ |
| 8 | Systemzustand und Logauswertung | ✓ |
| 9 | Cronjobs, UFW, Daily Report | ✓ |
| 10 | Störungen – Admin-Fälle 4–10 | ✓ |
| 11 | Tests, Fehlerprotokoll, Dokumentation | in Arbeit |
| 12 | Präsentation, Live-Demo, Reflexion | in Arbeit |

## 5. Startanleitung

Voraussetzung: Ubuntu-VM läuft, in VirtualBox ist die Portweiterleitung TCP 2222 → 22 eingerichtet.

**1. Vom PC mit dem Server verbinden**

```bash
ssh -p 2222 pkeutner@127.0.0.1      # oder kurz: ssh server01 (über ~/.ssh/config)
```

**2. Grundpakete installieren** (einmalig)

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install openssh-server curl wget tree nano vim htop net-tools ufw cron git tar gzip acl -y
sudo timedatectl set-timezone Europe/Berlin
```

**3. Projekt holen und Dateien an ihren Platz bringen**

```bash
git clone git@github.com:Paddyhg93/IHK_Abschluss.git ~/IHK-Abschluss
cd ~/IHK-Abschluss
sudo mkdir -p /opt/company/scripts /opt/company/data /var/log/company-admin
sudo cp skripte/*.sh /opt/company/scripts/
sudo chmod +x /opt/company/scripts/*.sh
sudo cp daten/*.csv /opt/company/data/
```

**4. Benutzer, Gruppen und Ordner einrichten**

```bash
sudo /opt/company/scripts/setup-users.sh
sudo /opt/company/scripts/setup-folders.sh
```

**5. Firewall einschalten** – zuerst SSH erlauben, sonst sperrt man sich aus

```bash
sudo ufw allow OpenSSH
sudo ufw enable
```

**6. Cronjobs eintragen**

```bash
sudo crontab -e      # Zeilen aus konfiguration/crontab.txt einfügen
sudo crontab -l
```

**7. Funktion prüfen**

```bash
sudo /opt/company/scripts/backup-company.sh
sudo /opt/company/scripts/check-services.sh
sudo /opt/company/scripts/daily-admin-report.sh
```

Hinweise: Skripte immer mit `sudo` und vollem Pfad starten. Logdateien und Berichte liegen in `/var/log/company-admin/`, Backups in `/backup/company/` (nur root).

## 6. Sicherheit im Repository

- Keine Passwörter, Tokens oder privaten Schlüssel im Repository.
- `.gitattributes` sorgt für Linux-Zeilenenden (LF) bei `.sh` und `.csv`.
- Details zu Rechten, Skripten, Tests und Fehlern stehen in `dokumentation/`.