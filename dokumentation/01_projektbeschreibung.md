01 – Projektbeschreibung

Projekt: Aufbau und Remote-Verwaltung eines Ubuntu-Firmenservers
Auftraggeber: Geschäftsführung der Farben Müller GmbH
Rolle: Junior-Systemadministrator, IT-Abteilung
Bearbeiter: Patrick Keutner
Projektzeitraum: 4 Wochen, ab 24.11.2026

1. Das Unternehmen

Die Farben Müller GmbH ist ein mittelständisches Unternehmen im Bereich Farben, Lacke und Malerbedarf. Sie beliefert Malerbetriebe, Handwerker und Privatkunden. Im Unternehmen arbeiten mehrere Abteilungen eng zusammen:

Abteilung	Aufgabe im Unternehmen
IT	Betreuung der Arbeitsplätze und der Serverinfrastruktur
Vertrieb	Angebote, Kundenbetreuung, Aufträge von Malerbetrieben
Buchhaltung	Rechnungen, Zahlungsverkehr, Finanzdaten
Management	Geschäftsführung, Planung, interne Dokumente
Allgemein	Gemeinsame Informationen für alle Mitarbeitenden
2. Ausgangslage

Die Farben Müller GmbH ist in den letzten Jahren gewachsen, die IT jedoch nicht im gleichen Maß. Aktuell gibt es keinen zentralen Server:

Dateien liegen verteilt auf einzelnen Rechnern und USB-Sticks. Niemand weiß sicher, wo die aktuelle Version eines Angebots oder einer Rechnung liegt.
Berechtigungen sind nicht geregelt. Grundsätzlich könnte jeder Mitarbeitende sensible Daten wie Buchhaltungs- oder Managementunterlagen einsehen.
Backups werden unregelmäßig und von Hand erstellt. Ob sie sich im Ernstfall wiederherstellen lassen, wurde nie geprüft.
Es gibt keinen Überblick über den Zustand der Systeme, zum Beispiel über Speicherplatz, laufende Dienste oder fehlgeschlagene Anmeldeversuche.

Damit drohen Datenverlust, Datenschutzverstöße und lange Ausfallzeiten.

3. Auftrag

Die Geschäftsführung beauftragt die IT-Abteilung, einen zentralen Ubuntu-Firmenserver aufzubauen. Er soll so eingerichtet werden, dass die wichtigsten Administrationsaufgaben nachvollziehbar, wiederholbar und möglichst automatisiert ablaufen. Verwaltet wird der Server ausschließlich remote per SSH vom Admin-Arbeitsplatz aus, wie in einer echten Firmenumgebung.

4. Projektziele
Nr.	Ziel	Messbar durch
Z1	Server ist sicher per SSH vom Admin-Arbeitsplatz erreichbar	SSH-Login mit Schlüssel, Firewall aktiv
Z2	Benutzer und Gruppen werden zentral aus CSV-Dateien angelegt	setup-users.sh läuft fehlerfrei und wiederholbar
Z3	Jede Abteilung hat einen eigenen, geschützten Bereich	Zugriffstests: erlaubt / verweigert
Z4	Firmendaten werden täglich gesichert und sind wiederherstellbar	Backup-Datei und erfolgreicher Restore-Test
Z5	Der Systemzustand wird automatisch überwacht	Prüfskripte, Cronjobs, Logdateien
Z6	Die Teamleitung erhält täglich einen verständlichen Statusbericht	daily-report-DATUM.txt
Z7	Aufbau, Tests und Fehler sind vollständig dokumentiert	Dokumentation, Test- und Fehlerprotokoll, Git-Verlauf

5. Technischer Rahmen
Komponente	Umsetzung
Admin-Arbeitsplatz	Eigener Windows-Rechner mit Git, VS Code und SSH-Client
Virtualisierung	Oracle VirtualBox
Server	Ubuntu Server 26.04 LTS, VM ubuntu-firmenserver, Hostname server01
Netzwerk	Netzwerkbrücke (Begründung siehe 03_ssh_zugriff.md)
Verwaltung	SSH, Skripte in Bash
Versionierung	Git-Projektordner auf dem Admin-Arbeitsplatz
6. Projektumfang

Im Projekt enthalten:

Installation und Grundeinrichtung des Servers
SSH-Zugriff mit Schlüssel und Firewall (UFW)
Benutzer- und Gruppenverwaltung über CSV-Dateien und Skript
Abteilungsordner unter /company mit begründetem Rechtekonzept
Backup und Restore der Firmendaten
Prüfskripte für Speicher, Dienste, SSH und Logs
Automatisierung über Cronjobs und täglicher Admin-Bericht
Analyse und Dokumentation typischer Störungen (Admin-Fälle)

Nicht im Projekt enthalten:

Einrichtung von Client-Rechnern der Mitarbeitenden
Netzwerkfreigaben (z. B. Samba) und E-Mail-Dienste
Betrieb als echtes Produktivsystem: Der Server ist eine Testumgebung in VirtualBox

7. Ergebnisse des Projekts
Funktionsfähiger, per SSH verwalteter Firmenserver
Zehn Bash-Skripte zur Verwaltung und Überwachung
CSV-Dateien für Benutzer und Gruppen
Technische Dokumentation mit Screenshots
Testprotokoll (mindestens 16 Tests) und Fehlerprotokoll (mindestens 8 Fehlerfälle)
Präsentation mit Live-Demo

8. Nutzen für die Farben Müller GmbH
Ordnung: Alle Firmendaten liegen an einem zentralen Ort mit klarer Struktur.
Datenschutz: Sensible Daten aus Buchhaltung und Management sind nur für berechtigte Personen zugänglich.
Sicherheit: Tägliche Backups mit getestetem Restore schützen vor Datenverlust.
Zeitersparnis: Neue Mitarbeitende werden per CSV-Eintrag und Skript in Sekunden angelegt statt von Hand.
Transparenz: Der tägliche Admin-Bericht zeigt Probleme, bevor sie zu Ausfällen werden.