// SPDX-License-Identifier: GPL-3.0-or-later
/// Abfrage fuer Benachrichtigungen: Wartungen und Stoerungen, die das eigene
/// Haus betreffen (GET /api/isp/stoerungen/meine).
///
/// Android: sofort nach einer Push-Meldung des Servers (FCM, sonst eigene
/// Verbindung; main.dart, `art: stoerung`) und etwa alle 15 Minuten im
/// Hintergrund; iOS wann iOS will; am Computer solange die App laeuft.
///
/// Nur von Hand angelegte Eintraege (Entscheid Stefan 22.12.2026):
/// automatische Geraete-Meldungen ([Wartung.automatisch]) stehen in der
/// Uebersicht, benachrichtigen aber nicht.
library;

import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

/// Schluessel der gemerkten Liste ([Neuigkeiten]).
const wartungenSchluessel = 'wartungen';

/// Android-Kanal der Benachrichtigungen.
const stoerungKanal = 'stoerungen';

/// Benachrichtigungs-Nummer je Eintrag (gleiche Nummer ersetzt die fruehere).
int benachrichtigungFuer(int id) => Benachrichtigung.idFuer('wartung-$id');

String _wann(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}. ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Aendert sich, wenn sich fuer Bewohner etwas aendert (beginnt, verschoben,
/// umbenannt) – dann kommt die Benachrichtigung nochmals.
String wartungStand(Wartung w) =>
    '${w.laeuft ? 'laeuft' : 'geplant'}|${w.von?.toUtc().toIso8601String() ?? ''}|${w.bis?.toUtc().toIso8601String() ?? ''}|${w.titel}';

/// "Läuft jetzt: Switch-Tausch im Keller" / "Geplant: …".
String wartungTitel(Wartung w) => '${w.laeuft ? 'Läuft jetzt' : 'Geplant'}: ${w.titel}';

/// "voraussichtlich bis 22.12. 18:00 · Der Anschluss ist kurz unterbrochen."
String wartungText(Wartung w) {
  final von = w.von, bis = w.bis;
  final zeit = w.laeuft ? (bis == null ? null : 'voraussichtlich bis ${_wann(bis)}') : (von == null ? null : 'ab ${_wann(von)}${bis == null ? '' : ' bis ${_wann(bis)}'}');
  return [zeit, w.text].whereType<String>().join(' · ');
}

/// Die Abfrage im Hintergrund (main.dart).
Future<void> stoerungAbfrage(HintergrundKontext k) async =>
    wartungenMelden(k.speicher, await InternetApi(k.sitzung.api).wartungen());

/// Vergleicht [wartungen] mit dem gemerkten Stand in [speicher], benachrichtigt
/// bei Neuem oder Geaendertem und raeumt Erledigtes weg. Beim allerersten Lauf
/// merkt sie sich nur den Stand. Am Computer ruft die laufende App das nach dem
/// Laden der Uebersicht (dort gibt es keine Abfrage des Systems).
Future<void> wartungenMelden(AppSpeicher speicher, List<Wartung> wartungen) async {
  final liste = [for (final w in wartungen) if (!w.automatisch) w];
  final vorher = await speicher.lesen('neuigkeiten:$wartungenSchluessel');
  final bekannt = vorher is Map ? vorher.keys.map((x) => '$x').toSet() : const <String>{};
  final neu = await Neuigkeiten(speicher, wartungenSchluessel).vergleichen({for (final w in liste) '${w.id}': wartungStand(w)});
  for (final w in liste) {
    if (!neu.contains('${w.id}')) continue;
    await Benachrichtigung.zeigen(id: benachrichtigungFuer(w.id), titel: wartungTitel(w), text: wartungText(w), kanal: stoerungKanal);
  }
  final jetzt = {for (final w in liste) '${w.id}'};
  for (final id in bekannt.difference(jetzt)) {
    final n = int.tryParse(id);
    if (n != null) await Benachrichtigung.entfernen(benachrichtigungFuer(n));
  }
}
