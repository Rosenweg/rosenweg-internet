// SPDX-License-Identifier: GPL-3.0-or-later
//
// Navigation der Technik (Welle D1): Start «Aufgaben», fuenf Gruppen, Seitenleiste am Desktop,
// Menue am Handy, Zaehler mit «?» wenn die Abfrage scheitert.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, Size groesse, {bool praesident = false, void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe();
    if (praesident) {
      a.praesident = true;
    } else {
      a.technik = true;
    }
    vorher?.call(a);
    final d = Dienste(vpn: SpeicherVpnSpeicher());
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: d)));
    await t.pumpAndSettle();
    await t.tap(find.text('Technik').first);
    await t.pumpAndSettle();
    return a;
  }

  Finder eintrag(String id) => find.byKey(Key('tk-navi-$id'));
  Finder seite(String id) => find.byKey(ValueKey('tk-seite-$id'));

  testWidgets('Desktop 1280: Seitenleiste zeigt alle Seiten, Start ist «Aufgaben»', (t) async {
    await zeigen(t, const Size(1280, 3000)); // hoch genug: die Testschrift laeuft weit, die Leiste rollt sonst
    expect(find.byKey(const Key('tk-navi-leiste')), findsOneWidget);
    expect(find.byKey(const Key('tk-navi-kopf')), findsNothing);
    expect(seite('aufgaben'), findsOneWidget);
    for (final id in [
      'aufgaben', 'anschluesse', 'erschliessung', 'allgemein', 'ips', 'vlan', 'routers', 'clientrouter', 'portfreigaben', 'rp', //
      'vpn', 'mail', 'wlanalle', 'accesspoints', 'noc', 'maint', 'pvemsg', 'appstand', 'problem', 'netzwerk', 'zugriffe', 'verbindungen', 'dmarc',
    ]) {
      expect(eintrag(id), findsOneWidget, reason: id);
    }
    for (final g in ['ANSCHLÜSSE', 'NETZE', 'DIENSTE', 'BETRIEB', 'NACHWEISE']) {
      expect(find.text(g), findsOneWidget, reason: g);
    }
    // nichts abgeschnitten: jeder Eintrag liegt ganz in der Leiste
    final leiste = t.getRect(find.byKey(const Key('tk-navi-leiste')));
    expect(t.getRect(eintrag('portfreigaben')).right, lessThanOrEqualTo(leiste.right));
  });

  testWidgets('Desktop 2000: der Inhalt nutzt die ganze Breite', (t) async {
    await zeigen(t, const Size(2000, 3000));
    final r = t.getRect(seite('aufgaben'));
    expect(r.width, greaterThan(1400), reason: 'keine schmale Spalte in der Mitte');
  });

  testWidgets('Antippen in der Seitenleiste wechselt die Seite', (t) async {
    await zeigen(t, const Size(1280, 3000));
    await t.tap(eintrag('netzwerk'));
    await t.pumpAndSettle();
    expect(seite('netzwerk'), findsOneWidget);
    expect(seite('aufgaben'), findsNothing);
    await t.tap(eintrag('aufgaben'));
    await t.pumpAndSettle();
    expect(seite('aufgaben'), findsOneWidget);
  });

  testWidgets('Präsident: Seiten nur für die Technik fehlen', (t) async {
    await zeigen(t, const Size(1280, 3000), praesident: true);
    for (final id in ['problem', 'zugriffe', 'accesspoints']) {
      expect(eintrag(id), findsNothing, reason: id);
    }
    expect(eintrag('verbindungen'), findsOneWidget);
  });

  testWidgets('Handy: Kopfzeile statt Leiste, das Menü führt zu jeder Seite', (t) async {
    await zeigen(t, const Size(400, 2400));
    expect(find.byKey(const Key('tk-navi-leiste')), findsNothing);
    expect(seite('aufgaben'), findsOneWidget);
    await t.tap(find.byKey(const Key('tk-navi-kopf')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('tk-navi-menue')), findsOneWidget);
    await t.tap(eintrag('maint'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('tk-navi-menue')), findsNothing);
    expect(seite('maint'), findsOneWidget);
    // die Kopfzeile nennt Gruppe und Seite
    final kopf = find.byKey(const Key('tk-navi-kopf'));
    expect(find.descendant(of: kopf, matching: find.text('Betrieb')), findsOneWidget);
    expect(find.descendant(of: kopf, matching: find.text('Wartungen')), findsOneWidget);
  });

  testWidgets('Seitenleiste: kurze Namen ohne Fachwort, der volle Titel steht über der Seite', (t) async {
    await zeigen(t, const Size(1280, 3000));
    final leiste = find.byKey(const Key('tk-navi-leiste'));
    expect(find.descendant(of: leiste, matching: find.text('Von aussen erreichbar')), findsOneWidget);
    expect(find.descendant(of: leiste, matching: find.textContaining('(Portweiterleitung)')), findsNothing);
    expect(find.descendant(of: leiste, matching: find.text('Lagebild')), findsOneWidget);
    await t.tap(eintrag('portfreigaben'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('tk-navi-titel'))).data, 'Von aussen erreichbar (Portweiterleitung)');
  });

  testWidgets('Zähler kommen aus dem Abruf der Aufgaben: nichts wird doppelt geladen', (t) async {
    final a = await zeigen(t, const Size(1280, 3000));
    for (final pfad in ['/api/isp/portfreigaben', '/api/isp/vlan-requests', '/api/isp/erschliessung', '/api/isp/ipv6-client']) {
      expect(a.anfragen.where((x) => x.methode == 'GET' && x.pfad == pfad).length, 1, reason: pfad);
    }
    // Summe der Seiten = Zahl bei «Aufgaben» (samt der Portweiterleitung, deren Einrichten scheiterte)
    expect(find.descendant(of: eintrag('aufgaben'), matching: find.text('11')), findsOneWidget);
    expect(find.descendant(of: eintrag('portfreigaben'), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: eintrag('mail'), matching: find.text('2')), findsOneWidget);
  });

  testWidgets('Ein Teil der Aufgaben lädt nicht: «?» bei der Seite und bei «Aufgaben»', (t) async {
    await zeigen(t, const Size(1280, 3000), vorher: (a) => a.erzwungenImmer['GET /api/isp/portfreigaben'] = (status: 503, json: null));
    expect(find.descendant(of: eintrag('portfreigaben'), matching: find.text('?')), findsOneWidget);
    expect(find.descendant(of: eintrag('aufgaben'), matching: find.textContaining('+?')), findsOneWidget);
    expect(find.descendant(of: eintrag('vlan'), matching: find.text('1')), findsOneWidget);
  });

  testWidgets('Zähler lässt sich nicht laden: «?» statt nichts', (t) async {
    await zeigen(t, const Size(1280, 3000), vorher: (a) => a.erzwungen['GET /api/pve-messages'] = (status: 503, json: null));
    expect(find.descendant(of: eintrag('pvemsg'), matching: find.text('?')), findsOneWidget);
  });
}
