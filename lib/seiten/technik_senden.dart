// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten_technik_ports.dart' show tkFehlerText;
import '../texte.dart';

/// Oeffnet einen eigenen Dialog der Technik so, dass er die Rechte der Seite sieht – Dialoge haengen
/// sonst ueber dem Bereich, in dem der Rahmen sie bereitstellt ([tkSenden] braucht sie fuer die Rueckfrage).
Future<T?> tkDialog<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = false}) {
  final rechte = RechteBereich.vielleicht(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (c) => rechte == null ? builder(c) : RechteBereich(rechte: rechte, child: Builder(builder: builder)),
  );
}

/// Aktion aus einem eigenen Dialog der Technik an den Server schicken. Verlangt der Server dafuer eine
/// frische Anmeldung oder das Rosenweg-Konto (403 mit `reauth` bzw. `stufe`), fragt die App nach, laesst
/// bestaetigen und wiederholt die Aktion – wie bei [heikleAktion], nichts wird umgangen. Lehnt die Person
/// ab, bleibt der Satz des Servers als Fehler stehen. Die Bestaetigung per E-Mail (202) kommt
/// unveraendert als [BestaetigungPerEmail] heraus.
Future<T> tkSenden<T>(BuildContext context, Future<T> Function() aktion) async {
  final rechte = RechteBereich.vielleicht(context);
  if (rechte == null) return aktion();
  KeineBerechtigung? verlangt;
  final r = await mitBestaetigung<(T,)>(context, () async {
    try {
      return (await aktion(),);
    } on KeineBerechtigung catch (e) {
      verlangt = e;
      rethrow;
    }
  }, rechte: rechte);
  if (r != null) return r.$1;
  throw verlangt ?? StateError('Abgebrochen');
}

/// Fehler einer Technik-Aktion als Meldung unten: der Satz aus der Wortliste ([zeigeFehler]).
/// Ausnahme: Sagt der Server bei einem 5xx selbst, was nicht ging («UDM-Route nicht angelegt: Zeit
/// abgelaufen — nichts vergeben»), oder schickt er seine Liste `fehler` (Abgleich mit UDM und
/// Routern), bleibt dieser Text stehen – die Technik muss sehen, welches Geraet nicht mitgemacht hat.
/// [was]: was die Person tun wollte, als Satzanfang («Das liess sich nicht speichern»).
void tkZeigeFehler(BuildContext context, Object e, {String? was}) {
  final j = e is ApiFehler ? e.json : null;
  final liste = j is Map && j['error'] is! String && j['fehler'] is List && (j['fehler'] as List).isNotEmpty;
  final eigenerSatz = e is ApiFehler && e.status >= 500 && j is Map && j['error'] is String && (j['error'] as String).trim().isNotEmpty;
  if (liste || eigenerSatz) {
    final text = tkFehlerText(e);
    zeigeMeldung(context, was == null ? text : '$was: $text', fehler: true);
    return;
  }
  zeigeFehler(context, e, was: was);
}
