03 – Netzwerk und SSH-Zugriff

Dieses Kapitel beschreibt die gewählte Netzwerkvariante, den SSH-Zugriff vom Admin-Arbeitsplatz auf den Server, die Einrichtung des SSH-Schlüssels und die Sicherheitsbewertung (AP 3 und Abschnitt 14 der Aufgabenstellung).



1. Netzwerkvariante
1.1 Zur Auswahl stehende Varianten
Variante	VirtualBox-Netzwerk	Verbindung vom PC	Eigenschaften
A	Netzwerkbrücke	ssh benutzer@IP-DER-VM	VM erhält eigene IP im lokalen Netz, wirkt wie ein echter Server
B	NAT mit Portweiterleitung	ssh -p 2222 benutzer@127.0.0.1	VM liegt in einem internen VirtualBox-Netz, Zugriff nur über weitergeleiteten Port
1.2 Vorgehen und Entscheidung

Erster Ansatz: Variante A (Netzwerkbrücke). Sie wurde zunächst gewählt, weil sie einer echten Remote-Verbindung am nächsten kommt: Die VM erhält eine eigene IP-Adresse im lokalen Netzwerk und ist wie ein physischer Server direkt erreichbar.

Im Heimnetz funktionierte die Brücke. Die VM erhielt die Adresse 192.168.2.159.

Problem im Schulungsnetz: Am Schulungsstandort erhielt die VM über die Brücke keine IPv4-Adresse. ip a zeigte bei enp0s3 zwar state UP, aber nur eine IPv6-Link-Local-Adresse (fe80::…). Auch ein erneutes Anfordern mit sudo networkctl renew enp0s3 brachte keine Adresse.

Ursache: Der PC ist per WLAN verbunden (Intel Wireless-AC 9560). Bei einer Netzwerkbrücke tritt die VM mit einer eigenen MAC-Adresse im Netz auf. Viele WLAN-Netze, besonders in Firmen und Schulungseinrichtungen, vergeben an ein solches zusätzliches Gerät keine Adresse.

Entscheidung: Variante B (NAT mit Portweiterleitung). Sie ist laut Aufgabenstellung ausdrücklich erlaubt, wenn die Netzwerkbrücke nicht funktioniert. Variante B arbeitet unabhängig vom jeweiligen Netzwerk, da VirtualBox der VM selbst eine Adresse vergibt. Damit ist der Server an jedem Arbeitsort zuverlässig erreichbar.

1.3 Konfiguration
Einstellung	Wert
Angeschlossen an	NAT
Adaptertyp	Intel PRO/1000 MT Desktop (82540EM)
Portweiterleitung	Name ssh, Protokoll TCP, Host-Port 2222, Gast-Port 22
IP-Adresse der VM	10.0.2.15/24 (DHCP durch VirtualBox)
Schnittstelle	enp0s3



1.4 Vergleich der Varianten
Kriterium	Netzwerkbrücke	NAT mit Portweiterleitung
Nähe zur Realität	hoch, eigene IP wie ein echter Server	geringer, Zugriff über Umweg
Abhängigkeit vom Netz	hoch, funktioniert nicht in jedem WLAN	keine
Erreichbarkeit	aus dem ganzen lokalen Netz	nur vom eigenen PC
Sicherheit	VM ist für alle Geräte im Netz sichtbar	VM ist nach außen abgeschirmt, nur Port 2222 ist erreichbar

Für ein Test- und Projektsystem ist die Abschirmung bei NAT sogar ein Vorteil: Nur der eigene PC kann den Server erreichen.

2. SSH-Dienst einrichten
bash
sudo apt install openssh-server -y
sudo systemctl enable --now ssh
systemctl status ssh
sudo ss -tlnp | grep :22
Prüfung	Ergebnis
systemctl status ssh	active (running), Dienst ist enabled (startet automatisch)
ss -tlnp	sshd lauscht auf 0.0.0.0:22 und [::]:22



3. Verbindungstest vom Admin-Arbeitsplatz

Die Verbindung wird aus der PowerShell auf dem Windows-PC aufgebaut:

powershell
ssh -p 2222 pkeutner@127.0.0.1

Beim ersten Verbindungsaufbau zeigt SSH den Fingerabdruck des Server-Schlüssels an:

ED25519 key fingerprint is SHA256:Hq2G3gVKIp1LyJAt7q2UJxl8LLnQSzZPNtRmq5HGk4Y

Nach der Bestätigung mit yes wird der Server in known_hosts auf dem PC gespeichert. Bei späteren Verbindungen prüft SSH automatisch, ob sich der Server-Schlüssel geändert hat. Das schützt vor Man-in-the-Middle-Angriffen.

Nachweis nach dem Login
Befehl	Ergebnis	Bedeutung
whoami	pkeutner	angemeldeter Benutzer
hostname	server01	Verbindung besteht tatsächlich zum Server
ip a	enp0s3: inet 10.0.2.15/24	Netzwerkadresse des Servers

📸 Screenshot: SSH-Login in der PowerShell mit whoami, hostname, ip a

Vereinfachter Zugriff über SSH-Konfiguration

Damit nicht jedes Mal Port, Adresse und Benutzer eingegeben werden müssen, wurde auf dem PC die Datei C:\Users\<Name>\.ssh\config angelegt:

Host server01
    HostName 127.0.0.1
    Port 2222
    User pkeutner

Danach genügt ssh server01. Diese Konfiguration nutzt auch VS Code Remote-SSH.

4. SSH-Schlüssel einrichten
4.1 Funktionsweise

Ein SSH-Schlüssel besteht aus zwei zusammengehörenden Teilen:

Teil	Datei	Speicherort
privater Schlüssel	id_ed25519	nur auf dem Admin-PC, wird nie weitergegeben
öffentlicher Schlüssel	id_ed25519.pub	wird auf dem Server in ~/.ssh/authorized_keys hinterlegt

Beim Login beweist der PC dem Server, dass er den passenden privaten Schlüssel besitzt, ohne dass dieser übertragen wird.

4.2 Umsetzung

Schlüsselpaar auf dem PC erzeugen (PowerShell):

powershell
ssh-keygen -t ed25519

Verfahren: Ed25519, ein modernes, sicheres und schnelles Verfahren mit kurzen Schlüsseln. 
Öffentlichen Schlüssel auf den Server übertragen. Unter Windows steht ssh-copy-id nicht zur Verfügung, daher:

powershell
type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh -p 2222 pkeutner@127.0.0.1 "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"

Die Rechte sind wichtig: SSH akzeptiert den Schlüssel nur, wenn ~/.ssh (700) und authorized_keys (600) ausschließlich für den Benutzer zugänglich sind.