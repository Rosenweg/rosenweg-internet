// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Angaben der App fuer rosenweg_basis.
///
/// kennung = applicationId (Android) = Bundle-ID (iOS/macOS) = GTK-ID (Linux)
/// = Schema des Ruecksprungs (ch.rosenweg4303.internet:/anmeldung, in Authentik
/// bei rosenweg-apps eintragen) = Paket im App-Katalog (/apps, Updater).
const appAngaben = RosenwegApp(
  kennung: 'ch.rosenweg4303.internet',
  name: 'Rosenweg ISP',
  ordner: 'rosenweg-internet',
  beschreibung: 'Anschluss, Störungen im Haus, WLAN, VPN, Speedtest und Mailboxen im Rosenweg-Netz.',
  quelle: 'https://github.com/Rosenweg/rosenweg-isp',
  logo: AssetImage('assets/logo/rosenweg-internet-512.png'),
  // Farbe des Anmeldeschirms wie der Logo-Grund (assets/logo/erzeugen.sh GRUPPE);
  // neue-app.sh setzt sie aus werkzeug/logo/flutter-apps.txt
  gruppe: RosenwegGruppe.bewohner,
);

/// --dart-define=RW_ATTRAPPE=1: ohne Anmeldung und ohne Server, mit
/// erfundenen Vorfuehrdaten (Entwicklung, Bildschirmfotos, Tests).
const attrappe = bool.fromEnvironment('RW_ATTRAPPE');

/// Zaehlt Push-Meldungen bei offener App (main.dart, `RosenwegPush.beiNachricht`):
/// die Uebersicht laedt dann neu.
final neueDaten = ValueNotifier<int>(0);
