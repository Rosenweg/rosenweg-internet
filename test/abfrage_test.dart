// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/abfrage.dart';
import 'package:rosenweg_internet/daten.dart';

Wartung w(int id, {bool laeuft = false, bool automatisch = false, String titel = 'Switch-Tausch', DateTime? von, DateTime? bis, String? text}) =>
    Wartung(id: id, titel: titel, laeuft: laeuft, automatisch: automatisch, von: von, bis: bis, text: text);

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);
  setUp(() => Benachrichtigung.attrappe = []);

  test('API: automatisch aus dem Feld der API', () {
    expect(Wartung.aus({'id': 1, 'title': 'x', 'automatisch': true}).automatisch, isTrue);
    expect(Wartung.aus({'id': 1, 'title': 'x'}).automatisch, isFalse);
  });

  test('Titel und Text', () {
    final g = w(5, von: DateTime(2026, 12, 23, 8), bis: DateTime(2026, 12, 23, 9, 30), text: 'Kurz unterbrochen.');
    expect(wartungTitel(g), 'Geplant: Switch-Tausch');
    expect(wartungText(g), 'ab 23.12. 08:00 bis 23.12. 09:30 · Kurz unterbrochen.');
    final l = w(5, laeuft: true, bis: DateTime(2026, 12, 23, 9, 30));
    expect(wartungTitel(l), 'Läuft jetzt: Switch-Tausch');
    expect(wartungText(l), 'voraussichtlich bis 23.12. 09:30');
    expect(wartungText(w(5, laeuft: true)), '');
  });

  test('neu, nichts doppelt, beginnt = nochmals, vorbei raeumt weg; automatische nie', () async {
    final sp = AppSpeicher.imSpeicher();
    await wartungenMelden(sp, const []); // erster Lauf: nur merken
    await wartungenMelden(sp, [w(5), w(6, automatisch: true, titel: 'Geraet nicht erreichbar')]);
    expect(Benachrichtigung.attrappe!.single.titel, 'Geplant: Switch-Tausch');
    await wartungenMelden(sp, [w(5)]);
    expect(Benachrichtigung.attrappe!.length, 1);
    await wartungenMelden(sp, [w(5, laeuft: true)]);
    expect(Benachrichtigung.attrappe!.single.titel, 'Läuft jetzt: Switch-Tausch', reason: 'gleiche Nummer ersetzt');
    await wartungenMelden(sp, const []);
    expect(Benachrichtigung.attrappe, isEmpty);
  });
}
