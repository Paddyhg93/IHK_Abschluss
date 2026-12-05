# 04 – Benutzer, Gruppen und Rechte

Dieses Kapitel beschreibt das Benutzer- und Gruppenkonzept (AP 4), die Ordnerstruktur mit Rechtekonzept (AP 5) und die Tests, mit denen beides nachgewiesen wurde.


---

## 1. Gruppenkonzept

Die Gruppen bilden die Abteilungen der Farben Müller GmbH ab. Rechte werden **nie an einzelne Personen**, sondern immer an Gruppen vergeben.

| Gruppe | Abteilung | Zweck |
|---|---|---|
| `it` | IT | Administration und technische Betreuung |
| `sales` | Vertrieb | Angebote und Kundendaten |
| `accounting` | Buchhaltung | Rechnungen und Finanzdaten |
| `management` | Management | Leitung und interne Dokumente |
| `employees` | Allgemein | gemeinsamer Bereich für alle Mitarbeitenden |

**Begründung der Gruppenstruktur:**

- **Eine Gruppe pro Abteilung:**
 Wer in welcher Abteilung arbeitet, bestimmt, auf welche Daten er zugreifen darf. Wechselt jemand die Abteilung, wird nur die Gruppe geändert, nicht jede einzelne Berechtigung.
- **Prinzip der minimalen Rechte:** Jeder Mitarbeitende erhält nur Zugriff auf die Daten seiner eigenen Abteilung.
- **Gemeinsame Gruppe `employees`:** Alle Mitarbeitenden sind zusätzlich Mitglied in `employees`. So gibt es einen gemeinsamen Bereich für allgemeine Informationen, ohne die Abteilungsordner zu öffnen.
- **Hauptgruppe = Abteilung:** Neue Dateien eines Benutzers gehören automatisch seiner Abteilung.

## 2. Benutzer

| Benutzer | Hauptgruppe | Zusatzgruppe | Rolle |
|---|---|---|---|
| `it.admin` | it | employees | IT Administrator |
| `support01` | it | employees | Support Mitarbeiter 01 |
| `sales01` | sales | employees | Vertrieb Mitarbeiter 01 |
| `sales02` | sales | employees | Vertrieb Mitarbeiter 02 |
| `accounting01` | accounting | employees | Buchhaltung Mitarbeiter 01 |
| `management01` | management | employees | Geschäftsführung 01 |
| `intern01` | employees | – | Praktikant 01 |

Der Praktikant gehört bewusst **keiner Fachabteilung** an. Er erhält nur Zugriff auf den gemeinsamen Bereich, da er nur vorübergehend im Unternehmen ist und keine sensiblen Daten benötigt.

## 3. Automatisierung mit CSV-Dateien

Benutzer und Gruppen werden nicht von Hand angelegt, sondern aus zwei CSV-Dateien gelesen.

**`daten/groups.csv`**
```
groupname,description
it,IT-Abteilung
sales,Vertrieb
accounting,Buchhaltung
management,Geschäftsführung
employees,Alle Mitarbeiter
```

**`daten/users.csv`**
```
username,primary_group,additional_group,fullname
it.admin,it,employees,IT Administrator
support01,it,employees,Support Mitarbeiter 01
sales01,sales,employees,Vertrieb Mitarbeiter 01
sales02,sales,employees,Vertrieb Mitarbeiter 02
accounting01,accounting,employees,Buchhaltung Mitarbeiter 01
management01,management,employees,Geschäftsführung 01
intern01,employees,,Praktikant 01
```

**Warum CSV statt manueller Eingabe? (Transferfrage)**
- **Zeitersparnis:** Ein neuer Mitarbeitender braucht nur eine neue Zeile in der CSV-Datei.
- **Weniger Fehler:** Tippfehler bei langen `useradd`-Befehlen entfallen.
- **Nachvollziehbarkeit:** Die CSV-Dateien liegen im Git-Repository. Jede Änderung ist mit Datum und Autor dokumentiert.
- **Wiederholbarkeit:** Der gleiche Stand lässt sich jederzeit auf einem neuen Server herstellen.

## 4. Skript `setup-users.sh`

