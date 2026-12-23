// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'abfrage.dart';
import 'app.dart';
import 'attrappe.dart';
import 'seiten/haupt.dart';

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
void main() => rosenwegStarten(
      appAngaben,
      (sitzung) => Haupt(
        sitzung: sitzung,
        dienste: attrappe ? attrappeDienste() : null,
        hintergrund: attrappe ? null : () => HintergrundAbfrage.anmelden(appAngaben, hintergrund),
      ),
      // Vorfuehrung ohne Konto (rosenweg_basis docs/vorfuehrung.md): in der Fassung aus
      // Google Play zeigt die Startseite «Anmelden» und «Vorführung ansehen»; mit
      // RW_ATTRAPPE=1 startet gleich die Vorfuehrung. Erfundene Daten, nichts wird
      // gesendet, keine Abfrage im Hintergrund, kein Push.
      vorfuehrung: RosenwegVorfuehrung(
        transport: Attrappe.new,
        inhalt: (sitzung) => Haupt(sitzung: sitzung, dienste: attrappeDienste()),
        text: 'Beispiel-Anschluss mit erfundenen Daten',
      ),
      push: attrappe ? null : RosenwegPush(beiNachricht: (_) => neueDaten.value++),
    );
