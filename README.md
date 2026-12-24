<p align="center"><img src="assets/logo/rosenweg-internet-512.png" width="96" alt="Logo"></p>
<h1 align="center">Rosenweg ISP</h1>
<p align="center">Anschluss, Störungen im Haus, WLAN, VPN, Speedtest und Mailboxen im Rosenweg-Netz.</p>
<p align="center"><a href="docs/anleitung.md">Anleitung</a> · <a href="https://www.rosenweg4303.ch/apps">Herunterladen</a></p>

Angelegt mit `werkzeug/neue-app.sh` aus der App-Vorlage von
[rosenweg-basis](https://github.com/Rosenweg/rosenweg-basis). Anmeldung, API,
Gerüst, Updater und Logo kommen aus der Basis; hier steht nur, was diese App
eigen macht.

## Läuft auf

| Plattform | Datei | Grenzen |
|---|---|---|
| Linux (Debian 13, Stationen und eigene Rechner) | `rosenweg-internet_<version>_amd64.deb` | Stationen bekommen das Paket vom PXE-Server (os-stationen), dort ist der Updater aus |
| Android 8 und neuer | `rosenweg-internet-<version>.apk` (Rosenweg-Schlüssel) | auf geteilten Telefonen meldet Rosenweg Gerät an und ab |
| Windows 10/11 | `Rosenweg-Internet-<version>-Setup.exe` | unsigniert, solange kein Code-Signing-Zertifikat da ist (SmartScreen fragt einmal) |
| macOS 11 und neuer | `Rosenweg-Internet-<version>.dmg` | ohne Apple Developer ID ad hoc signiert (Gatekeeper fragt beim ersten Start) |
| iOS/iPadOS | – | baut in CI ohne Signatur, verteilt wird erst mit dem Apple Developer Program |

Herunterladen: [www.rosenweg4303.ch/apps](https://www.rosenweg4303.ch/apps).

## Was die App kann

Für Bewohner mit einer Wohnung im Rosenweg (ab dem Einzug), immer rot. Die
Verwaltungsteile (alle WLAN-Passwörter, VPN für andere, Freigaben) bleiben in der
ISP-Verwaltung (Welle 4). Alle Listen sind „nur meine“ (`?nur=meine`), auch für
Technik und Präsident.

| Reiter | Inhalt | API |
|---|---|---|
| Übersicht | Lage im eigenen Haus (Wartungen, Störungen), Anschluss mit dem Namen der Erschliessung (Adressblock: Adresse reservieren/lösen; Gastnetz an der Dose; Geräte-MAC), Störung melden, Speedtest | `GET /api/isp/stoerungen/meine`, `/api/isp/status-summary`, `/api/isp/subscribers/me`, `PUT …/me/:id/mac`, `POST`/`DELETE …/me/:id/reservierungen`, `PUT …/me/:id/gastnetz` |
| WLAN | Haus-WLAN: Passwort erst nach „Zeigen“, QR nur zum Scannen, nichts zum Teilen. Gast-WLAN: QR gross und teilbar | `GET /api/wifi` |
| Netz | Eigene Netze (Netzwerk-Anträge): ansehen, beantragen, offene ändern, zurückziehen/löschen, als Mitnutzer austragen; WLAN-Passwort des eigenen Netzes zeigen und ändern | `GET`/`POST /api/isp/vlan-requests`, `PUT`/`DELETE …/:id`, `PUT …/:id/wlan-passwort` |
| Netz | Portweiterleitungen: ansehen, beantragen (Vorgabe nur Rosenweg-Netz mit Häuserwahl; „aus dem Internet“ als eigener Schalter mit Warnung), löschen; die Technik bewilligt | `GET`/`POST /api/isp/portfreigaben/me`, `DELETE …/me/:id` |
| Netz | IPv6-Präfix (/60) für den eigenen Router: ansehen (Präfix, Netze, Einrichtung), beantragen, offenen Antrag zurückziehen; die Technik bestätigt | `GET`/`POST /api/isp/ipv6-client/me`, `DELETE …/me/:id` |
| Netz | Für Fortgeschrittene: VRF-Wahl je Netz; VXLAN (anlegen, bearbeiten, Netze zuordnen, einladen/annehmen/austreten, Besitz übergeben, Zustimmungen, Änderungsanträge); Web-Routing (Reverse-Proxy, Umleitungen, DNS prüfen) | `/api/isp/usernetz-vrfs`, `/api/isp/vxlans…`, `/api/isp/reverse-proxy`, `/api/isp/redirects`, `/api/isp/dns-info` |
| VPN | VPN-Konten (WireGuard, je Gerät eines); der Schlüssel entsteht auf dem Gerät, QR und Datei zum Import in die WireGuard-App | `/api/isp/vpn-accounts?nur=meine`, `…/options`, `POST` mit `public_key` |
| Mail | Meine Mailboxen: ansehen, beantragen (gewöhnliche Adresse sofort, Funktionsadressen und ab der vierten nach Prüfung durch die Technik), Anfangspasswort einmal, neues Passwort, offenen Antrag zurücknehmen; Link zur Spam-Quarantäne; für Fortgeschrittene Mail-Relays (eigene Domain, MX prüfen) | `/api/isp/mailbox-requests?nur=meine`, `/api/isp/mail-relays` |

Auf geteilten Telefonen gelten dieselben Bereiche und Rechte wie am eigenen Gerät; nur „Abmelden“ fehlt (das macht Rosenweg Gerät).

### Störung melden

Der Knopf öffnet Rosenweg Reparatur (`https://pwa.rosenweg4303.ch/reparatur/?kategorie=netzwerk&text=…`,
auf Android/iOS die App, sonst die Web-Seite) mit Anschluss, Zustand und der letzten Messung im
Text. Läuft im Haus gerade eine Wartung, fragt die App vorher, ob wirklich gemeldet werden soll.

### VPN-Schlüssel

`lib/wireguard.dart` erzeugt das Schlüsselpaar (X25519, RFC 7748, getestet gegen die Vektoren
des RFC). An die API geht nur `public_key`. Die Antwort enthält die Vorlage mit
`%PRIVATKEY%`; die App setzt den eigenen Schlüssel ein und legt die fertige Konfiguration im
Schlüsselbund des Geräts ab (`lib/dienste.dart`). Auf Android sind Bildschirmfotos und
die App-Vorschau gesperrt, solange QR oder Passwort zu sehen sind (`MainActivity.kt`,
`FLAG_SECURE`). VPN-Konten, die auf einem anderen Gerät angelegt wurden, zeigen hier keinen
Schlüssel.

### Speedtest

LibreSpeed-Server im Haus, Adresse beim Bauen mit `--dart-define=RW_SPEEDTEST=https://…/backend/`
(Vorgabe `https://speedtest.rosenweg4303.ch/backend/`, Dateien `empty.php` und `garbage.php`).
**Den Server gibt es noch nicht.** Ohne ihn meldet die App „Der Speedtest-Server im Haus ist gerade
nicht erreichbar“; der Rest läuft. Das Ergebnis trägt „WLAN“ oder „Kabel“; für das Internet
verweist die App auf den Init7-Speedtest.

## Web-Version

Dieselbe App läuft seit 0.35.0 auch im Browser (Flutter-Web, `web/`): `https://isp.rosenweg4303.ch/app/isp/`,
vorerst **parallel** zu den bisherigen Seiten (`isp*.html`), die unverändert der Rückweg bleiben
(Entscheid Stefan 24.12.2026; umgeschaltet wird erst nach seiner Prüfung). Weg und Anmeldung wie bei
allen Rosenweg-Apps: `rosenweg-basis` `docs/web.md` – keine eigene Anmeldung, es gilt die Sitzung der
Website; ausgerollt wird von Hand mit `scripts/rw-web-ausrollen.sh --app isp` (Website-Repo).

Was im Browser anders ist:

| Thema | Im Browser |
|---|---|
| Ohne Anmeldung | Lage der Dienste und bekannte Wartungen (öffentliche Routen `status-summary`, `maintenance/public`), «Anmelden», «Vorführung ansehen» |
| VPN-Schlüssel | entsteht im Browser, wird **nirgends gespeichert** (`EinmalVpnSpeicher`): QR-Code und Datei gibt es genau einmal gleich nach dem Anlegen, beim Verlassen fragt die Seite nach. Schlüssel vom Server (Rückfall) bleibt abrufbar wie bisher |
| Bildschirmfotos | kein Schutz möglich (kann keine Web-Seite); WLAN-Passwörter bleiben hinter «Zeigen» |
| Meldungen | kein Push, keine Abfrage im Hintergrund; bei offener Seite lädt die Übersicht jede Minute neu |
| Speedtest | anderer Hostname: die App fragt mit `cors=true`, LibreSpeed erlaubt dann das Lesen (`Access-Control-Allow-Origin`); keine Änderung am Server nötig |
| Interne Adressen | Links auf `100.64.…` (Proxmox, UniFi) gehen nur im Haus oder per VPN; steht dabei |
| Vorführung | auf der Seite ohne Anmeldung, mit Wahl der Person (Bewohnerin, Technik, Präsident, ohne Wohnung); nur erfundene Daten |

Lokal ansehen (Vorführdaten, ohne Server): `flutter run -d chrome --dart-define=RW_ATTRAPPE=1`.
Bauen wie die CI: `flutter build web --release --base-href /app/isp/`.

## Bedienung

Siehe [docs/anleitung.md](docs/anleitung.md).

## Entwickeln

```sh
# rosenweg-basis daneben auschecken, dann lokal gegen sie bauen:
printf 'dependency_overrides:\n  rosenweg_basis:\n    path: ../rosenweg-basis\n' > pubspec_overrides.yaml
flutter pub get
flutter run -d macos                       # oder linux, windows, ein Handy
flutter run -d macos --dart-define=RW_ATTRAPPE=1   # ohne Server, mit Vorführdaten (lib/attrappe.dart)
flutter analyze && flutter test
RW_FOTO=$HOME/Downloads flutter test test/bildschirmfoto_test.dart   # Bildschirmfotos
```

Vor dem Commit `pubspec_overrides.yaml` entfernen und `flutter pub get` laufen lassen –
`pubspec.lock` darf nicht auf `../rosenweg-basis` zeigen (die CI bricht sonst ab).

| Ordner | Inhalt |
|---|---|
| `lib/app.dart` | `RosenwegApp`: Kennung `ch.rosenweg4303.internet`, Name, Logo |
| `lib/seiten/` | die Seiten der App (`RosenwegGeruest`: Handy unten, Desktop links) |
| `lib/daten.dart` | Datenklassen und `InternetApi` (nur „meine“) |
| `lib/wireguard.dart` | Schlüsselpaar auf dem Gerät (X25519), Konfiguration |
| `lib/speedtest.dart`, `lib/stoerung.dart` | Messung (LibreSpeed), Link zu Rosenweg Reparatur |
| `lib/attrappe.dart` | Vorführdaten statt der API (Tests, Bildschirmfotos, «Vorführung ansehen» in der Fassung aus Google Play) |
| `docs/play/` | Google Play: Store-Eintrag, Datenschutzangaben, Berechtigungen (Entwürfe; die Konsole bedient Stefan, aus dem Repo wird nichts hochgeladen) |
| `assets/logo/` | Logo aus dem Baukasten der Basis: `sh assets/logo/erzeugen.sh ../rosenweg-basis` |
| `linux/paket/` | Debian-Paket (`bauen.sh`, im Bau-Container `im-container.sh`), `paket.conf` = Vorlage für os-stationen |
| `macos/installer/` | DMG (`bauen.sh`) |
| `windows/installer/` | Inno-Setup-Installer |
| `.github/workflows/` | `app.yml` (Bau, Release) und `apps.yml` (an /apps) – die Arbeit macht rosenweg-basis |

## Veröffentlichen

1. Version in `pubspec.yaml` erhöhen (`version: x.y.z+n`, Baunummer immer mit).
2. Pull Request, CI grün (Linux und Android), Merge auf main.
3. Die CI baut alle fünf Plattformen, legt das Release `vx.y.z` an und schickt
   APK, `.deb`, DMG und Installer an `/apps`. Ohne neue Version passiert nach dem
   Merge nur die CI.
4. Stationen: `linux/paket/paket.conf` in os-stationen (`pakete/rosenweg-internet/`)
   mit Version und Prüfsumme nachführen.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE). Logo-Zeichen: siehe rosenweg-basis
`werkzeug/logo/zeichen/LIZENZEN.md`.
