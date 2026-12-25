// SPDX-License-Identifier: GPL-3.0-or-later
//
// Listen der Technik (Welle D2): Anschlüsse, feste Adressen und eigene Netze – Suche und Filter,
// am Desktop die Tabelle, die Zeile öffnet die bisherige Karte mit allen Knöpfen.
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

  Finder tabelle(String name) => find.byKey(Key('tk-liste-$name-tabelle'));
  Finder detail(String name) => find.byKey(Key('tk-liste-$name-detail'));
  Finder zeile(String name, String text) => find.descendant(of: tabelle(name), matching: find.text(text));
  Finder suchfeld(String name) => find.descendant(of: find.byKey(Key('tk-liste-$name-filter')), matching: find.byType(TextField));
  Finder chip(String name, String titel) => find.descendant(of: find.byKey(Key('tk-liste-$name-filter')), matching: find.textContaining(titel));

  Future<void> suchen(WidgetTester t, String name, String text) async {
    await t.enterText(suchfeld(name), text);
    await t.pumpAndSettle();
  }

  group('Anschlüsse', () {
    Finder karte(int id) => find.byKey(ValueKey('anschluss-$id'));

    testWidgets('breit: Tabelle da, die Zeile öffnet die Karte mit den Knöpfen', (t) async {
      await zeigen(t, const Size(2000, 3000), 'anschluesse');
      expect(tabelle('anschluss'), findsOneWidget);
      expect(karte(1), findsNothing, reason: 'erst nach dem Antippen der Zeile');
      for (final kopf in ['Nr.', 'Wohnung', 'STWEG', 'Switch/Port', 'VLAN', 'Am Port', 'Stand']) {
        expect(zeile('anschluss', kopf), findsOneWidget, reason: kopf);
      }
      // Stand in Stefans Worten, der Zustand am Port als Marke
      // zweimal der Stand von Hand, einmal «aktiv» am Port – dieselben Wörter wie in der Karte
      expect(zeile('anschluss', 'aktiv'), findsNWidgets(3));
      expect(zeile('anschluss', 'geplant'), findsOneWidget);
      expect(zeile('anschluss', 'falsche MAC'), findsOneWidget);
      await t.tap(zeile('anschluss', 'RW9-3.OG'));
      await t.pumpAndSettle();
      expect(find.descendant(of: detail('anschluss'), matching: karte(1)), findsOneWidget);
      expect(find.descendant(of: karte(1), matching: find.text('Löschen')), findsOneWidget);
      // derselbe Dialog wie aus der Karte am Handy
      await t.tap(find.descendant(of: karte(1), matching: find.text('Bearbeiten')));
      await t.pumpAndSettle();
      expect(find.text('Anschluss bearbeiten'), findsOneWidget);
      await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Abbrechen')));
      await t.pumpAndSettle();
      await t.tap(find.text('Schliessen'));
      await t.pumpAndSettle();
      expect(detail('anschluss'), findsNothing);
    });

    testWidgets('Fenster 1280: Suche und Filter schränken ein, Spalten sortieren', (t) async {
      await zeigen(t, const Size(1280, 3000), 'anschluesse');
      expect(tabelle('anschluss'), findsOneWidget);
      await suchen(t, 'anschluss', 'hobbyraum rw9');
      expect(zeile('anschluss', 'Hobbyraum 9-U2'), findsOneWidget);
      expect(zeile('anschluss', 'RW9-3.OG'), findsNothing);
      expect(find.text('1 von 3'), findsOneWidget);
      // Switch, VLAN und die MAC am Port sind auch zu finden
      await suchen(t, 'anschluss', 'sw-haus13');
      expect(zeile('anschluss', 'Gemeinschaftsraum 13'), findsOneWidget);
      expect(find.text('1 von 3'), findsOneWidget);
      await suchen(t, 'anschluss', '94:2a:6f');
      expect(zeile('anschluss', 'RW9-3.OG'), findsOneWidget);
      expect(find.text('1 von 3'), findsOneWidget);
      await suchen(t, 'anschluss', '');
      await t.tap(chip('anschluss', 'Auffällig'));
      await t.pumpAndSettle();
      expect(zeile('anschluss', 'Gemeinschaftsraum 13'), findsOneWidget);
      expect(zeile('anschluss', 'RW9-3.OG'), findsNothing);
      await t.tap(chip('anschluss', 'Auffällig'));
      await t.pumpAndSettle();
      await t.tap(chip('anschluss', 'Geplant'));
      await t.pumpAndSettle();
      expect(zeile('anschluss', 'Hobbyraum 9-U2'), findsOneWidget);
      expect(zeile('anschluss', 'Gemeinschaftsraum 13'), findsNothing);
      await t.tap(chip('anschluss', 'Geplant'));
      await t.pumpAndSettle();
      // nach Nummer: 1, 6, 9 – und umgekehrt
      double y(String text) => t.getTopLeft(zeile('anschluss', text)).dy;
      await t.tap(find.byKey(const Key('tk-spalte-nr')));
      await t.pumpAndSettle();
      expect(y('RW9-3.OG') < y('Gemeinschaftsraum 13') && y('Gemeinschaftsraum 13') < y('Hobbyraum 9-U2'), isTrue);
      await t.tap(find.byKey(const Key('tk-spalte-nr')));
      await t.pumpAndSettle();
      expect(y('Hobbyraum 9-U2') < y('RW9-3.OG'), isTrue);
    });

    testWidgets('Handy: Karten wie bisher, mit Suche darüber', (t) async {
      await zeigen(t, const Size(412, 3000), 'anschluesse');
      expect(tabelle('anschluss'), findsNothing);
      expect(karte(1), findsOneWidget);
      expect(karte(9), findsOneWidget);
      await suchen(t, 'anschluss', 'beamer');
      expect(karte(6), findsOneWidget);
      expect(karte(1), findsNothing);
    });
  });

  group('Feste Adressen', () {
    Finder karte(int id) => find.byKey(ValueKey('fixip-$id'));

    testWidgets('breit: Tabelle da, die Zeile öffnet die Karte mit dem Knopf', (t) async {
      await zeigen(t, const Size(2000, 3000), 'ips');
      expect(tabelle('fixip'), findsOneWidget);
      expect(karte(6), findsNothing);
      for (final kopf in ['Nr.', 'Adresse', 'Typ', 'Zugeordnet', 'Hostname', 'Zweck']) {
        expect(zeile('fixip', kopf), findsOneWidget, reason: kopf);
      }
      await t.tap(zeile('fixip', '203.0.113.9'));
      await t.pumpAndSettle();
      expect(find.descendant(of: detail('fixip'), matching: karte(6)), findsOneWidget);
      await t.tap(find.descendant(of: karte(6), matching: find.text('Löschen')));
      await t.pumpAndSettle();
      expect(find.text('Feste Adresse löschen?'), findsOneWidget);
    });

    testWidgets('Fenster 1280: Suche und Filter schränken ein; Adressen sortieren nach Zahlen', (t) async {
      final a = await zeigen(t, const Size(1280, 3000), 'ips');
      // eine dritte Adresse, die als Text vor 100.64.2.50 stuende
      a.tk.fixIps.add({'id': 7, 'ip_address': '100.64.2.9', 'ip_typ': 'lan', 'wohnung_id': null, 'wohnung_bezeichnung': null, 'stweg': null, 'service_name': 'traefik', 'hostname': null, 'zweck': null});
      await tkOeffnen(t, 'anschluesse');
      await tkOeffnen(t, 'ips');
      expect(tabelle('fixip'), findsOneWidget);
      double y(String text) => t.getTopLeft(zeile('fixip', text)).dy;
      await t.tap(find.byKey(const Key('tk-spalte-ip')));
      await t.pumpAndSettle();
      expect(y('100.64.2.9') < y('100.64.2.50') && y('100.64.2.50') < y('203.0.113.9'), isTrue);
      await suchen(t, 'fixip', 'pmg mailfilter');
      expect(zeile('fixip', '100.64.2.50'), findsOneWidget);
      expect(zeile('fixip', '203.0.113.9'), findsNothing);
      expect(find.text('1 von 3'), findsOneWidget);
      await suchen(t, 'fixip', '');
      await t.tap(chip('fixip', 'Wohnungen'));
      await t.pumpAndSettle();
      expect(zeile('fixip', '203.0.113.9'), findsOneWidget);
      expect(zeile('fixip', '100.64.2.50'), findsNothing);
      await t.tap(chip('fixip', 'Wohnungen'));
      await t.pumpAndSettle();
      await t.tap(chip('fixip', 'Dienste'));
      await t.pumpAndSettle();
      expect(zeile('fixip', '100.64.2.50'), findsOneWidget);
      expect(zeile('fixip', '203.0.113.9'), findsNothing);
    });

    testWidgets('Handy: Karten wie bisher, mit Suche darüber', (t) async {
      await zeigen(t, const Size(412, 3000), 'ips');
      expect(tabelle('fixip'), findsNothing);
      expect(karte(5), findsOneWidget);
      expect(karte(6), findsOneWidget);
      await suchen(t, 'fixip', 'rw9');
      expect(karte(6), findsOneWidget);
      expect(karte(5), findsNothing);
    });
  });

  group('Eigene Netze', () {
    Finder karte(int id) => find.byKey(ValueKey('netz-$id'));

    testWidgets('breit: Tabelle da, die Zeile öffnet die Karte mit den Knöpfen', (t) async {
      await zeigen(t, const Size(2000, 3000), 'vlan');
      expect(tabelle('netz'), findsOneWidget);
      expect(karte(13), findsNothing);
      for (final kopf in ['Nr.', 'Name', 'Von', 'Wohnung', 'VLAN-ID', 'Subnet', 'Stand']) {
        expect(zeile('netz', kopf), findsOneWidget, reason: kopf);
      }
      // der Stand in Stefans Worten, keine englischen Zustände
      for (final wort in ['wartet', 'bewilligt', 'läuft', 'abgelehnt']) {
        expect(zeile('netz', wort), findsOneWidget, reason: wort);
      }
      for (final roh in ['pending', 'approved', 'deployed', 'rejected']) {
        expect(find.text(roh), findsNothing, reason: roh);
      }
      await t.tap(zeile('netz', 'labor'));
      await t.pumpAndSettle();
      expect(find.descendant(of: detail('netz'), matching: karte(13)), findsOneWidget);
      expect(find.descendant(of: karte(13), matching: find.text('Bewilligen')), findsOneWidget);
      expect(find.descendant(of: karte(13), matching: find.text('Mitnutzer')), findsOneWidget);
      // dieselbe Rueckfrage wie in der Karte am Handy
      await t.tap(find.descendant(of: karte(13), matching: find.text('Ablehnen')));
      await t.pumpAndSettle();
      expect(find.text('Eigenes Netz #13 ablehnen?'), findsOneWidget);
      await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Abbrechen')));
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: detail('netz'), matching: find.text('Schliessen')));
      await t.pumpAndSettle();
      expect(detail('netz'), findsNothing);
      expect(tabelle('netz'), findsOneWidget);
    });

    testWidgets('Fenster 1280: Suche und Filter schränken ein', (t) async {
      await zeigen(t, const Size(1280, 3000), 'vlan');
      expect(tabelle('netz'), findsOneWidget);
      await suchen(t, 'netz', 'werkbank nora');
      expect(zeile('netz', 'werkbank'), findsOneWidget);
      expect(zeile('netz', 'labor'), findsNothing);
      expect(find.text('1 von 4'), findsOneWidget);
      // VLAN, Subnet und der Stand als Wort sind auch zu finden
      await suchen(t, 'netz', '10.99.12');
      expect(zeile('netz', 'büro'), findsOneWidget);
      expect(find.text('1 von 4'), findsOneWidget);
      await suchen(t, 'netz', 'wartet auf die technik');
      expect(zeile('netz', 'labor'), findsOneWidget);
      expect(find.text('1 von 4'), findsOneWidget);
      await suchen(t, 'netz', '');
      await t.tap(chip('netz', 'Braucht die Technik'));
      await t.pumpAndSettle();
      expect(zeile('netz', 'labor'), findsOneWidget);
      expect(zeile('netz', 'werkbank'), findsOneWidget, reason: 'bewilligt, aber noch nicht eingerichtet');
      expect(zeile('netz', 'büro'), findsNothing);
      await t.tap(chip('netz', 'Braucht die Technik'));
      await t.pumpAndSettle();
      await t.tap(chip('netz', 'Abgelehnt'));
      await t.pumpAndSettle();
      expect(zeile('netz', 'unbenannt'), findsOneWidget);
      expect(zeile('netz', 'labor'), findsNothing);
    });

    // 690 statt 412: in der Testschrift (Ahem) laufen bei 412 px zwei bestehende Zeilen ueber
    // (Karte «Anzeigen (wird protokolliert)», Kopf der Verbindungen) – beides nicht Teil der Liste.
    testWidgets('schmal: Karten wie bisher, mit Suche darüber', (t) async {
      await zeigen(t, const Size(690, 3000), 'vlan');
      expect(tabelle('netz'), findsNothing);
      expect(karte(13), findsOneWidget);
      expect(karte(12), findsOneWidget);
      await suchen(t, 'netz', 'büro');
      expect(karte(12), findsOneWidget);
      expect(karte(13), findsNothing);
    });
  });
}
