# Rosenweg ISP – Anleitung

Mit dieser App verwaltest du den Anschluss deiner Wohnung und alles rund ums Rosenweg-Netz:
Störungen im Haus, WLAN, eigene Netze, VPN, Geschwindigkeit messen und Mailboxen.

Die Anleitung hat drei Teile:

- [Für Bewohner](#für-bewohner)
- [Im Browser (Web)](#im-browser-web)
- [Für die Technik](#für-die-technik)

## So redet die App

Die App benutzt überall dieselben Wörter.

| Wort | Das heisst |
|---|---|
| **Beantragen** | Du stellst einen Antrag. |
| **Zurückziehen** | Du nimmst deinen Antrag zurück, solange er noch offen ist. |
| **Bewilligen / Ablehnen** | Die Technik entscheidet über deinen Antrag. |
| **Löschen** | Etwas gibt es danach nicht mehr. |
| **Sperren / Entsperren** | Ein Zugang bleibt bestehen, geht aber nicht mehr – oder wieder. |
| **Entziehen** | Die Technik nimmt etwas Bewilligtes wieder weg. |

Ein Antrag hat immer einen dieser Zustände:

| Zustand | Das heisst |
|---|---|
| **Wartet auf die Technik** | Dein Antrag ist da. Die Technik hat noch nicht entschieden. |
| **Bewilligt – wird eingerichtet** | Die Technik hat Ja gesagt. Es läuft aber noch nicht. |
| **Läuft** | Alles ist eingerichtet. Du kannst es benutzen. |
| **Abgelehnt** | Die Technik hat Nein gesagt. Der Grund steht dabei. |

Zuerst steht immer das Alltagswort. Das Fachwort steht in Klammern dahinter, zum Beispiel
«Netze verbinden (VXLAN)». Ein kleines «i» erklärt das Wort in einem Satz.

Zwei Dinge sind nicht dasselbe:

- **Anschluss:** die Netzwerkdose deiner Wohnung.
- **Eigenes Netz:** ein Netz nur für deine Geräte. Das beantragst du.

Geht etwas nicht, sagt die App in einem Satz, was passiert ist und was du tun kannst. Unter
«Einzelheiten» steht der genaue Text. Den kannst du kopieren und der Technik schicken.

---

# Für Bewohner

## Installieren

Lade auf [www.rosenweg4303.ch/apps](https://www.rosenweg4303.ch/apps) die Datei für dein Gerät.
An den Rosenweg-Stationen ist die App schon da (Startmenü, Bereich «Rosenweg»).
Du kannst die App auch ohne Installieren im Browser benutzen, siehe [Im Browser (Web)](#im-browser-web).

## Anmelden

Tippe beim ersten Start auf «Mit Rosenweg-Konto anmelden». Halte dann die Rosenweg-Karte an den
Leser oder bestätige den QR-Code mit dem Handy. An den Stationen geht es ohne Eingabe
(Domänenanmeldung). Auf den geteilten Telefonen meldet dich die Karte am Telefon an. In der App
gibt es dort kein «Abmelden».

## Wer was sieht

Die App ist für Bewohner: für alle, die in einer Wohnung im Rosenweg wohnen, ab dem Einzug.
Eigentümer einer vermieteten Wohnung und Verwalter sehen kein Haus-WLAN, keinen Anschluss und
kein VPN.

Die Reiter Start, Anschluss, WLAN, VPN & Mail und Mehr zeigen nur, was zu dir gehört. Das gilt auch für
Technik und Präsident. Sie haben dazu den Bereich «Technik», siehe
[Für die Technik](#für-die-technik).

## Die fünf Reiter

Unten am Handy, links am Computer:

- **Start** – Lage im Haus, «Was möchtest du tun?», Störung melden, Geschwindigkeit messen.
- **Anschluss** – die Netzwerkdose deiner Wohnung mit deinen Geräten.
- **WLAN** – Haus-WLAN, Gast-WLAN, WLAN deiner eigenen Netze.
- **VPN & Mail** – VPN-Konten und Mailboxen auf einer Seite.
- **Mehr** – eigenes Netz, von aussen erreichbar, IPv6 für den eigenen Router, eigene Webadresse,
  eigene Mail-Domain, Netze verbinden. Das braucht nur, wer eigene Netze, Server oder Router
  betreibt. Jeder Eintrag zeigt, wie viel es dort schon gibt und ob etwas auf die Technik wartet.

### Einfach oder Experte

Die App zeigt zuerst die einfache Ansicht: Alltagswörter, keine Fachwörter, und geführte Wege mit
wenigen Fragen. Mit dem Schalter **«Experten-Ansicht»** (oben im Reiter «Mehr» und in den
Einstellungen) stehen die Fachwörter dahinter, zum Beispiel «Netze verbinden (VXLAN)», und die
Formulare zeigen gleich alle Felder. Es fehlt in keiner der beiden Ansichten etwas: in der
einfachen Ansicht führt ein Knopf («Weitere Angaben», «Alle Felder zeigen») zu den übrigen Feldern.
Die Wahl gilt für dieses Gerät. Auf einem geteilten Telefon beginnt die nächste Person wieder mit
der einfachen Ansicht. Diese Anleitung nennt die Fachwörter in Klammern.

## Start

**Was möchtest du tun?** Sechs Knöpfe für die häufigen Anliegen: Gerät anschliessen,
WLAN-Passwort zeigen, von unterwegs ins Heimnetz, Mailadresse, Gerät von aussen erreichbar
machen, eigenes WLAN oder eigenes Netz. Jeder führt an die richtige Stelle.

- **Gerät anschliessen.** Die App zeigt die Geräte, die gerade am Kabel an deiner Netzwerkdose
  hängen. Tippe dein Gerät an, gib ihm einen Namen, fertig. Steht es nicht in der Liste (Gerät im
  WLAN, hinter einem eigenen Router, oder die Liste ist gerade nicht zu haben), trägst du die
  MAC-Adresse von Hand ein. Die Liste zeigt nur deine eigene Dose.
- **Von unterwegs ins Heimnetz.** Name des Geräts, ein Knopf, dann QR-Code und Datei für die
  WireGuard-App. Der Schlüssel entsteht auf deinem Gerät. Die zwei anderen Wege (eigener Schlüssel,
  Schlüssel vom Server) gibt es in der Experten-Ansicht.
- **Gerät von aussen erreichbar machen.** Gerät, Port, Name. Die Vorgabe ist «nur für Nachbarn im
  Rosenweg», aus allen Häusern; «Auch aus dem Internet» ist ein eigener Schalter mit Warnung.
  Ist noch kein Gerät eingetragen, führt ein Knopf zuerst dorthin.
- **Eigenes WLAN oder eigenes Netz.** Drei Fragen: für welche Wohnung, wozu, wie viele Geräte.
  Die App wählt daraus die Grösse (bis 6, 14, 30 oder 254 Geräte; ohne Zahl wählt die Technik) und
  nimmt sonst die Vorgaben des vollen Formulars: fertiges Netz, für sich allein, mit Internet,
  eigenes WLAN-Passwort nur auf Wunsch. Vor dem Absenden siehst du alles zusammengefasst.
- **Mailadresse.** Eine gewöhnliche Adresse wird sofort eingerichtet; Funktionsadressen und die
  vierte Mailbox prüft zuerst die Technik.

**Lage.** Hier stehen Wartungen und Störungen, die dein Haus betreffen. Schau zuerst hier nach,
wenn etwas nicht geht. Legt die Technik eine Wartung oder Störung an, bekommst du eine Meldung
(«Geplant: …», «Läuft jetzt: …»). Auf Android kommt sie sofort, spätestens nach 15 Minuten, auch
wenn die App zu ist. Ist die Wartung vorbei, verschwindet die Meldung. Ausfälle von Geräten, die
das System selbst erkennt, stehen nur in der Liste.

**Störung melden.** Der Knopf öffnet Rosenweg Reparatur mit der Kategorie «Netzwerk». Dein
Anschluss und die letzte Messung stehen schon im Text. Du schreibst nur dazu, was nicht geht.
Läuft gerade eine Wartung, fragt die App vorher nach.

**Geschwindigkeit.** «Messen» misst bis zum Server im Rosenweg (Ping, Download, Upload). Im WLAN
bremst oft die Funkstrecke, nicht der Anschluss. Miss zum Vergleich auch am Kabel. Die
Geschwindigkeit ins Internet misst die Seite von Init7 («Ins Internet messen»).

## Anschluss

Das ist die Netzwerkdose deiner Wohnung. Der Anschluss trägt den Namen deiner
Erschliessung, zum Beispiel «Anschluss RW9-3.OG». Du siehst Zustand, Geschwindigkeit und
Anschlusspunkt.

- **Meine Geräte (feste Adressen).** Deine Wohnung hat einen Block fester Adressen im
  Rosenweg-Netz. Mit «Gerät eintragen» gibst du einem Gerät eine freie Adresse daraus. Du trägst
  einen Namen und die MAC-Adresse des Geräts ein. Das Gerät bekommt dann immer diese Adresse und
  darf an deiner Dose ins Netz. Es muss zu deiner Wohnung gehören: am Kabel an deiner Dose oder
  im WLAN deines Hauses. Benutzt ein Gerät eine Adresse schon, kannst du genau dieses Gerät
  dafür eintragen.
  «Gerät entfernen» nimmt dem Gerät die Adresse wieder weg. Hängt noch etwas daran (ein Gerät, das von
  aussen erreichbar ist, oder IPv6 für deinen Router), sagt dir die App, was zuerst weg muss.
  Die erste Adresse im Block gibt die Technik vor. Das «i» neben einem eingetragenen Gerät zeigt
  Maske, Gateway und DNS. Die brauchst du nur, wenn du ein Gerät von Hand einrichtest.
- **Gast-WLAN über meinen eigenen WLAN-Sender ausstrahlen (VLAN 8, getaggt).** Der Schalter legt
  das Gastnetz «Rosenweg-Guest» zusätzlich auf deine Dose. So kann dein eigener WLAN-Sender
  (Access Point) es ausstrahlen. Du musst es in deinem Router oder WLAN-Sender einem eigenen WLAN
  zuordnen.
- **Geräte-MAC.** Erscheint nur, wenn am Anschluss eine MAC-Adresse hinterlegt ist oder deine
  Wohnung noch keinen Adressblock hat. Neuer Router? Tippe auf «MAC ändern» und trage die neue
  MAC-Adresse ein.

**Anschluss beantragen (Erschliessung).** Erscheint nur, wenn eine deiner Wohnungen noch keinen
Anschluss hat. Du wählst die Wohnung und die Art (Glasfaser, LAN, nur WLAN, nur TV). Du kannst
eine Bemerkung schreiben. Den Hinweis zu den Kosten musst du bestätigen. Die Technik legt den
Anschluss an oder lehnt mit Grund ab. Solange der Antrag auf die Technik wartet, kannst du ihn
zurückziehen. Beantragen können alle, die bei der Wohnung als aktiver Kontakt eingetragen sind.

**Gerät an einem allgemeinen Anschluss.** Das ist für ein eigenes Gerät an einer
Dose, die nicht zu deiner Wohnung gehört. Zum Beispiel ein WLAN-Sender im Keller.

1. Tippe auf «Gerät eintragen».
2. Wähle die Dose aus der Liste. Fehlt sie, beschreibe den Ort.
3. Trage Name und MAC-Adresse des Geräts ein.
4. Wähle eine freie Adresse aus dem Block deiner Wohnung.

Die Technik prüft den Antrag. Erst wenn sie ihn bewilligt, gehört die Adresse dem Gerät. Einen
offenen Antrag kannst du zurückziehen. Ein bewilligtes Gerät kannst du wieder löschen; die
Adresse wird dann frei. Der Abschnitt erscheint nur, wenn du einen Anschluss hast.

## WLAN

- **Haus-WLAN.** Das Passwort gilt für alle Bewohner deines Hauses und öffnet das ganze Hausnetz.
  Du siehst es erst nach «Zeigen». Der QR-Code ist zum Scannen mit deinem eigenen zweiten Gerät.
  Die App bietet ihn nicht zum Teilen an. Auf dem Handy sind Bildschirmfotos in dieser Zeit
  gesperrt.
- **Gast-WLAN.** Für Besuch. Offen, ohne Passwort. Den QR-Code kannst du zeigen oder mit
  «QR-Code teilen» als Bild schicken.
- **Eigenes Netz.** Hast du ein eigenes Netz mit WLAN oder nutzt du eines mit, erscheint es hier
  als weitere Karte. Ein eigenes Netz beantragst du im Reiter «Mehr».

## Mehr

Jeder Eintrag öffnet eine eigene Seite.

### Eigenes Netz

Ein eigenes Netz ist vom Hausnetz getrennt. Es ist nur für deine Geräte da, zum Beispiel für
Smart-Home-Geräte oder ein Büro. Das ist etwas anderes als der Anschluss deiner Wohnung. Für ein
einzelnes Gerät mit fester Adresse brauchst du kein eigenes Netz.

1. **Beantragen.** Du wählst die Wohnung und die Art:
   «Netz mit Router und DHCP» – Rosenweg betreibt Router und Adressvergabe.
   «Nur VLAN» – du machst beides selbst.
   Dazu gibst du an: den Zweck (Pflicht), die Grösse, die Anzahl Geräte, auf Wunsch ein eigenes
   WLAN-Passwort und Mitnutzer (E-Mail-Adressen anderer Bewohner).
2. **Warten.** Der Antrag steht auf «Wartet auf die Technik». Bis die Technik entscheidet, kannst
   du ihn ändern oder zurückziehen. Danach ändert nur noch die Technik.
3. **Läuft.** Das «i» zeigt die Werte des Netzes (IP-Bereich, Gateway, DNS, VLAN, IPv6).
4. **WLAN-Passwort** (bei Netzen mit eigenem WLAN). Geräte, die sich im WLAN «Rosenweg» mit
   diesem Passwort anmelden, landen in deinem Netz. «Zeigen», «Kopieren» und «QR-Code» gehen wie
   beim Haus-WLAN. «WLAN-Passwort ändern» würfelt ein neues. Du kannst auch selbst eines wählen
   (8–63 Zeichen, ohne Umlaute). Danach müssen **alle Geräte in diesem Netz** das neue Passwort
   eingeben.
5. **Löschen.** Hast du das Netz beantragt, löschst du mit «Netz löschen» das ganze Netz – auch
   für die Mitnutzer. Bist du Mitnutzer, nimmst du nur dich selbst heraus. Das Netz bleibt.

**Welche meiner Netze dürfen miteinander reden? (VRF).** Bei Netzen mit Router und DHCP legst du
fest, welche deiner Netze sich sehen. Netze in derselben Netz-Gruppe erreichen sich. Netze in
verschiedenen Gruppen erreichen sich nicht. Eine eigene Gruppe heisst: Das Netz ist für sich
allein. Du wählst die Gruppe im Antrag oder später. Bei einem laufenden Netz sind die
Verbindungen beim Ändern kurz unterbrochen.

### Gerät von aussen erreichbar machen (Portweiterleitung)

Damit ist ein Gerät von aussen erreichbar, zum Beispiel ein Netzwerkspeicher. Das Gerät muss
zuerst eingetragen sein (Reiter «Anschluss», «Meine Geräte») oder in deinem
eigenen Netz stehen.

1. Wähle das Gerät. Trage den Port am Gerät, das Protokoll und einen Namen ein.
2. Die Vorgabe ist **nur für Nachbarn im Rosenweg**. Du wählst, aus welchen Häusern man zugreifen
   darf (mindestens eines).
3. **Auch aus dem Internet** ist ein eigener Schalter mit Warnung. Dann kann jeder auf der Welt
   diesen Port ansprechen. Schalte das nur ein, wenn es nötig ist. Willst du nur selbst von
   unterwegs zugreifen, ist ein VPN-Konto sicherer.
4. Die Technik bewilligt jeden Antrag. Erst dann wird er eingerichtet. Die Liste zeigt den
   Zustand und die Adresse, unter der das Gerät erreichbar ist. Die Portnummer nach aussen
   vergibt das System.

Löschen (Papierkorb) wirkt sofort. Es gibt höchstens 20 Portweiterleitungen je Anschluss.

### IPv6 für meinen eigenen Router (/60, 16 Netze)

Das brauchst du nur, wenn du hinter dem Anschluss deiner Wohnung einen eigenen Router betreibst.
Der Router bekommt 16 eigene IPv6-Netze. Ohne eigenen Router haben deine Geräte IPv6 schon vom
Hausnetz.

1. Trage zuerst den Router ein (Reiter «Anschluss», «Gerät eintragen», mit
   der MAC-Adresse seines WAN-Anschlusses). Der Router am Anschluss selbst steht schon zur Wahl.
2. Beantrage IPv6 und wähle den Router. Der Router muss seine IPv6-Adresse im Hausnetz selbst
   beziehen (SLAAC), und zwar eine feste (EUI-64, keine Privacy-Adresse).
3. Die Technik bewilligt den Antrag. Solange er wartet, kannst du ihn zurückziehen.
4. Läuft es, zeigt die Karte das /60, die 16 Netze daraus und was du im Router eintragen musst.
   Laufendes IPv6 entzieht nur die Technik. Melde dich dort, wenn du es nicht mehr brauchst.

### Eigene Webadresse (Reverse-Proxy)

Ein Name im Internet (zum Beispiel cloud.beispiel.ch) führt zu einem Gerät in deinem Netz. Oder
er leitet auf eine andere Adresse weiter («Webadresse weiterleiten (Umleitung)», dauerhaft oder
vorübergehend).

1. Trage bei deinem DNS-Anbieter einen CNAME auf den Namen ein, den die App nennt.
2. «DNS prüfen» zeigt, ob der Eintrag stimmt.
3. Eine Webadresse auf dein Gerät bewilligt danach die Technik.

«Im Internet erreichbar» ist ausgeschaltet, bis du es bewusst einschaltest.

### Netze verbinden (VXLAN)

Das verbindet eigene Netze in verschiedenen Wohnungen, als lägen sie am selben Kabel. Eine
Wohnung besitzt die Verbindung und kann andere einladen.

- «Wartet auf dich» zeigt, was du entscheiden musst: eine Gegenstelle in deinem Adressblock,
  einen Änderungsantrag oder eine Übergabe des Besitzes.
- Als Teilnehmerin wählst du deine Netze selbst. Änderungen an den Einstellungen gehen als Antrag
  an die Besitzerin.
- Ein neues Netz direkt in der Verbindung beantragst du beim eigenen Netz, Art
  «Netz in einem VXLAN».
- Wichtig: Eine Gegenstelle darf das Netz nie zurück auf ein Rosenweg-VLAN legen. Sonst entsteht
  eine Schleife.

## VPN

Im Reiter «VPN & Mail», oben (am Computer links). Mit dem VPN bist du unterwegs im Netz deines Hauses. Du brauchst die WireGuard-App. Ein VPN-Konto
gilt für ein Gerät. Lege für jedes Gerät ein eigenes an.

1. Tippe auf «Neues VPN-Konto». Trage den Namen des Geräts ein. Tippe auf «VPN-Konto anlegen».
2. Die App erzeugt den Schlüssel auf diesem Gerät. Rosenweg bekommt nur den öffentlichen Teil.
3. Handy oder Tablet: in der WireGuard-App «+», «QR-Code scannen».
   Computer: «Als Datei sichern» und in der WireGuard-App importieren
   (Linux: `nmcli connection import type wireguard file <Datei>`).

Der QR-Code und die Datei enthalten deinen privaten Schlüssel. Gib sie nicht weiter.

Für besondere Fälle gibt es beim Anlegen zwei weitere Wege:

- **Eigener öffentlicher Schlüssel.** Für ein anderes Gerät. Du erzeugst das Schlüsselpaar dort
  in der WireGuard-App und trägst hier nur den öffentlichen Schlüssel ein. Die Angaben für die
  WireGuard-App siehst du danach nur dieses eine Mal.
- **Schlüssel vom Server (Rückfall).** Für ältere Geräte. Der Server erzeugt den Schlüssel. Der
  private Schlüssel liegt dann auch auf dem Server. Die Konfiguration kannst du später wieder
  abrufen.

VPN-Konten, die du auf einem anderen Gerät angelegt hast, kannst du hier umbenennen und löschen,
aber nicht anzeigen. Wer auszieht, dessen VPN-Konten werden gesperrt.

## Mail

Im Reiter «VPN & Mail», unter dem VPN (am Computer rechts). Hier stehen deine Mailboxen bei Rosenweg.

- **Mailbox beantragen.** Eine gewöhnliche Adresse wird sofort eingerichtet. Die App zeigt das
  Passwort **einmal**. Speichere es in deinem Passwortmanager. Lösche danach das Anfangspasswort
  beim Server.
- **Die Technik prüft:** Funktionsadressen wie info@ oder technik@ und jede weitere Mailbox, wenn
  du schon drei hast. Sie stehen in der Liste als «Wartet auf die Technik».
- **Antrag zurückziehen.** Das geht, solange der Antrag auf die Technik wartet. Eine
  eingerichtete Mailbox löscht nur die Technik. Melde dich dort.
- **Webmail** öffnet das Postfach im Browser.
- **Spam-Quarantäne.** Das sind Mails, die der Filter als Spam zurückhält. Die Seite fragt nach
  deiner Mail-Adresse und schickt dir den Anmelde-Link per Mail.
- **Eigene Mail-Domain (Mail-Relay).** Nur wenn du einen eigenen Mailserver betreibst. Du meldest
  die Domain an und setzt ihren MX-Eintrag auf den Mailfilter von Rosenweg. Der Filter hält Spam
  zurück und reicht die Mails an deinen Server weiter. «MX prüfen» zeigt, ob der Eintrag stimmt.
  Danach bewilligt die Technik die Domain.

## Geteilte Telefone

Auf einem geteilten Telefon meldet dich die Karte an. Danach hast du dieselben Bereiche und
Rechte wie am eigenen Gerät. Nur «Abmelden» fehlt. Das macht Rosenweg Gerät. Ein VPN-Konto legst
du besser am eigenen Gerät an: Der Schlüssel liegt auf dem Gerät, auf dem du das Konto anlegst.

## Aktualisieren

Die App meldet neue Fassungen selbst («Neue Fassung verfügbar»). Auf den Stationen und mit
Rosenweg Gerät aktualisiert die Technik. Dort kommt kein Hinweis.

---

# Im Browser (Web)

Die App läuft auch im Browser. Du musst nichts installieren.

**Adresse:** <https://isp.rosenweg4303.ch/app/isp/>

**Ohne Anmeldung** siehst du:

- die Lage: ob die Dienste laufen und welche Wartungen bekannt sind. Die Seite lädt jede Minute
  neu, solange sie offen ist.
- eine **Vorführung**. Du wählst, als wer du sie ansehen willst (Bewohnerin, Technik, Präsident,
  ohne Wohnung). Alle Daten darin sind erfunden.

**Anmelden.** Tippe auf «Anmelden». Du meldest dich mit deinem Rosenweg-Konto an. Bist du auf der
Rosenweg-Website schon angemeldet, bist du es auch hier. Ein eigenes Passwort für diese Seite
gibt es nicht. Erst nach der Anmeldung siehst du Anschluss, WLAN, VPN und Mail.

**Das ist im Browser anders:**

- **VPN-Schlüssel werden nicht gespeichert.** Der Schlüssel entsteht im Browser. Der Browser
  speichert ihn nicht, und Rosenweg kennt ihn nicht. Den QR-Code und die Datei gibt es darum
  **nur einmal**, gleich nach dem Anlegen. Halte das Gerät bereit, das ins VPN soll. Scanne den
  QR-Code sofort oder sichere die Datei. Willst du die Seite vorher verlassen, fragt sie nach.
  Hast du den Schlüssel verpasst, lösche das VPN-Konto und lege ein neues an. Nur beim Weg
  «Schlüssel vom Server (Rückfall)» kannst du die Konfiguration später wieder abrufen.
- **Kein Push.** Der Browser schickt dir keine Meldungen, wenn die Seite zu ist. Ist die Seite
  offen, lädt «Start» jede Minute neu.
- **Kein Schutz vor Bildschirmfotos.** Das kann keine Web-Seite. WLAN-Passwörter bleiben darum
  hinter «Zeigen».
- **Manche Links der Technik** gehen nur im Haus oder über das VPN. Das steht jeweils dabei.

Solange die neue Ansicht neben der alten läuft, bringt dich «Zur bisherigen Ansicht» zurück zu
den alten Seiten.

---

# Für die Technik

Den Bereich «Technik» sehen nur Technik und Präsident – am eigenen Gerät, auf geteilten Telefonen
und im Browser gleich. Ob jemand etwas darf, entscheidet allein der Server. Die App blendet den
Bereich nur ein oder aus. Einige Teile gibt der Server nur der Gruppe Technik, nicht dem
Präsidenten. Das steht unten jeweils dabei.

Die Wörter sind dieselben wie bei den Bewohnern: Anträge **bewilligen** oder **ablehnen**,
Bestehendes **löschen**, Zugänge **sperren**, Bewilligtes **entziehen**.

## Sich zurechtfinden

Die Technik beginnt mit **Aufgaben**: alle offenen Anträge aus allen Bereichen in einer Liste,
die ältesten zuerst. Darunter stehen fünf Gruppen:

| Gruppe | Seiten |
|---|---|
| **Anschlüsse** | Anschlüsse · Erschliessung (Anträge) · Allgemeine Anschlüsse (Ports) · Feste Adressen (Fix-IP) |
| **Netze** | Eigene Netze (mit den Verbindungen, VXLAN) · Router für eigene Netze · IPv6 für eigene Router · Von aussen erreichbar (Portweiterleitung) · Eigene Webadresse (Reverse-Proxy) |
| **Dienste** | VPN-Konten · Mail (Server und Domains) · WLAN-Passwörter · Access Points |
| **Betrieb** | Lagebild (NOC) · Wartungen · Host-Meldungen · App-Versionen · Problemmeldungen · Netzwerk |
| **Nachweise** | Zugriffsprotokoll · Verbindungsnachweis · Mail-Berichte (DMARC) |

- **Am Desktop und am Tablet quer** steht links eine Leiste mit allen Seiten. Dort stehen kurze
  Namen («Von aussen erreichbar»); der volle Name mit dem Fachwort steht über der Seite. Der
  Inhalt nutzt die ganze Breite des Fensters.
- **Am Handy** steht oben, wo du bist. Tippe darauf («Menü»), dann erscheinen alle Seiten.
- Neben einer Seite steht eine **Zahl**, wenn dort etwas offen ist. Ein **«?»** heisst: Die Zahl
  liess sich nicht laden. Öffne die Seite, dort steht der Fehler.

## Listen: suchen, filtern, sortieren

Über den langen Listen (Anschlüsse, feste Adressen, eigene Netze, von aussen erreichbar,
VPN-Konten, Mailboxen) steht ein Suchfeld. Es sucht in allem, was die Karte zeigt: Nummer, Name,
Person, Wohnung, Adresse. Mehrere Wörter müssen alle vorkommen. Daneben stehen Filter, zum
Beispiel «Braucht die Technik» oder «Läuft», je mit der Zahl der Einträge.

- **Am Desktop** steht die Liste als Tabelle. Ein Klick auf einen Spaltenkopf sortiert, ein
  zweiter dreht die Reihenfolge. Ein Klick auf eine Zeile zeigt die Karte mit allen Angaben und
  Knöpfen – bei einem breiten Fenster daneben, sonst an Stelle der Tabelle («Zurück zur Liste»).
- **Am Handy** stehen die Karten untereinander wie bisher.

## Formulare

Die Pflichtfelder stehen oben. Was eine Vorgabe hat, die meistens stimmt, liegt unter **«Weitere
Angaben»**. Beim Bearbeiten ist dieser Teil schon aufgeklappt, wenn dort etwas von der Vorgabe
abweicht.

Alles, was im Netz etwas schaltet oder etwas löscht, fragt vorher nach und sagt, was passiert.
Verlangt der Server für eine Aktion eine frische Anmeldung, fragt die App danach und wiederholt
die Aktion.

## Anträge entscheiden

Offene Anträge stehen unter **Aufgaben** und zusätzlich auf der Seite ihres Bereichs. In den
Aufgaben kannst du die meisten direkt bewilligen oder ablehnen; «Zur Seite» führt dorthin, wo
alle Angaben stehen. Die Rückfragen sind dieselben wie auf der Seite. Einen Antrag auf
Erschliessung schliesst du auf seiner Seite ab, weil dazu der Anschluss angelegt sein muss.
Auch eine Portweiterleitung, deren Einrichten scheiterte, steht dort («Erneut einrichten»).
Ein Antrag wartet, bis du ihn bewilligst oder ablehnst. Der Bewohner sieht danach «Bewilligt – wird eingerichtet», «Läuft» oder «Abgelehnt».

## Anschlüsse

- **Anschlüsse (Erschliessung).** Liste aller Anschlüsse mit dem Soll-Zustand und dem Zustand,
  den UniFi gerade meldet. Du kannst einen Anschluss erfassen, ändern und löschen. Anträge auf
  einen Anschluss übernimmst du als Vorlage in einen neuen Anschluss und schliesst sie ab, oder
  du lehnst sie ab.
- **Feste Adressen (Fix-IPs).** Fest vergebene Adressen für eine Wohnung oder einen Dienst:
  ansehen, erfassen, löschen.
- **Allgemeine Anschlüsse.** Dosen, die zu keiner Wohnung gehören. Du legst Dosen an und löschst
  sie. Anträge von Bewohnern für ein Gerät an einer solchen Dose bewilligst du oder lehnst sie
  ab. Ein bewilligtes Gerät kannst du wieder entziehen.

## Netze

- **Eigene Netze.** Anträge auf eigene Netze bewilligen oder ablehnen. Beim Bewilligen sind VLAN,
  Router und Subnetz vom Server vorbelegt. Ein Netz mit Router richtet der Server gleich ein.
  Beim Einrichten von Hand zeigt die App zuerst den Plan des Servers; erst der ausdrückliche
  Knopf richtet ein. Dazu: einen Antrag von Hand als eingerichtet markieren, Mitnutzer und Router
  ändern, das WLAN-Passwort eines fremden Netzes ansehen (der Server hält das fest).
- **Von aussen erreichbar (Portweiterleitung).** Anträge bewilligen (dabei wird eingerichtet; die
  Häuserwahl des Bewohners kannst du anpassen) oder ablehnen. Bestehende löschen, eine neue
  direkt anlegen, Firewall und Router abgleichen.
- **IPv6 für eigene Router (/60).** Anträge bewilligen (vergibt das nächste freie /60 im Block
  des Hauses und legt die Route an) oder ablehnen. Bei laufenden: Next Hop ändern oder das /60
  entziehen. Ohne Antrag direkt anlegen.
- **Eigene Webadressen (Reverse-Proxy) und Umleitungen.** Die Einträge aller Bewohner: bewilligen
  (schaltet sie aktiv), ändern, löschen, direkt anlegen.
- **Router.** Die Router der eigenen Netze: hinterlegen, ändern, löschen. Fehlende
  Router-Container legt die App nach Rückfrage an. Dazu das IPv6-Verzeichnis zum Lesen.

## Dienste

- **VPN-Konten.** Die VPN-Konten aller: anlegen (auch für andere), umbenennen, sperren, löschen,
  Konfiguration und QR-Code abrufen. Dazu «Zugänge ohne Wohnsitz prüfen» und das Protokoll
  (Änderungen, angesehene Passwörter und Konfigurationen). Die Konfiguration enthält den privaten
  Schlüssel: Sie wird nur auf ausdrücklichen Tipp geholt und nie gespeichert.
- **Mail.** Stand von Mailfilter und Postfach-Server. Eigene Mail-Domains (Mail-Relays) aller:
  erfassen, bewilligen, löschen. Mailbox-Anträge bewilligen oder ablehnen, eine Mailbox direkt
  erstellen, ein Passwort zurücksetzen. Passwörter geteilter Mailboxen erscheinen nur auf Tipp
  und werden nie gespeichert.
- **Access Points** (nur Gruppe Technik). Access Points anlegen, einen Einmal-Code ausstellen,
  ein neues Abbild einspielen (der Access Point startet neu, sein WLAN fällt kurz aus), sperren,
  löschen.
- **WLAN-Passwörter.** Alle Haus-Passwörter und die der eigenen Netze. Die Liste wird erst auf
  ausdrücklichen Tipp geholt. Der Server hält jedes Ansehen fest. Beim Verlassen ist sie weg.

## NOC und Meldungen

- **NOC (Lagebild).** Zeigt den Stand von Netz, Mail, Anschlüssen, Geräten, Stationen, geteilten
  Telefonen, Apps, Runnern, Servern und Backup. Lädt alle 30 Sekunden neu. Im Wandbild-Modus alle
  5 Sekunden, mit grösserer Schrift. Die Unterseite «Actions-Läufe» zeigt laufende und wartende
  Läufe.
- **Wartungen.** Eine geplante Wartung anlegen oder eine Störung sofort melden
  («Spontan-Störung»). Speichern und «senden» schicken E-Mail oder WhatsApp an Bewohner. Darum
  fragt die App nach und sagt, wer die Meldung bekommt. Wartungen löschen.
- **Host-Meldungen.** System- und Cron-Meldungen der Proxmox-Hosts.
- **App-Versionen.** Welche Fassung der Rosenweg-Apps auf den Geräten läuft. Nur lesen.
- **Problemmeldungen** (nur Gruppe Technik). Berichte aus «Problem melden» der Apps. Bericht und
  Log kommen erst auf Tipp und werden nicht aufbewahrt.

## Berichte

- **Zugriffsprotokoll** (nur Gruppe Technik). Wer auf den Fileservern und in Nextcloud Dateien
  angelegt, geändert, umbenannt oder gelöscht hat, mit Zeitleiste je Person. Der Server hält jede
  Suche fest.
- **Verbindungsnachweis.** Wer war wann mit welchem Gerät verbunden. Nichts wird aufbewahrt. Der
  Bildschirm ist geschützt, solange die Seite offen ist.
- **DMARC.** Berichte der Mail-Anbieter zu SPF, DKIM und DMARC.
- **Netzwerk.** UniFi-Geräte, aktive Geräte je Netz und Links zu den Admin-Diensten. Diese Links
  gehen nur im Haus oder über das VPN.