| Eigenschaft | Wert |
|---|---|
| Pfad im Repository | `skripte/setup-users.sh` |
| Pfad auf dem Server | `/opt/company/scripts/setup-users.sh` |
| CSV-Dateien auf dem Server | `/opt/company/data/groups.csv`, `/opt/company/data/users.csv` |
| Logdatei | `/var/log/company-admin/setup-users.log` |
| Aufruf | `sudo /opt/company/scripts/setup-users.sh` |

**Ablauf:**
1. Prüft, ob es mit Root-Rechten läuft, und bricht sonst ab.
2. Prüft, ob beide CSV-Dateien vorhanden sind.
3. Legt zuerst alle **Gruppen** an, weil Benutzer eine vorhandene Hauptgruppe benötigen.
4. Legt die **Benutzer** mit Home-Verzeichnis, Bash als Shell, vollem Namen und Hauptgruppe an.
5. Fügt die **Zusatzgruppen** hinzu (`usermod -aG`, das `-a` verhindert, dass bestehende Gruppen entfernt werden).
6. Schreibt jede Aktion mit Zeitstempel ins Log.

**Idempotenz:** Vor jeder Aktion prüft das Skript mit `getent group`, `id` bzw. `id -nG`, ob Gruppe, Benutzer oder Mitgliedschaft bereits existieren. Vorhandenes wird mit `[SKIP]` übersprungen. Das Skript kann daher beliebig oft ausgeführt werden, ohne doppelte oder fehlerhafte Zustände zu erzeugen.

**Fehlerbehandlung:** Windows-Zeilenenden in den CSV-Dateien werden entfernt. Zeilen ohne Hauptgruppe werden als `[FEHLER]` gemeldet. Am Ende gibt das Skript den Exit-Code 1 zurück, wenn ein Fehler aufgetreten ist.

### Nachweise

| Test | Befehl | Ergebnis |
|---|---|---|
| Erster Lauf | `sudo /opt/company/scripts/setup-users.sh` | alle Gruppen und Benutzer `[OK]` angelegt 
| Zweiter Lauf | `sudo /opt/company/scripts/setup-users.sh` | nur `[SKIP]`, keine Fehler
| Gruppen vorhanden | `getent group it sales accounting management employees` | alle fünf Gruppen mit Mitgliedern 
| Benutzer prüfen | `id sales01` | `gid=…(sales) groups=…(sales),…(employees)`
| Logdatei | `sudo cat /var/log/company-admin/setup-users.log` | alle Aktionen mit Zeitstempel 

📸 *Screenshots: erster Lauf, zweiter Lauf, `getent group`, `id sales01`, Logdatei*
![Gruppen/Benutzer angelegt](image.png)
![2ter Lauf_nur Skip](image-2.png)
![Gruppenübersicht](image-3.png)
![Logübersicht](image-4.png)

## 5. Ordnerstruktur und Rechtekonzept

```
/company
├── it           → Gruppe it
├── sales        → Gruppe sales
├── accounting   → Gruppe accounting
├── management   → Gruppe management
└── public       → Gruppe employees
/backup/company  → nur root
```

| Ordner | Besitzer | Gruppe | Rechte | IT-ACL | Begründung |
|---|---|---|---|---|---|
| `/company` | root | root | 755 | – | jeder darf den Hauptordner betreten, aber dort nichts anlegen |
| `/company/it` | root | it | 2770 | – | IT-Dateien enthalten Zugangsdaten und Konfigurationen. Wer sie liest, könnte Systeme angreifen. |
| `/company/sales` | root | sales | 2770 | ja | Kundendaten sind personenbezogen (DSGVO). Andere Abteilungen, z. B. die Buchhaltung, dürfen hier nichts ändern. |
| `/company/accounting` | root | accounting | 2770 | ja | Finanz- und Gehaltsdaten sind besonders sensibel und unterliegen gesetzlichen Aufbewahrungs- und Datenschutzpflichten. |
| `/company/management` | root | management | 2770 | ja | Strategie- und Personalentscheidungen dürfen vor ihrer Veröffentlichung nicht bekannt werden. |
| `/company/public` | root | employees | 2770 | ja | gemeinsamer Bereich nur für Mitarbeitende. `770` statt `775`, damit Systemkonten und fremde Benutzer nicht mitlesen können. |
| `/backup/company` | root | root | 700 | – | Ein Backup enthält die Daten **aller** Abteilungen. Wer es lesen kann, umgeht das gesamte Rechtekonzept. |

