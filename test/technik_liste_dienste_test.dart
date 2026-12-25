// SPDX-License-Identifier: GPL-3.0-or-later
//
// Listen der Technik (Welle D2) fuer die Dienste: VPN-Konten, eigene Mail-Domains, Mailboxen.
// Suche und Filter, am Desktop die Tabelle; die Zeile oeffnet die bisherige Karte mit den Knoepfen.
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
  Finder suchfeld(String name) => find.descendant(of: find.byKey(Key('tk-liste-$name-filter')), matching: find.byType(TextField));
  Finder filter(String name, String titel) => find.descendant(of: find.byKey(Key('tk-liste-$name-filter')), matching: find.textContaining(titel));
  Finder zeile(String name, String text) => find.descendant(of: tabelle(name), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> suchen(WidgetTester t, String name, String text) async {
    await t.ensureVisible(suchfeld(name));
    await t.enterText(suchfeld(name), text);
    await t.pumpAndSettle();
  }

  group('VPN-Konten', () {
    Finder karte(int id) => find.byKey(ValueKey('vpn-$id'));

    testWidgets('breit: Tabelle da, die Zeile öffnet die Karte mit den Knöpfen', (t) async {
      await zeigen(t, const Size(2000, 3000), 'vpn');
      expect(tabelle('vpn'), findsOneWidget);
      expect(karte(21), findsNothing, reason: 'erst nach dem Antippen der Zeile');
      for (final kopf in ['Nr.', 'Person', 'Bezeichnung', 'Heim-VLAN', 'IP', 'Zuletzt verbunden', 'Stand']) {
        expect(zeile('vpn', kopf), findsOneWidget, reason: kopf);
      }
      // Stand als deutsches Wort, nichts vom Schluessel in der Tabelle
      expect(zeile('vpn', 'gesperrt'), findsOneWidget);
      expect(zeile('vpn', 'aktiv'), findsNWidgets(2));
      expect(find.descendant(of: tabelle('vpn'), matching: find.textContaining('Schlüssel')), findsNothing);
      expect(find.descendant(of: tabelle('vpn'), matching: find.textContaining('PrivateKey')), findsNothing);

      await tippen(t, zeile('vpn', 'carla@example.org'));
      expect(find.descendant(of: detail('vpn'), matching: karte(23)), findsOneWidget);
      expect(find.descendant(of: karte(23), matching: find.text('Grund der Sperre: kein Wohnsitz mehr')), findsOneWidget);
      expect(find.descendant(of: karte(23), matching: find.text('Löschen')), findsOneWidget);
      expect(find.descendant(of: karte(23), matching: find.text('Sperren')), findsNothing, reason: 'ist schon gesperrt');
      // dieselbe Rueckfrage wie in der Karte am Handy
      await tippen(t, find.descendant(of: karte(23), matching: find.text('Löschen')));
      expect(find.byType(AlertDialog), findsOneWidget);
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
      await tippen(t, find.text('Schliessen'));
      expect(detail('vpn'), findsNothing);
    });

    testWidgets('Suche und Filter schränken ein; sortieren nach Person', (t) async {
      await zeigen(t, const Size(1600, 3000), 'vpn');
      expect(zeile('vpn', 'bruno@example.org'), findsOneWidget);
      await suchen(t, 'vpn', 'altes carla');
      expect(zeile('vpn', 'carla@example.org'), findsOneWidget);
      expect(zeile('vpn', 'bruno@example.org'), findsNothing);
      expect(find.text('1 von 3'), findsOneWidget);
      await suchen(t, 'vpn', 'PrivateKey');
      expect(find.text('Nichts gefunden. Suche oder Filter ändern.'), findsOneWidget);
      await suchen(t, 'vpn', '');
      await tippen(t, filter('vpn', 'Gesperrt'));
      expect(zeile('vpn', 'carla@example.org'), findsOneWidget);
      expect(zeile('vpn', 'bruno@example.org'), findsNothing);
      await tippen(t, filter('vpn', 'Gesperrt'));
      double y(String text) => t.getTopLeft(zeile('vpn', text)).dy;
      await tippen(t, find.byKey(const Key('tk-spalte-wer')));
      expect(y('anna@example.org') < y('bruno@example.org') && y('bruno@example.org') < y('carla@example.org'), isTrue);
      await tippen(t, find.byKey(const Key('tk-spalte-wer')));
      expect(y('carla@example.org') < y('anna@example.org'), isTrue);
    });

    testWidgets('Handy: Karten wie bisher, mit Suche darüber', (t) async {
      await zeigen(t, const Size(412, 4000), 'vpn');
      expect(tabelle('vpn'), findsNothing);
      expect(karte(21), findsOneWidget);
      expect(karte(23), findsOneWidget);
      await suchen(t, 'vpn', 'carla');
      expect(karte(23), findsOneWidget);
      expect(karte(21), findsNothing);
    });
  });

  group('Eigene Mail-Domains', () {
    Finder karte(int id) => find.byKey(ValueKey('relay-$id'));

    testWidgets('breit: Tabelle da, die Zeile öffnet die Karte mit den Knöpfen', (t) async {
      await zeigen(t, const Size(2000, 6000), 'mail');
      expect(tabelle('relay'), findsOneWidget);
      expect(karte(3), findsNothing, reason: 'erst nach dem Antippen der Zeile');
      for (final kopf in ['Nr.', 'Domain', 'Besitzer', 'Ziel', 'Versendet', 'Stand']) {
        expect(zeile('relay', kopf), findsOneWidget, reason: kopf);
      }
      expect(zeile('relay', 'läuft'), findsNWidgets(2));
      expect(zeile('relay', 'wartet'), findsOneWidget);
      expect(zeile('relay', 'MX wird geprüft'), findsOneWidget);
      // der Stand der Mailserver steht weiter darueber
      expect(find.byKey(const ValueKey('mail-pmg')), findsOneWidget);
      expect(find.byKey(const ValueKey('mail-mailcow')), findsOneWidget);

      await tippen(t, zeile('relay', 'verein.example'));
      expect(find.descendant(of: detail('relay'), matching: karte(3)), findsOneWidget);
      expect(find.descendant(of: karte(3), matching: find.text('Bearbeiten')), findsOneWidget);
      await tippen(t, find.descendant(of: karte(3), matching: find.text('Bewilligen')));
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Eigene Mail-Domain bewilligen?')), findsOneWidget);
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
      await tippen(t, find.descendant(of: detail('relay'), matching: find.text('Schliessen')));
      expect(detail('relay'), findsNothing);
      expect(tabelle('relay'), findsOneWidget);
    });

    testWidgets('Suche und Filter schränken ein', (t) async {
      await zeigen(t, const Size(1600, 6000), 'mail');
      await suchen(t, 'relay', 'verein anna');
      expect(zeile('relay', 'verein.example'), findsOneWidget);
      expect(zeile('relay', 'neu.example'), findsNothing);
      expect(find.text('1 von 4'), findsOneWidget);
      // die Liste der Mailboxen darunter bleibt, wie sie ist
      expect(zeile('mailbox', 'waschkueche@haus9.example'), findsOneWidget);
      await suchen(t, 'relay', '');
      await tippen(t, filter('relay', 'Braucht die Technik'));
      expect(zeile('relay', 'verein.example'), findsOneWidget);
      expect(zeile('relay', 'beispiel.example'), findsNothing);
      expect(zeile('relay', 'neu.example'), findsNothing);
    });
  });

  group('Mailboxen', () {
    Finder karte(int id) => find.byKey(ValueKey('mailbox-$id'));

    testWidgets('breit: Tabelle da, die Zeile öffnet die Karte mit den Knöpfen', (t) async {
      await zeigen(t, const Size(2000, 6000), 'mail');
      expect(tabelle('mailbox'), findsOneWidget);
      expect(karte(61), findsNothing, reason: 'erst nach dem Antippen der Zeile');
      for (final kopf in ['Nr.', 'Adresse', 'Person', 'Name', 'Platz', 'Stand']) {
        expect(zeile('mailbox', kopf), findsOneWidget, reason: kopf);
      }
      expect(zeile('mailbox', 'geteilte Mailbox'), findsOneWidget);
      expect(zeile('mailbox', 'wartet'), findsOneWidget);

      await tippen(t, zeile('mailbox', 'anna@beispiel.example'));
      expect(find.descendant(of: detail('mailbox'), matching: karte(61)), findsOneWidget);
      expect(find.descendant(of: karte(61), matching: find.text('Bewilligen')), findsOneWidget);
      await tippen(t, find.descendant(of: karte(61), matching: find.text('Ablehnen')));
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Mailbox-Antrag ablehnen?')), findsOneWidget);
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
      await tippen(t, find.descendant(of: detail('mailbox'), matching: find.text('Schliessen')));
      expect(detail('mailbox'), findsNothing);
    });

    testWidgets('Suche und Filter schränken ein; das Passwort steht weder in der Tabelle noch in der Suche', (t) async {
      await zeigen(t, const Size(1600, 6000), 'mail');
      expect(find.textContaining('Beispiel-Shared-1234'), findsNothing);
      await suchen(t, 'mailbox', 'waschk');
      expect(zeile('mailbox', 'waschkueche@haus9.example'), findsOneWidget);
      expect(zeile('mailbox', 'anna@beispiel.example'), findsNothing);
      expect(find.text('1 von 4'), findsOneWidget);
      await suchen(t, 'mailbox', 'Beispiel-Shared');
      expect(tabelle('mailbox'), findsNothing);
      expect(find.text('Nichts gefunden. Suche oder Filter ändern.'), findsOneWidget);
      await suchen(t, 'mailbox', '');
      await tippen(t, filter('mailbox', 'Braucht die Technik'));
      expect(zeile('mailbox', 'anna@beispiel.example'), findsOneWidget);
      expect(zeile('mailbox', 'carla@beispiel.example'), findsNothing);
      await tippen(t, filter('mailbox', 'Braucht die Technik'));
      await tippen(t, filter('mailbox', 'Geteilte Mailbox'));
      expect(zeile('mailbox', 'waschkueche@haus9.example'), findsOneWidget);
      expect(zeile('mailbox', 'anna@beispiel.example'), findsNothing);
      // das Passwort erscheint weiter erst auf Tipp in der Karte
      await tippen(t, zeile('mailbox', 'waschkueche@haus9.example'));
      expect(find.descendant(of: karte(62), matching: find.text('Anzeigen')), findsOneWidget);
      expect(find.textContaining('Beispiel-Shared-1234'), findsNothing);
    });

    testWidgets('Handy: beide Listen als Karten wie bisher, mit Suche darüber', (t) async {
      await zeigen(t, const Size(560, 9000), 'mail');
      expect(tabelle('relay'), findsNothing);
      expect(tabelle('mailbox'), findsNothing);
      expect(find.byKey(const ValueKey('relay-1')), findsOneWidget);
      expect(karte(61), findsOneWidget);
      expect(karte(64), findsOneWidget);
      await suchen(t, 'mailbox', 'info bruno');
      expect(karte(64), findsOneWidget);
      expect(karte(61), findsNothing);
      expect(find.byKey(const ValueKey('relay-1')), findsOneWidget, reason: 'die andere Liste sucht für sich');
    });
  });
}
