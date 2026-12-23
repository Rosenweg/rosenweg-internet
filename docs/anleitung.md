# Rosenweg ISP – Anleitung

Dein Anschluss und das Rosenweg-Netz: Störungen im Haus, WLAN, VPN, Speedtest, Mailboxen.

## Installieren

Auf [www.rosenweg4303.ch/apps](https://www.rosenweg4303.ch/apps) die Datei für das
eigene Gerät laden. An den Rosenweg-Stationen ist die App schon da (Startmenü,
Bereich „Rosenweg“).

## Anmelden

Beim ersten Start „Mit Rosenweg-Konto anmelden“, die Rosenweg-Karte an den Leser
halten oder den QR-Code mit dem Handy bestätigen. An den Stationen geht es ohne
Eingabe (Domänenanmeldung). Auf den geteilten Telefonen meldet die Karte am
Telefon an – in der App gibt es dann kein „Abmelden“.

## Wer was sieht

Die App ist für Bewohner: wer in einer Wohnung im Rosenweg wohnt, ab dem Einzug. Eigentümer
einer vermieteten Wohnung und Verwalter sehen kein Haus-WLAN, keinen Anschluss und kein VPN.
Alle Listen zeigen nur das, was zu dir gehört, auch für Technik und Präsident.

## Übersicht

- **Lage:** Wartungen und Störungen, die dein Haus betreffen. Zuerst hier nachsehen.
  Legt die Technik eine Wartung oder Störung an, kommt eine Benachrichtigung („Geplant: …“,
  „Läuft jetzt: …“) – auf Android sofort (Google FCM, sonst eigene Verbindung zum Rosenweg;
  spätestens nach 15 Minuten), auch bei geschlossener App. Ist sie vorbei, verschwindet sie.
  Automatisch erkannte Geräte-Ausfälle stehen nur in der Liste.
- **Mein Anschluss:** die Netzwerkdose deiner Wohnung. Zustand, Geschwindigkeit und Anschlusspunkt.
  - **Adressblock:** die festen Adressen deiner Wohnung im Rosenweg-Netz. Eine freie Adresse
    kannst du für ein Gerät reservieren („Reservieren“, MAC-Adresse und Bezeichnung eintragen). Das
    Gerät bekommt dann immer diese Adresse und ist an deiner Netzwerkdose freigeschaltet. Es muss zu
    deiner Wohnung gehören: am Kabel an deiner Dose oder im WLAN deines Hauses. Benutzt ein Gerät
    eine Adresse schon, kannst du genau dieses Gerät darauf festhalten. „Lösen“ nimmt Adresse und
    Freischaltung zurück; hängt noch eine Portweiterleitung oder ein IPv6-Netz daran, sagt die App,
    was zuerst weg muss. Die erste Adresse im Block gibt die Technik vor. Das „i“ neben einer eigenen
    Reservierung zeigt Maske, Gateway und DNS für Geräte, die man von Hand einrichtet.
  - **Gastnetz an der Dose:** schaltet das Gastnetz „Rosenweg-Guest“ zusätzlich auf deine Dose
    (getaggt als VLAN 8), damit dein eigener Access Point es ausstrahlen kann. Dein Router oder
    Access Point muss es einem eigenen WLAN zuordnen.
  - **Geräte-MAC:** erscheint nur noch, wenn am Anschluss eine hinterlegt ist oder noch kein
    Adressblock zugeteilt ist. Neuer Router? „MAC ändern“ und die neue MAC eintragen.
- **Störung melden:** öffnet Rosenweg Reparatur mit Kategorie „Netzwerk“. Dein Anschluss und die
  letzte Messung stehen schon im Text, du ergänzt nur, was nicht geht. Läuft gerade eine Wartung,
  fragt die App vorher nach.
- **Geschwindigkeit:** „Messen“ misst bis zum Server im Rosenweg (Ping, Download, Upload). Im WLAN
  begrenzt oft die Funkstrecke, nicht der Anschluss: zum Vergleich mit dem Kabel messen. Ins
  Internet misst die Init7-Seite („Ins Internet messen“).

## WLAN

- **Haus-WLAN:** Das Passwort gilt für alle Bewohner deines Hauses und öffnet das ganze Hausnetz.
  Es steht erst nach „Zeigen“ da. Der QR-Code ist zum Scannen mit deinem eigenen zweiten Gerät,
  die App bietet ihn nicht zum Teilen an. Auf dem Handy sind Bildschirmfotos währenddessen gesperrt.
- **Gast-WLAN:** Für Besuch. Offen, ohne Passwort. Den QR-Code kannst du zeigen oder mit
  „QR-Code teilen“ als Bild schicken.
- **Eigenes Netz:** ein Netz, das vom Hausnetz getrennt und nur für deine Geräte da ist. Du bekommst es
  mit einem Netzwerk-Antrag (Reiter „Netz“). Dein eigenes oder ein mitgenutztes Netz erscheint hier
  als weitere Karte.

## Netz

**Eigene Netze:** Ein eigenes Netz ist vom Hausnetz getrennt und nur für deine Geräte da, z. B. für
Smart-Home-Geräte oder ein Büro. Das ist etwas anderes als dein Anschluss (die Dose in der Wohnung,
siehe Übersicht): Für eine einzelne feste Adresse brauchst du kein eigenes Netz.

1. „Netz beantragen“: Einheit wählen, Art („Netz mit Router und DHCP“: Rosenweg betreibt Router und
   Adressvergabe; „Nur VLAN“: du machst beides selbst), auf Wunsch ein eigenes WLAN-Passwort, den
   Zweck (Pflicht), Grösse, Anzahl Geräte und Mitnutzer (E-Mail-Adressen anderer Bewohner).
2. Die Technik genehmigt den Antrag und teilt das VLAN zu. Bis dahin kannst du ihn **ändern** oder
   **zurückziehen**. Danach ändert nur noch die Technik.
3. Läuft das Netz, zeigt das „i“ seine Werte (IP-Bereich, Gateway, DNS, VLAN, IPv6).
4. **WLAN-Passwort** (bei Netzen mit eigenem WLAN): Geräte, die sich im WLAN „Rosenweg“ mit diesem
   Passwort anmelden, landen in deinem Netz. „Zeigen“, „Kopieren“ und „QR-Code“ wie beim
   Haus-WLAN. „WLAN-Passwort ändern“ würfelt ein neues (oder du wählst selbst eines, 8–63 Zeichen
   ohne Umlaute). Danach müssen **alle Geräte in diesem Netz** das neue Passwort eingeben.
5. **Löschen:** Als Antragsteller baust du mit „Netz löschen“ das ganze Netz ab, auch für die
   Mitnutzer. Als Mitnutzer trägst du dich mit „Austragen“ nur selbst aus; das Netz bleibt.

VXLAN und die Wahl des VRF gibt es vorerst nur auf isp.rosenweg4303.ch („Mein Zugang“); die App zeigt
sie an.

**Portweiterleitungen:** Damit ist ein Gerät von aussen erreichbar, z. B. ein Netzwerkspeicher. Das
Gerät braucht zuerst eine reservierte Adresse (Übersicht, „Mein Anschluss“, Adressblock) oder
steht in deinem eigenen Netz.

1. „Portweiterleitung beantragen“: Gerät wählen, Port am Gerät, Protokoll und Bezeichnung eintragen.
2. Vorgabe ist **nur im Rosenweg-Netz**: Du wählst, aus welchen Häusern zugegriffen werden darf
   (mindestens eines).
3. „Auch aus dem Internet“ ist ein eigener Schalter mit Warnung: Dann kann jeder auf der Welt
   diesen Port ansprechen. Nur einschalten, wenn es nötig ist; für den eigenen Zugriff von
   unterwegs ist ein VPN-Konto der sicherere Weg.
4. Die Technik bewilligt jeden Antrag, erst dann wird er eingerichtet. Die Liste zeigt den Stand
   („Beantragt – wartet auf die Technik“, „Aktiv“, „Abgelehnt“ mit Grund) und die Adresse, unter
   der das Gerät erreichbar ist. Die Portnummer nach aussen vergibt das System.

Löschen (Papierkorb) wirkt sofort. Höchstens 20 Portweiterleitungen je Anschluss.

**IPv6 für eigenen Router:** Nur nötig, wenn du hinter deinem Anschluss einen eigenen Router
betreibst (z. B. eine eigene UniFi-Konsole). Er bekommt ein eigenes IPv6-Netz (ein /60, das sind
16 Netze zu /64), fest an ihn geroutet. Ohne eigenen Router haben deine Geräte IPv6 schon vom Hausnetz.

1. Zuerst in der Übersicht unter „Mein Anschluss“ eine Adresse für den Router reservieren
   (MAC-Adresse seines WAN-Anschlusses). Der Router am Anschluss selbst steht schon zur Wahl.
2. „IPv6-Präfix beantragen“, Router wählen. Der Router muss sein WAN per IPv6 (SLAAC) im Hausnetz
   beziehen, mit fester Adresse (EUI-64, keine Privacy-Adresse).
3. Die Technik bestätigt den Antrag. Solange er offen ist, kannst du ihn zurückziehen.
4. Ist das Präfix aktiv, zeigt die Karte das /60, die 16 Netze daraus und was im Router
   einzutragen ist. Ein aktives Präfix gibt nur die Technik zurück.

## VPN

Mit dem VPN bist du unterwegs im Netz deines Hauses. Du brauchst die WireGuard-App. Ein VPN-Konto
gilt für ein Gerät: lege für jedes Gerät ein eigenes an.

1. „Neues VPN-Konto“, Namen des Geräts eintragen, „VPN-Konto anlegen“.
2. Die App erzeugt den Schlüssel auf diesem Gerät. Rosenweg bekommt nur den öffentlichen Teil.
3. Handy oder Tablet: in der WireGuard-App „+“, „QR-Code scannen“. Computer: „Als Datei sichern“
   und in der WireGuard-App importieren (Linux: `nmcli connection import type wireguard file <Datei>`).

Der QR-Code und die Datei enthalten deinen privaten Schlüssel; gib sie nicht weiter. VPN-Konten, die
auf einem anderen Gerät angelegt wurden, kannst du hier umbenennen und löschen, aber nicht
anzeigen. Wer auszieht, dessen VPN-Konten werden gesperrt.

## Mail

Deine Mailboxen bei Rosenweg. „Mailbox beantragen“ richtet eine gewöhnliche Adresse sofort ein und
zeigt das Passwort **einmal**. Speichere es in deinem Passwortmanager und lösche das Anfangspasswort
dann beim Server. Funktionsadressen wie info@ oder technik@ und jede weitere Mailbox, wenn du schon
drei hast, prüft zuerst die Technik: sie stehen in der Liste als „Wartet auf die Technik“.
„Webmail“ öffnet das Postfach im Browser.

## Geteilte Telefone

Nur lesend: Übersicht (Lage, Anschluss, Störung melden) und das Gast-WLAN. Kein Haus-Passwort
(das WLAN setzt Rosenweg Gerät selbst), kein VPN, keine MAC-Änderung, keine Mailboxen.

## Aktualisieren

Die App meldet neue Fassungen selbst („Neue Fassung verfügbar“). Auf den
Stationen und mit Rosenweg Gerät aktualisiert die Technik, dort kommt kein
Hinweis.
