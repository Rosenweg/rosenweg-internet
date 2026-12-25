// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten_technik_noc.dart';
import 'package:rosenweg_internet/daten_technik_noc_geraete.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/technik_noc.dart';
import 'package:rosenweg_internet/seiten/technik_noc_geraete.dart';

/// NOC-Lagebild, Teil 2: Stationen, Fernwartung der geteilten Telefone, Android-Dauertest.
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  late Dienste dienste;

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = const Size(800, 12000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    dienste = Dienste(vpn: SpeicherVpnSpeicher(), oeffnen: (u) async => true);
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: dienste)));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Lagebild (NOC)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lagebild (NOC)'));
    await t.pumpAndSettle();
    return a;
  }

  Finder inKey(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
  NocLampe lampe(WidgetTester t, String key) => t.widget<NocLed>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(NocLed)).first).lampe;
  NocKartenDaten karte(WidgetTester t, String key) => t.widget<NocKarte>(find.byKey(ValueKey(key))).daten;
  Iterable<String> bildAbrufe(Attrappe a) => a.anfragen.where((x) => x.pfad.contains('/schirmbild')).map((x) => x.pfad);

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  test('Alter eines Lebenszeichens und Ampel-Woerter wie im Web', () {
    expect(nocAlter(null), 'nie');
    expect(nocAlter(1), 'jetzt');
    expect(nocAlter(45), '45 min');
    expect(nocAlter(190), '3 h');
    expect(nocAlter(4 * 1440), '4 T');
    expect(nocAmpel('rot'), NocLampe.rot);
    expect(nocAmpel('blau'), NocLampe.blau);
    expect(nocAmpel(null), NocLampe.grau);
    expect(nocAmpel('lila'), NocLampe.grau);
  });

  test('Fernwartung: Kopfzeile nennt die Zentrale, wenn sie nicht erreichbar ist', () {
    final d = NocFernwartung({
      'eingerichtet': true,
      'zentrale': false,
      'zusammenfassung': {'ampel': 'rot', 'gruen': 0, 'rot': 2},
      'telefone': <Object>[],
    });
    expect(d.kopf, '· Zentrale nicht erreichbar · · 0 bereit · 2 rot');
    expect(NocFernwartung(const {'eingerichtet': false}).kopf, '');
  });

  testWidgets('Stationen: Zaehler und eine Karte je Geraet mit Ort, System, Zeit und Etiketten', (t) async {
    final a = await zeigen(t);
    expect(a.anfragen.where((x) => x.pfad == '/api/isp/noc/stationen'), hasLength(1));
    expect(lampe(t, 'noc-stationen'), NocLampe.rot);
    expect(inKey('noc-st-online', '5'), findsOneWidget);
    expect(inKey('noc-st-online', '/ 8'), findsOneWidget);
    expect(inKey('noc-st-online', '1 ohne Agent'), findsOneWidget);
    expect(inKey('noc-st-offline', '2'), findsOneWidget);
    expect(inKey('noc-st-offline', '1 davon dürfen aus sein'), findsOneWidget);
    expect(inKey('noc-st-warn', '2'), findsOneWidget);
    expect(inKey('noc-st-warn', '1 rot · 1 gelb'), findsOneWidget);
    expect(inKey('noc-st-arbeit', '1'), findsOneWidget);

    expect(inKey('noc-st-0', 'kiosk-rw9'), findsOneWidget);
    expect(inKey('noc-st-0', 'still 3 h'), findsOneWidget);
    expect(inKey('noc-st-0', 'Kiosk · R9 · Eingang'), findsOneWidget);
    expect(inKey('noc-st-0', 'os-stationen 2.4 · v2.1'), findsOneWidget);
    // «seit Tagen still» steht schon rechts in der Zeit
    expect(inKey('noc-st-0', 'PLATTE 91 %'), findsOneWidget);
    expect(inKey('noc-st-0', 'SEIT TAGEN STILL'), findsNothing);
    expect(karte(t, 'noc-st-0').lampe, NocLampe.rot);
    expect(karte(t, 'noc-st-0').titel, contains('seit Tagen still'));
    expect(inKey('noc-st-1', 'jetzt'), findsOneWidget);
    expect(inKey('noc-st-1', 'UPDATE LÄUFT'), findsOneWidget);
    expect(inKey('noc-st-2', '—'), findsOneWidget);
    expect(inKey('noc-st-2', 'Arbeitsplatz · Kooperation · Büro'), findsOneWidget);
    expect(karte(t, 'noc-st-2').lampe, NocLampe.grau);
  });

  testWidgets('Fernwartung: Kopf mit Zaehlern, eine Karte je Telefon; nicht eingerichtet wird gesagt', (t) async {
    final a = await zeigen(t);
    expect(lampe(t, 'noc-fernwartung'), NocLampe.gelb);
    expect(inKey('noc-fernwartung', '· 2 bereit · 1 in Sitzung · 1 gelb'), findsOneWidget);
    expect(inKey('noc-fw-0', '2103'), findsOneWidget);
    expect(inKey('noc-fw-0', 'vor 2 min'), findsOneWidget);
    expect(inKey('noc-fw-0', 'Test-Telefon'), findsOneWidget);
    expect(inKey('noc-fw-0', 'SITZUNG LÄUFT'), findsOneWidget);
    expect(karte(t, 'noc-fw-0').lampe, NocLampe.blau);
    expect(karte(t, 'noc-fw-0').etiketten.single.stufe, 'info');
    expect(karte(t, 'noc-fw-1').etiketten.single.stufe, 'gelb');
    expect(karte(t, 'noc-fw-2').etiketten, isEmpty);

    a.tk.nocFernwartung['eingerichtet'] = false;
    await tippen(t, find.text('↻ JETZT'));
    expect(inKey('noc-fernwartung', 'adb-zentrale noch nicht eingerichtet'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-fw-0')), findsNothing);
    expect(a.anfragen.where((x) => x.pfad == '/api/isp/noc/fernwartung'), hasLength(2));
  });

  testWidgets('Apps: eine Karte je App; Schirmbild erst auf Tipp, als JSON geholt, geschuetzt, wieder weg', (t) async {
    final a = await zeigen(t);
    expect(lampe(t, 'noc-apps'), NocLampe.rot);
    expect(find.descendant(of: find.byKey(const ValueKey('noc-apps')), matching: find.textContaining('· 2 grün · 1 rot · letzter Lauf ')), findsOneWidget);
    expect(inKey('noc-app-salz', 'Rosenweg Salz'), findsOneWidget);
    expect(inKey('noc-app-salz', '5 h'), findsOneWidget);
    expect(inKey('noc-app-salz', '1.0.4 · 41 s'), findsOneWidget);
    expect(inKey('noc-app-salz', 'Anmeldung nicht erreicht'), findsOneWidget);
    expect(karte(t, 'noc-app-salz').lampe, NocLampe.rot);
    expect(karte(t, 'noc-app-internet').lampe, NocLampe.gruen);
    expect(karte(t, 'noc-app-uhr').lampe, NocLampe.grau);
    expect(inKey('noc-app-uhr', '33 h'), findsOneWidget);
    expect(inKey('noc-app-uhr', 'Schirmbild'), findsNothing);
    expect(bildAbrufe(a), isEmpty);
    expect(dienste.schutz.offen, 0);

    await tippen(t, inKey('noc-app-salz', 'Schirmbild'));
    expect(bildAbrufe(a), ['/api/isp/noc/android-dauertest/salz/schirmbild?als=json']);
    expect(find.byKey(const ValueKey('noc-schirmbild')), findsOneWidget);
    expect(dienste.schutz.offen, 1);
    expect(inKey('noc-app-salz', 'Schirmbild verbergen'), findsOneWidget);

    await tippen(t, inKey('noc-app-salz', 'Schirmbild verbergen'));
    expect(find.byKey(const ValueKey('noc-schirmbild')), findsNothing);
    expect(dienste.schutz.offen, 0);
    expect(bildAbrufe(a), hasLength(1));
  });

  testWidgets('Apps: fehlt das Schirmbild, steht der Grund im Kopf des Blocks; ohne Lauf «noch kein Lauf»', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.nocSchirmbildFehlt = true);
    await tippen(t, inKey('noc-app-internet', 'Schirmbild'));
    expect(find.descendant(of: find.byKey(const ValueKey('noc-apps')), matching: find.textContaining('Schirmbild: ')), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-schirmbild')), findsNothing);
    expect(dienste.schutz.offen, 0);

    a.tk.nocApps['apps'] = <Map<String, dynamic>>[];
    await tippen(t, find.text('↻ JETZT'));
    expect(inKey('noc-apps', 'noch kein Lauf'), findsOneWidget);
  });

  testWidgets('Ein Block faellt aus: rote Lampe und Fehler am Block, die anderen laden weiter', (t) async {
    await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/noc/stationen'] = (status: 500, json: {'error': 'Stationen nicht lesbar'}));
    expect(lampe(t, 'noc-stationen'), NocLampe.rot);
    expect(find.descendant(of: find.byKey(const ValueKey('noc-stationen')), matching: find.textContaining('Stationen: ')), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-st-0')), findsNothing);
    expect(inKey('noc-fw-0', '2103'), findsOneWidget);
    expect(inKey('noc-app-salz', 'Rosenweg Salz'), findsOneWidget);
    await tippen(t, find.text('↻ JETZT'));
    expect(inKey('noc-st-0', 'kiosk-rw9'), findsOneWidget);
  });

  testWidgets('Rolle entzogen: jeder Block meldet es, nichts wird gezeigt', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.nocVerboten = true);
    for (final k in ['noc-stationen', 'noc-fernwartung', 'noc-apps']) {
      expect(lampe(t, k), NocLampe.rot, reason: k);
    }
    expect(find.byKey(const ValueKey('noc-st-0')), findsNothing);
    expect(find.byKey(const ValueKey('noc-fw-0')), findsNothing);
    expect(find.byKey(const ValueKey('noc-app-salz')), findsNothing);
    expect(bildAbrufe(a), isEmpty);
  });
}
