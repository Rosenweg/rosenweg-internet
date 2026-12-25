// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' show Widget;
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import 'abfrage.dart';
import 'app.dart';
import 'attrappe.dart';
import 'dienste.dart';
import 'seiten/haupt.dart';
import 'seiten/oeffentlich.dart';

/// Abfrage im Hintergrund (Android WorkManager, iOS BGAppRefreshTask): eigener
/// Isolate, meldet still mit der bestehenden Anmeldung an. Meldet Wartungen
/// und Stoerungen im eigenen Haus.
@pragma('vm:entry-point')
void hintergrund() => HintergrundAbfrage.ausfuehren(appAngaben, stoerungAbfrage);

/// rosenwegStarten (rosenweg_basis): Logdatei, Fehlerfang, Anmeldung
/// (Anmeldeschirm mit Karte, QR, Konto; an Stationen still per Kerberos;
/// auf geteilten Telefonen ueber Rosenweg Geraet) und der Updater
/// (aus auf Rosenweg-Stationen, Android, iOS). Erst danach kommt [Haupt].
///
/// push: Meldungen ueber FCM, sonst eigene Verbindung (rosenweg_basis
/// docs/push.md). Der Server meldet jede von Hand angelegte Wartung oder
/// Stoerung (`art: stoerung`); die Meldung stoesst [stoerungAbfrage] sofort an,
/// bei offener App laedt die Uebersicht neu ([neueDaten]). Ohne beides bleibt
/// die Abfrage alle 15 Minuten. In der Attrappe nie.
///
/// Die Abfrage meldet erst [Haupt] beim System an (nach der Anmeldung);
/// "Abmelden" meldet sie wieder ab.
///
/// Web-Version (isp.rosenweg4303.ch/app/isp/, rosenweg-basis docs/web.md; Entscheid Stefan 24.12.2026):
/// dieselbe App im Browser, parallel zu den bisherigen Seiten. Anders als auf den Geraeten:
///  - Anmeldung der Website (kein eigener Schirm). Ohne Anmeldung zeigt [OeffentlichSeite] die Lage,
///    «Anmelden» und die Vorfuehrung mit Wahl der Person.
///  - kein Push und keine Abfrage im Hintergrund (bei offener Seite laedt die Uebersicht jede Minute).
///  - der VPN-Schluessel wird nicht gespeichert ([EinmalVpnSpeicher], lib/dienste.dart).
///  - kein Schutz vor Bildschirmfotos (kann keine Web-Seite).
///  - der Speedtest fragt mit `cors=true` (lib/speedtest.dart).
const _web = kIsWeb;

/// Parallelbetrieb im Web: die bisherigen Seiten bleiben der Rueckweg (Startseite derselben Adresse).
void _bisherigeAnsicht() => unawaited(launchUrl(Uri.base.resolve('/'), webOnlyWindowName: '_self'));

/// Vorfuehrung ohne Konto (rosenweg_basis docs/vorfuehrung.md): in der Fassung aus
/// Google Play zeigt die Startseite «Anmelden» und «Vorführung ansehen»; mit
/// RW_ATTRAPPE=1 startet gleich die Vorfuehrung. Erfundene Daten, nichts wird
/// gesendet, keine Abfrage im Hintergrund, kein Push. Im Web steht sie auf der Seite ohne
/// Anmeldung, mit Wahl der Person (Bewohnerin, Technik, Praesident, ohne Wohnung).
final _vorfuehrung = RosenwegVorfuehrung(
  transport: Attrappe.vorfuehrung,
  inhalt: (sitzung) => Haupt(sitzung: sitzung, dienste: attrappeDienste(), personenWahl: _web, modusLesen: true),
  text: 'Beispiel-Anschluss mit erfundenen Daten',
);

Widget _haupt(RosenwegSitzung sitzung) => Haupt(
      sitzung: sitzung,
      modusLesen: true,
      dienste: attrappe ? attrappeDienste() : null,
      hintergrund: attrappe || _web ? null : () => HintergrundAbfrage.anmelden(appAngaben, hintergrund),
      personenWahl: attrappe && _web,
      bisherigeAnsicht: _web && !attrappe ? _bisherigeAnsicht : null,
    );

void main() => rosenwegStarten(
      appAngaben,
      _haupt,
      // Nur im Web: Teil ohne Anmeldung (wie die alte Startseite). Auf den Geraeten bleibt es beim Anmeldeschirm.
      ohneAnmeldung: _web && !attrappe
          ? (sitzung) => OeffentlichSeite(
                sitzung: sitzung,
                api: RosenwegApi(OffenerTransport(basis: Uri.base.origin)),
                vorfuehrung: _vorfuehrung,
                inhalt: _haupt,
                bisherigeAnsicht: _bisherigeAnsicht,
              )
          : null,
      vorfuehrung: _vorfuehrung,
      push: attrappe || _web ? null : RosenwegPush(beiNachricht: (_) => neueDaten.value++),
    );
