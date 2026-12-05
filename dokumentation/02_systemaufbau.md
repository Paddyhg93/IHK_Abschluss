1. Gesamtübersicht
┌─────────────────────────────┐          SSH (Port 2222 → 22)         ┌─────────────────────────────┐
│  Admin-Arbeitsplatz (PC)    │ ────────────────────────────────────▶ │  Ubuntu-VM „server01“       │
│  Windows 11                 │                                       │  Ubuntu Server 26.04.1 LTS  │
│  Git, VS Code, PowerShell   │      VirtualBox NAT mit               │  Benutzer, Gruppen, Rechte, │
│  Projektordner, Doku        │      Portweiterleitung                │  Skripte, Backups, Cronjobs │
└─────────────────────────────┘                                       └─────────────────────────────┘

Der eigene Rechner dient als Admin-Client. Dort liegen der Git-Projektordner, die Dokumentation, die Screenshots und die Präsentation. Die Ubuntu-VM ist der Firmenserver der Farben Müller GmbH. Der Server wird ausschließlich per SSH vom Admin-Arbeitsplatz aus verwaltet. Gemäß Vorgabe gibt es nur eine VM und keine zusätzliche Client-VM.

2. Admin-Arbeitsplatz
Komponente	Einsatz
Betriebssystem	Windows 11
Netzwerk	WLAN (Intel Wireless-AC 9560)
Virtualisierung	Oracle VirtualBox 7.2.22
Editor	Visual Studio Code
Versionsverwaltung	Git, Repository auf GitHub
SSH-Client	OpenSSH-Client von Windows (PowerShell / Windows Terminal)
Dateiübertragung	scp bzw. WinSCP (SFTP)
Präsentation	Microsoft PowerPoint
3. Virtuelle Maschine
Einstellung	Vorgabe	Umsetzung
Name der VM	ubuntu-firmenserver	Ubuntu_Firmenserver1 ⚠️ ggf. in VirtualBox unter Allgemein → Name umbenennen
Betriebssystem	Ubuntu Server oder Desktop	Ubuntu Server 26.04.1 LTS, Kernel 7.0.0-44-generic
RAM	mindestens 2 GB	2048 MB ⚠️
CPU	2 Kerne empfohlen	2 Kerne ⚠️
Festplatte	mindestens 25 GB	25 GB (dynamisch), davon 24,44 GB für /
Firmware	–	BIOS (EFI deaktiviert) ⚠️
Benutzer	admin	Installation mit pkeutner, admin wird nachträglich angelegt (siehe Abschnitt 6)
Hostname	server01	server01
Netzwerk	Variante A oder B	Variante B: NAT mit Portweiterleitung

Begründung für Ubuntu Server statt Desktop: Ein Server benötigt keine grafische Oberfläche. Ubuntu Server verbraucht weniger Arbeitsspeicher und Festplatte, bietet weniger Angriffsfläche und entspricht der Arbeitsweise in echten Rechenzentren, in denen Server per Konsole und SSH verwaltet werden.

Begründung für die LTS-Version: LTS (Long Term Support) erhält fünf Jahre Sicherheitsupdates. Für einen Firmenserver ist Stabilität wichtiger als die neuesten Funktionen.

Installationsart: Die Installation erfolgte über die unbeaufsichtigte Installation von VirtualBox. Benutzer, Passwort und Hostname wurden vorab im Assistenten festgelegt. Die Gasterweiterungen wurden bewusst nicht installiert, da der Server ohne grafische Oberfläche betrieben wird.

4. Netzwerk
Eigenschaft	Wert
Netzwerkmodus	NAT mit Portweiterleitung (Variante B)
Portweiterleitung	Host 127.0.0.1:2222 → Gast Port 22 (TCP)
IP-Adresse der VM	10.0.2.15 (per DHCP von VirtualBox)
Netzwerkschnittstelle	enp0s3
SSH-Aufruf vom PC	ssh -p 2222 pkeutner@127.0.0.1

Zunächst wurde die empfohlene Variante A (Netzwerkbrücke) eingerichtet. Im Heimnetz funktionierte sie, die VM erhielt die Adresse 192.168.2.159. Im Schulungsnetz erhielt die VM über die WLAN-Brücke jedoch keine IPv4-Adresse. Deshalb wurde auf Variante B gewechselt, die unabhängig vom jeweiligen Netzwerk funktioniert. Die ausführliche Begründung und der SSH-Zugriff stehen in 03_ssh_zugriff.md.

5. Grundeinrichtung und installierte Pakete

Nach der Installation wurden der Hostname gesetzt, das System aktualisiert und die vorgegebenen Grundpakete installiert:

bash
sudo hostnamectl set-hostname server01
sudo apt update
sudo apt upgrade -y
sudo apt install openssh-server curl wget tree nano vim htop net-tools ufw cron git tar gzip -y
systemctl status ssh
systemctl status cron