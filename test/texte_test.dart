// SPDX-License-Identifier: GPL-3.0-or-later
//
// Wortliste (Welle B): Zustaende, Fehler-Saetze, ruhige Erklaerung.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/modus.dart';
import 'package:rosenweg_internet/texte.dart';

void main() {
  test('Zustaende: Rohwerte der API werden deutsch und ueberall gleich', () {
    expect(Stand.von('pending'), 'Wartet auf die Technik');
    expect(Stand.von('approved'), 'Bewilligt – wird eingerichtet');
    expect(Stand.von('deployed'), 'Läuft');
    expect(Stand.von('aktiv'), 'Läuft');
    expect(Stand.von('rejected'), 'Abgelehnt');
    expect(Stand.von('pending', kurz: true), 'wartet');
    expect(Stand.von('etwas_neues'), 'etwas_neues'); // Unbekanntes verschwindet nicht
    expect(Stand.von(null), '');
  });

  test('mitFach: Alltagswort zuerst; das Fachwort dahinter nur in der Experten-Ansicht', () {
    addTearDown(() => experte.value = false);
    expect(experte.value, isFalse, reason: 'Vorgabe ist «Einfach»');
    expect(mitFach(Wort.netzeVerbindenKurz, Wort.netzeVerbindenFach), 'Netze verbinden');
    expect(mitFachImmer(Wort.netzeVerbindenKurz, Wort.netzeVerbindenFach), 'Netze verbinden (VXLAN)');
    experte.value = true;
    expect(mitFach(Wort.netzeVerbindenKurz, Wort.netzeVerbindenFach), 'Netze verbinden (VXLAN)');
  });

  group('fehlerSatz', () {
    test('Satz des Servers bleibt, wie er ist', () {
      final f = fehlerSatz(ApiFehler(409, 'Dieses Passwort ist schon vergeben – bitte ein anderes wählen.'));
      expect(f.satz, 'Dieses Passwort ist schon vergeben – bitte ein anderes wählen.');
      expect(f.einzelheiten, isNull);
    });

    test('Serverfehler: Satz mit Rat, Rohtext unter Einzelheiten', () {
      final f = fehlerSatz(ApiFehler(500, 'relation "x" does not exist'), was: 'Das Netz liess sich nicht beantragen');
      expect(f.satz, startsWith('Das Netz liess sich nicht beantragen. Der Server hat gerade ein Problem.'));
      expect(f.satz, isNot(contains('relation')));
      expect(f.einzelheiten, contains('relation "x" does not exist'));
      expect(f.einzelheiten, contains('500'));
    });

    test('Technischer Text bei 400 wird uebersetzt', () {
      for (final roh in ['invalid input', '{"code":17}', 'zweck erforderlich', 'Unexpected token']) {
        final f = fehlerSatz(ApiFehler(400, roh));
        expect(f.satz, contains('nicht angenommen'), reason: roh);
        expect(f.einzelheiten, contains(roh), reason: roh);
      }
    });

    test('Keine Berechtigung: sagt, was zu tun ist', () {
      final f = fehlerSatz(KeineBerechtigung('forbidden'));
      expect(f.satz, contains('Berechtigung'));
      expect(f.satz, contains('Technik'));
    });

    test('Netz weg: Satz der Basis, kein roher Text', () {
      final f = fehlerSatz(const SocketException('Connection refused'));
      expect(f.satz, isNot(contains('SocketException')));
      expect(f.satz, isNotEmpty);
    });
  });

  testWidgets('Erklaerung ist ruhig: weder Grund- noch Fehlerfarbe', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.red)),
      home: const Scaffold(body: Erklaerung('Das ist nur eine Erklärung.')),
    ));
    final f = Theme.of(t.element(find.byType(Erklaerung))).colorScheme;
    final symbol = t.widget<Icon>(find.byIcon(Icons.info_outline));
    expect(symbol.color, f.onSurfaceVariant);
    expect(symbol.color, isNot(f.primary));
    expect(symbol.color, isNot(f.error));
    expect(find.text('Das ist nur eine Erklärung.'), findsOneWidget);
  });

  testWidgets('zeigeFehler: Satz unten, Rohtext hinter «Einzelheiten»', (t) async {
    late BuildContext c;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (x) {
      c = x;
      return const SizedBox();
    }))));
    zeigeFehler(c, ApiFehler(502, 'Bad Gateway'));
    await t.pump();
    await t.pump(const Duration(seconds: 1)); // Meldung ist eingefahren
    expect(find.textContaining('Der Server hat gerade ein Problem'), findsOneWidget);
    expect(find.textContaining('Bad Gateway'), findsNothing);
    await t.tap(find.text('Einzelheiten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Bad Gateway'), findsOneWidget);
  });
}
