# 08 – Systemzustand und Logauswertung

Ziel: Den Zustand des Servers regelmäßig prüfen und Rohlogs in verständliche Berichte übersetzen.
Jedes Skript wurde mit dem passenden Linux-Befehl verglichen.

## Übersicht

| Skript | Prüft | Vergleich mit | Log / Bericht |
|---|---|---|---|
| `check-disk.sh` | Speicherplatz, Warnung ab 80 % | `df -h` | `check-disk.log` |
| `check-services.sh` | Dienste ssh, cron, ufw | `systemctl status` | `services.log` |
| `ssh-audit.sh [Stunden]` | SSH-Dienst, Port 22, Logins, Fehlversuche, Root-/Passwort-Login | `journalctl -u ssh`, `sshd -T` | `ssh-audit.log` |
| `log-report.sh [Tage]` | Systemfehler, SSH, Fehlversuche, aktive Benutzer, Dienste | `journalctl`, `who`, `last` | `log-report-DATUM_X-tage.txt` |

Alle Dateien liegen in `/var/log/company-admin/`.

## check-disk.sh (Testfall 11)

```bash
sudo /opt/company/scripts/check-disk.sh
df -h
```

| | Wert |
|---|---|
| Ergebnis Skript | `/` 25G gesamt, 3.8G belegt, 20G frei, **17 % → OK** |
| Vergleich `df -h` | `/dev/sda2 25G 3.8G 20G 17% /` – identisch |

**Bewertung:** Unkritisch. Ab 80 % meldet das Skript eine Warnung und endet mit Exit-Code 1, das zeigt auch der Tagesbericht.
**Warum wichtig?** Ein voller Datenträger stoppt Logs und Backups, Dienste können abstürzen.

## check-services.sh (Testfall 12)

```bash
sudo /opt/company/scripts/check-services.sh
systemctl status ssh cron ufw --no-pager
```

| Zeitpunkt | Ergebnis |
|---|---|
| 17.12.2026 | ssh aktiv, cron aktiv, **ufw NICHT AKTIV** |
| nach `sudo ufw allow OpenSSH` + `sudo ufw enable` | ssh, cron, ufw aktiv – „Alle Dienste sind aktiv“ |

**Bewertung:** Das Skript hat die ausgeschaltete Firewall sofort erkannt. ssh gilt auch als aktiv, wenn nur `ssh.socket` läuft (Ubuntu 26.04 startet sshd bei Bedarf).
**Transfer:** Ein Server, der „läuft“, ist nicht automatisch gesund – entscheidend ist, ob die wichtigen Dienste laufen.

## ssh-audit.sh (Testfall 13, Admin-Fall 9)

```bash
sudo /opt/company/scripts/ssh-audit.sh          # letzte 24 Stunden
sudo /opt/company/scripts/ssh-audit.sh 168      # letzte 7 Tage
sudo journalctl -u ssh --since today | grep -E "Failed|Invalid"
```

| Prüfpunkt | Ergebnis | Bewertung |
|---|---|---|
| SSH-Dienst / Port 22 | aktiv / lauscht | OK |
| Erfolgreiche Logins | eigene Logins (`Accepted publickey for pkeutner`) | OK |
| Fehlversuche | wenige, absichtlich erzeugt (`ssh hacker@…`) | unter der Grenze von 10 → OK |
| Root-Login | `prohibit-password` | akzeptabel: root nur mit Schlüssel |
| Passwort-Login | `yes` | Hinweis: besser abschalten |

**Bewertung der Fehlversuche (Admin-Fall 9):** Einzelne Fehlversuche sind meist Tippfehler. Kritisch wird es bei vielen Versuchen in kurzer Zeit, von unbekannten IP-Adressen oder mit wechselnden Benutzernamen (`Invalid user admin`, `root`, `test`) – das deutet auf einen Brute-Force-Angriff hin.
**Empfehlung:** `PasswordAuthentication no`, später fail2ban.

## log-report.sh (Testfall 14)

```bash
sudo /opt/company/scripts/log-report.sh         # letzte 7 Tage
sudo /opt/company/scripts/log-report.sh 1       # letzter Tag (nutzt der Tagesbericht)
sudo ls -l /var/log/company-admin/
sudo cat /var/log/company-admin/log-report-DATUM_7-tage.txt
```

Der Bericht enthält: Systemfehler (`journalctl -p err`), SSH-Anmeldungen, Fehlversuche, gerade angemeldete Benutzer (`who`), letzte Anmeldungen (`last`) und den Zustand der Dienste. Rechte der Berichtsdatei: `640`.

### Beispiel: Rohlog verständlich auswerten

Auszug aus dem Bereich Systemfehler:

```
Dec 17 20:28:27 server01 kernel: rcu: rcu_preempt kthread starved for 159812 jiffies!
Dec 17 20:28:27 server01 kernel: rcu: Possible timer handling issue on cpu=0
Dec 17 20:28:22 server01 systemd[1]: systemd-journald.service: Watchdog timeout (limit 3min)!
Dec 17 20:28:22 server01 systemd[1]: systemd-logind.service: Watchdog timeout (limit 3min)!
Dec 17 20:28:22 server01 systemd[1]: systemd-udevd.service: Watchdog timeout (limit 3min)!
```

| | |
|---|---|
| **Was steht da?** | Der Kernel meldet, dass ein Prozess minutenlang keine Rechenzeit bekam. systemd meldet, dass sich journald, logind und udevd über 3 Minuten nicht gemeldet haben. |
| **Auffällig** | Alle Meldungen in derselben Sekunde. |
| **Ursache** | Die VM wurde vom Host angehalten (PC im Ruhezustand). Beim Aufwachen schlagen alle Überwachungen gleichzeitig an. |
| **Prüfung** | `sudo journalctl -p err --since today` → keine neuen Meldungen, Dienste liefen normal weiter. |
| **Bewertung** | Kein Hardware- oder Systemfehler. |
| **Maßnahme** | VM vor dem Ruhezustand des PCs mit `sudo shutdown now` herunterfahren. Gleiche Ursache wie die falsche Server-Uhrzeit (Backup-Zeitstempel 12.12. statt 17.12.) → mit `timedatectl` korrigiert. |

## Daily Report (Testfall 15, Admin-Fall 8)

Der Tagesbericht fasst alle Prüfungen zusammen. Auszug vom 18.12.2026, 18:12 Uhr:

```
 Gesamtstatus: ALLES IN ORDNUNG

   Speicherplatz    OK
   Dienste          OK
   SSH-Sicherheit   OK
   Backup           OK
   Log-Auswertung   OK
```

Details darunter: Speicher 17 % belegt · ssh, cron, ufw aktiv · neuestes Backup `company_2026-12-18_17-00-03.tar.gz`, 1 Stunde alt, 3 Backups vorhanden · SSH-Dienst aktiv, 2 erfolgreiche Anmeldungen.

## Transferfrage

**Was ist der Unterschied zwischen rohen Logausgaben und einem Admin-Bericht?**
Rohe Logs enthalten alles, was passiert – ungefiltert und nur für Fachleute lesbar. Ein Admin-Bericht filtert das Wichtige heraus, ordnet es ein und bewertet es: Ist das normal, ist es ein Risiko, was ist zu tun? Der Teamleiter braucht keine Kernel-Meldungen, sondern die Aussage „alles in Ordnung“ oder „Handlungsbedarf: Backup fehlt“.