// SPDX-License-Identifier: GPL-3.0-or-later
//
// Listen der Technik (Welle D2): Suche und Filter, am Desktop Tabelle mit der Karte daneben.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

import 'technik_hilfe.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, Size groesse, String seite) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    await t.tap(find.text('Technik').first);
    await t.pumpAndSettle();
    await tkOeffnen(t, seite);
    return a;
  }

  Finder karte(int id) => find.byKey(ValueKey('pf-$id'));
  final tabelle = find.byKey(const Key('tk-liste-pf-tabelle'));
  final detail = find.byKey(const Key('tk-liste-pf-detail'));

  testWidgets('Desktop: Tabelle statt Karten; die Zeile öffnet die Karte mit den Knöpfen daneben', (t) async {
    await zeigen(t, const Size(2000, 3000), 'portfreigaben');
    expect(tabelle, findsOneWidget);
    expect(karte(91), findsNothing, reason: 'erst nach dem Antippen der Zeile');
    for (final kopf in ['Bezeichnung', 'Von', 'Wohnung', 'Ziel', 'Erreichbar', 'Stand']) {
      expect(find.descendant(of: tabelle, matching: find.text(kopf)), findsOneWidget, reason: kopf);
    }
    await t.tap(find.descendant(of: tabelle, matching: find.text('Kamera Keller')));
    await t.pumpAndSettle();
    expect(detail, findsOneWidget);
    expect(find.descendant(of: detail, matching: karte(91)), findsOneWidget);
    expect(find.descendant(of: karte(91), matching: find.text('Bewilligen')), findsOneWidget);
    // dieselbe Rueckfrage wie in der Karte am Handy
    await t.tap(find.descendant(of: karte(91), matching: find.text('Ablehnen')));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(detail, findsNothing);
  });

  testWidgets('Desktop: Suche und Filter schränken die Tabelle ein', (t) async {
    await zeigen(t, const Size(1600, 3000), 'portfreigaben');
    Finder zeile(String text) => find.descendant(of: tabelle, matching: find.text(text));
    expect(zeile('Kamera Keller'), findsOneWidget);
    expect(zeile('Drucker für Haus 13'), findsOneWidget);
    await t.enterText(find.descendant(of: find.byKey(const Key('tk-liste-pf-filter')), matching: find.byType(TextField)), 'drucker erika');
    await t.pumpAndSettle();
    expect(zeile('Drucker für Haus 13'), findsOneWidget);
    expect(zeile('Kamera Keller'), findsNothing);
    expect(find.text('1 von 3'), findsOneWidget);
    await t.enterText(find.descendant(of: find.byKey(const Key('tk-liste-pf-filter')), matching: find.byType(TextField)), 'gibtesnicht');
    await t.pumpAndSettle();
    expect(find.text('Nichts gefunden. Suche oder Filter ändern.'), findsOneWidget);
    await t.enterText(find.descendant(of: find.byKey(const Key('tk-liste-pf-filter')), matching: find.byType(TextField)), '');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Braucht die Technik'));
    await t.pumpAndSettle();
    expect(zeile('Kamera Keller'), findsOneWidget);
    expect(zeile('Webserver Büro'), findsOneWidget, reason: 'Einrichten gescheitert braucht die Technik auch');
    expect(zeile('Drucker für Haus 13'), findsNothing);
  });

  testWidgets('Fenster 1280: Tabelle da; die Karte steht an ihrer Stelle, «Zurück zur Liste»', (t) async {
    await zeigen(t, const Size(1280, 3000), 'portfreigaben');
    expect(tabelle, findsOneWidget);
    await t.tap(find.descendant(of: tabelle, matching: find.text('Kamera Keller')));
    await t.pumpAndSettle();
    expect(tabelle, findsNothing);
    expect(find.descendant(of: detail, matching: karte(91)), findsOneWidget);
    await t.tap(find.text('Zurück zur Liste'));
    await t.pumpAndSettle();
    expect(tabelle, findsOneWidget);
    // Sortieren: nach Bezeichnung auf- und absteigend
    double y(String text) => t.getTopLeft(find.descendant(of: tabelle, matching: find.text(text))).dy;
    await t.tap(find.byKey(const Key('tk-spalte-name')));
    await t.pumpAndSettle();
    expect(y('Drucker für Haus 13') < y('Kamera Keller') && y('Kamera Keller') < y('Webserver Büro'), isTrue);
    await t.tap(find.byKey(const Key('tk-spalte-name')));
    await t.pumpAndSettle();
    expect(y('Webserver Büro') < y('Kamera Keller'), isTrue);
  });

  testWidgets('Handy: Karten wie bisher, mit Suche darüber', (t) async {
    await zeigen(t, const Size(412, 3000), 'portfreigaben');
    expect(tabelle, findsNothing);
    expect(karte(91), findsOneWidget);
    expect(karte(90), findsOneWidget);
    await t.enterText(find.descendant(of: find.byKey(const Key('tk-liste-pf-filter')), matching: find.byType(TextField)), 'kamera');
    await t.pumpAndSettle();
    expect(karte(91), findsOneWidget);
    expect(karte(90), findsNothing);
  });
}