**Bedeutung von `2770`:**

| Stelle | Wert | Bedeutung |
|---|---|---|
| 1 | `2` | SetGID: neue Dateien gehören automatisch der Ordnergruppe, nicht der Hauptgruppe des Erstellers |
| 2 | `7` | Besitzer (root): lesen, schreiben, betreten |
| 3 | `7` | Gruppe: lesen, schreiben, betreten |
| 4 | `0` | alle anderen: kein Zugriff |

### Technische Entscheidung: ACLs für die IT

Jeder Abteilungsordner gehört genau einer Gruppe. Laut AP 5 soll die IT aber alle Bereiche verwalten können. Mit `chmod`/`chown` allein ist das nicht möglich, ohne die Abteilungsgrenzen zu öffnen oder der IT volle Root-Rechte zu geben.

Deshalb erhält die Gruppe `it` per **ACL** zusätzlich Zugriff auf die Abteilungsordner:

```bash
setfacl -m g:it:rwx /company/accounting
setfacl -d -m g:it:rwx /company/accounting   # gilt auch für neue Dateien
```

So bleiben die Abteilungen voneinander getrennt, und die IT bekommt nur die Rechte, die sie braucht. Das Paket `acl` wurde dafür zusätzlich installiert. In `ls -l` erkennt man ACLs am `+` hinter den Rechten, die Details zeigt `getfacl`.

## 6. Skript `setup-folders.sh`

| Eigenschaft | Wert |
|---|---|
| Pfad im Repository | `skripte/setup-folders.sh` |
| Pfad auf dem Server | `/opt/company/scripts/setup-folders.sh` |
| Logdatei | `/var/log/company-admin/setup-folders.log` |
| Aufruf | `sudo /opt/company/scripts/setup-folders.sh` |
| Voraussetzung | Gruppen wurden mit `setup-users.sh` angelegt |

**Ablauf:**
1. Prüft Root-Rechte.
2. Prüft für jeden Ordner, ob die zugehörige Gruppe existiert.
3. Legt fehlende Ordner an.
4. Vergleicht Besitzer/Gruppe und Rechte mit dem Sollzustand und **korrigiert nur Abweichungen**.
5. Setzt die IT-ACLs, falls sie noch fehlen.
6. Gibt am Ende eine lesbare Übersichtstabelle aus.

**Idempotenz:** Auch bei bereits vorhandenen Ordnern wird der Zustand geprüft. Hat jemand die Rechte versehentlich geändert, z. B. auf `777`, stellt ein erneuter Lauf den korrekten Zustand wieder her.

### Nachweise

| Test | Befehl | Ergebnis |
|---|---|---|
| Erster Lauf | `sudo /opt/company/scripts/setup-folders.sh` | Ordner angelegt, Besitz und Rechte gesetzt, Übersicht 
| Zweiter Lauf | `sudo /opt/company/scripts/setup-folders.sh` | nur `[SKIP]` 
| Ordnerübersicht | `ls -l /company` | `drwxrws---+ root <abteilung>`
| ACL | `getfacl /company/accounting` | `group:it:rwx` und `default:group:it:rwx` 


## 7. Zugriffstests

| Nr. | Benutzer | Aktion | Erwartet | Ergebnis | Status |
|---|---|---|---|---|---|
| 1 | sales01 | `touch /company/sales/test.txt` | erlaubt | erlaubt |
| 2 | sales01 | `ls /company/accounting` | verweigert | `Permission denied` | ✅ |
| 3 | it.admin | `ls /company/accounting` | erlaubt (ACL) | erlaubt | ✅ |
| 4 | intern01 | `touch /company/public/test.txt` | erlaubt | erlaubt | ✅ |
| 5 | intern01 | `ls /company/sales` | verweigert | `Permission denied` | ✅ |

Die Tests wurden mit `sudo -u <benutzer>` ausgeführt. Damit läuft der Befehl mit den Rechten und Gruppen des jeweiligen Benutzers, ohne dass man sich als dieser anmelden muss.


**Ergebnis:** Das Rechtekonzept funktioniert wie geplant. Vertrieb hat keinen Zugriff auf die Buchhaltung, die IT kann alle Abteilungsbereiche verwalten, und der Praktikant erreicht nur den gemeinsamen Bereich.

![Prüfung Zugriffsrecht](image-5.png)