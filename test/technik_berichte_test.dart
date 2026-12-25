// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Technik-Reiter «Problemmeldungen» und «Zugriffsprotokoll» (beide nur Gruppe Technik).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {String? reiter = 'Problemmeldungen', void Function(Attrappe a)? vorher, bool technik = true, bool praesident = false}) async {
    t.view.physicalSize = const Size(800, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()
      ..technik = technik
      ..praesident = praesident;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(
            sitzung: s,
            dienste: Dienste(
                vpn: SpeicherVpnSpeicher(),
                oeffnen: (u) async => true))));
    await t.pumpAndSettle();
    if (!technik && !praesident) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    if (reiter == null) return a;
    await t.ensureVisible(find.text(reiter));
    await t.pumpAndSettle();
    await t.tap(find.text(reiter));
    await t.pumpAndSettle();
    return a;
  }

  Finder inProblem(int id, String text) => find.descendant(of: find.byKey(ValueKey('problem-$id')), matching: find.text(text));
  Finder inZugriff(int i, String text) => find.descendant(of: find.byKey(ValueKey('zugriff-$i')), matching: find.text(text));
  Finder inZeitleiste(String text) => find.descendant(of: find.byKey(const ValueKey('zg-zeitleiste')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> noc(Attrappe a) => a.anfragen.where((x) => x.pfad.startsWith('/api/isp/noc/'));
  Iterable<Map<String, String>> suchen(Attrappe a) => noc(a).where((x) => Uri.parse(x.pfad).path == '/api/isp/noc/zugriffe').map((x) => Uri.parse(x.pfad).queryParameters);
  Iterable<Map<String, String>> zeitleisten(Attrappe a) => noc(a).where((x) => Uri.parse(x.pfad).path == '/api/isp/noc/zugriffe/zeitleiste').map((x) => Uri.parse(x.pfad).queryParameters);

  testWidgets('Problemmeldungen: offene Berichte in Kurzform, Bericht und Log erst auf Tipp', (t) async {
    final a = await zeigen(t);
    expect(noc(a).map((x) => x.pfad).toSet(), {'/api/isp/noc/problemmeldungen?status=offen'});
    expect(find.textContaining('Nur für Technik, nach 90 Tagen gelöscht. · 2 offen'), findsOneWidget);
    expect(inProblem(5, '#5'), findsOneWidget);
    expect(inProblem(5, 'ch.rosenweg4303.telefon'), findsOneWidget);
    expect(inProblem(5, 'Erika Muster'), findsOneWidget);
    expect(inProblem(5, '2.3.1 · android · Pixel 7'), findsOneWidget);
    expect(inProblem(5, 'Anruf bricht nach 10 Sekunden ab.'), findsOneWidget);
    expect(inProblem(4, 'ohne Anmeldung'), findsOneWidget);
    expect(find.byKey(const ValueKey('problem-3')), findsNothing);
    expect(find.textContaining('BYE timeout'), findsNothing);
    expect(find.textContaining('10.9.3.20'), findsNothing);

    await tippen(t, inProblem(5, 'Bericht und Log'));
    expect(noc(a).last.pfad, '/api/isp/noc/problemmeldungen/5');
    expect(inProblem(5, 'IP 10.9.3.20 · erika@beispiel.example'), findsOneWidget);
    expect(inProblem(5, 'Log (38 Zeichen)'), findsOneWidget);
    expect(find.textContaining('BYE timeout'), findsOneWidget);
    expect(find.textContaining('"android": 15'), findsOneWidget);
    await tippen(t, inProblem(5, 'Bericht schliessen'));
    expect(find.textContaining('BYE timeout'), findsNothing);

    await tippen(t, inProblem(4, 'Bericht und Log'));
    expect(inProblem(4, 'IP 10.9.1.7'), findsOneWidget);
    expect(inProblem(4, 'Log: keines'), findsOneWidget);
  });

  testWidgets('Problemmeldungen: erledigt und wieder offen, Auswahl nach Status und App', (t) async {
    final a = await zeigen(t);
    await tippen(t, inProblem(5, 'erledigt'));
    final post = noc(a).where((x) => x.methode == 'POST');
    expect(post.single.pfad, '/api/isp/noc/problemmeldungen/5/erledigt');
    expect(post.single.koerper, {'erledigt': true});
    expect(find.byKey(const ValueKey('problem-5')), findsNothing);
    expect(find.textContaining('· 1 offen'), findsOneWidget);

    await tippen(t, find.byKey(const ValueKey('pm-status')));
    await t.tap(find.text('alle').last);
    await t.pumpAndSettle();
    expect(noc(a).last.pfad, '/api/isp/noc/problemmeldungen?status=alle');
    expect(find.byKey(const ValueKey('problem-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('problem-4')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('problem-3')), matching: find.textContaining('erledigt 21.12.2026')), findsOneWidget);

    await tippen(t, inProblem(3, 'wieder offen'));
    expect(post.last.pfad, '/api/isp/noc/problemmeldungen/3/erledigt');
    expect(post.last.koerper, {'erledigt': false});
    expect(inProblem(3, 'erledigt'), findsOneWidget);
    expect(find.textContaining('· 2 offen'), findsOneWidget);

    await tippen(t, find.text('alle Apps'));
    await t.tap(find.text('ch.rosenweg4303.telefon (1 offen / 2)').last);
    await t.pumpAndSettle();
    expect(Uri.parse(noc(a).last.pfad).queryParameters, {'status': 'alle', 'paket': 'ch.rosenweg4303.telefon'});
    expect(find.byKey(const ValueKey('problem-4')), findsNothing);
    expect(find.byKey(const ValueKey('problem-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('problem-3')), findsOneWidget);
  });

  testWidgets('Zugriffsprotokoll: laedt beim Oeffnen die letzten 7 Tage, Zeilen mit Person, Aktion und Pfad', (t) async {
    final a = await zeigen(t, reiter: 'Zugriffsprotokoll');
    expect(suchen(a).length, 1);
    final q = suchen(a).single;
    expect(q['limit'], '200');
    expect(q.keys.toSet(), {'von', 'bis', 'limit'});
    expect(DateTime.parse(q['bis']!).difference(DateTime.parse(q['von']!)), const Duration(days: 7, hours: 23, minutes: 59, seconds: 59));
    expect(zeitleisten(a), isEmpty);
    expect(find.textContaining('5 Einträge · '), findsOneWidget);
    expect(find.textContaining('Aufbewahrung 90 Tage'), findsOneWidget);
    expect(inZugriff(0, 'Fileserver'), findsOneWidget);
    expect(inZugriff(0, 'fs-106'), findsOneWidget);
    expect(inZugriff(0, 'Erika Muster'), findsOneWidget);
    expect(inZugriff(0, 'geändert'), findsOneWidget);
    expect(inZugriff(0, '×3'), findsOneWidget);
    expect(inZugriff(0, 'verwaltung · Protokoll.odt'), findsOneWidget);
    expect(inZugriff(1, 'umbenannt'), findsOneWidget);
    expect(inZugriff(1, 'verwaltung · Entwurf.odt → Protokoll.odt'), findsOneWidget);
    expect(inZugriff(2, 'Nextcloud'), findsOneWidget);
    expect(inZugriff(2, 'gelöscht'), findsOneWidget);
    expect(inZugriff(3, 'Anmeldung fehlgeschlagen'), findsOneWidget);
    expect(inZugriff(3, 'fehlgeschlagen'), findsOneWidget);
    expect(inZugriff(3, 'muster'), findsOneWidget);
    expect(inZugriff(4, '—'), findsOneWidget);
    expect(inZugriff(4, 'Ordner angelegt'), findsOneWidget);
    expect(find.text('Weitere laden'), findsNothing);
  });

  testWidgets('Zugriffsprotokoll: suchen mit Filtern, leeren, unlesbares Datum, Fehler des Servers', (t) async {
    final a = await zeigen(t, reiter: 'Zugriffsprotokoll');
    await t.enterText(find.byKey(const ValueKey('zg-person')), ' max ');
    await t.enterText(find.byKey(const ValueKey('zg-pfad')), 'Fotos');
    await t.enterText(find.byKey(const ValueKey('zg-server')), 'cloud');
    await tippen(t, find.text('Suchen'));
    expect(suchen(a).length, 2);
    expect(suchen(a).last['person'], 'max');
    expect(suchen(a).last['pfad'], 'Fotos');
    expect(suchen(a).last['server'], 'cloud');
    expect(find.textContaining('1 Einträge · '), findsOneWidget);
    expect(inZugriff(0, 'Max Muster'), findsOneWidget);
    expect(find.byKey(const ValueKey('zugriff-1')), findsNothing);

    await t.enterText(find.byKey(const ValueKey('zg-person')), 'niemand');
    await tippen(t, find.text('Suchen'));
    expect(find.text('Keine Einträge für diese Filter. Einträge werden 90 Tage aufbewahrt.'), findsOneWidget);

    await tippen(t, find.text('Leeren'));
    expect(suchen(a).length, 4);
    expect(suchen(a).last.keys.toSet(), {'von', 'bis', 'limit'});
    expect(t.widget<TextField>(find.byKey(const ValueKey('zg-person'))).controller!.text, isEmpty);
    expect(find.textContaining('5 Einträge · '), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('zg-von')), 'gestern');
    await tippen(t, find.text('Suchen'));
    expect(find.text('Von und Bis als TT.MM.JJJJ angeben (oder leer lassen).'), findsOneWidget);
    expect(suchen(a).length, 4);

    await t.enterText(find.byKey(const ValueKey('zg-von')), '23.12.2026');
    await t.enterText(find.byKey(const ValueKey('zg-bis')), '01.12.2026');
    await tippen(t, find.text('Suchen'));
    expect(suchen(a).length, 5);
    expect(find.textContaining('von liegt nach bis'), findsOneWidget);
    expect(find.byKey(const ValueKey('zugriff-0')), findsNothing);
  });

  testWidgets('Zugriffsprotokoll: «Weitere laden» blaettert mit dem Zeiger des Servers', (t) async {
    final a = await zeigen(t, reiter: 'Zugriffsprotokoll', vorher: (a) => a.tk.zugriffSeite = 2);
    expect(find.textContaining('2 Einträge (weitere vorhanden)'), findsOneWidget);
    await tippen(t, find.text('Weitere laden'));
    expect(suchen(a).last['weiter'], '2');
    expect(suchen(a).last['von'], suchen(a).first['von']);
    expect(find.textContaining('4 Einträge (weitere vorhanden)'), findsOneWidget);
    await tippen(t, find.text('Weitere laden'));
    expect(suchen(a).last['weiter'], '4');
    expect(find.textContaining('5 Einträge · '), findsOneWidget);
    expect(find.byKey(const ValueKey('zugriff-4')), findsOneWidget);
    expect(find.text('Weitere laden'), findsNothing);
  });

  testWidgets('Zeitleiste einer Person: auf Tipp, im Zeitraum der Suche; bei mehreren Personen Auswahl', (t) async {
    final a = await zeigen(t, reiter: 'Zugriffsprotokoll');
    await tippen(t, inZugriff(0, 'Erika Muster'));
    expect(zeitleisten(a).single, {'user_id': '7', 'von': suchen(a).single['von'], 'bis': suchen(a).single['bis']});
    expect(inZeitleiste('Zeitleiste: Erika Muster'), findsOneWidget);
    expect(inZeitleiste('erika · erika@beispiel.example'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('zg-zeitleiste')), matching: find.textContaining('samba: 1 · audit: 1 · ssh: 1')), findsOneWidget);
    expect(inZeitleiste('E-Mail-Archiv nicht erreichbar'), findsOneWidget);
    expect(inZeitleiste('verwaltung/Protokoll.odt'), findsOneWidget);
    expect(inZeitleiste('· fs-106'), findsOneWidget);
    expect(inZeitleiste('Änderung (API)'), findsOneWidget);
    expect(inZeitleiste('geändert (DB)'), findsOneWidget);
    expect(inZeitleiste('SSH-Sitzung offen'), findsOneWidget);
    await tippen(t, inZeitleiste('Schliessen'));
    expect(find.byKey(const ValueKey('zg-zeitleiste')), findsNothing);

    // nur das Konto ist bekannt: der Server sucht – und fragt nach, wenn mehrere passen
    await tippen(t, inZugriff(3, 'muster'));
    expect(zeitleisten(a).last['person'], 'muster');
    expect(zeitleisten(a).last.containsKey('user_id'), isFalse);
    expect(inZeitleiste('Mehrere Personen passen, bitte wählen:'), findsOneWidget);
    expect(inZeitleiste('Erika Muster · erika'), findsOneWidget);
    await tippen(t, find.byKey(const ValueKey('zg-wahl-8')));
    expect(zeitleisten(a).last['user_id'], '8');
    expect(inZeitleiste('Zeitleiste: Max Muster'), findsOneWidget);
    expect(inZeitleiste('Keine Einträge in diesem Zeitraum. Einträge werden 90 Tage aufbewahrt.'), findsOneWidget);
    expect(suchen(a).length, 1);
  });

  testWidgets('Rolle entzogen: 403 «Nur für Technik» als ruhiger Hinweis in beiden Reitern', (t) async {
    final a = await zeigen(t);
    a.tk.berichteVerboten = true;
    await tippen(t, find.text('Aktualisieren'));
    expect(find.text('Keine Berechtigung: Dieser Bereich ist nur für die Technik.'), findsOneWidget);
    expect(find.byKey(const ValueKey('problem-5')), findsNothing);
    a.tk.berichteVerboten = false;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(find.byKey(const ValueKey('problem-5')), findsOneWidget);

    a.tk.berichteVerboten = true;
    await tippen(t, find.text('Zugriffsprotokoll'));
    expect(find.text('Keine Berechtigung: Dieser Bereich ist nur für die Technik.'), findsOneWidget);
    expect(find.byKey(const ValueKey('zugriff-0')), findsNothing);
    a.tk.berichteVerboten = false;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(find.byKey(const ValueKey('zugriff-0')), findsOneWidget);
  });

  testWidgets('Praesident: Technik-Bereich ja, aber weder Problemmeldungen noch Zugriffsprotokoll', (t) async {
    final a = await zeigen(t, reiter: null, technik: false, praesident: true);
    expect(find.text('Wartungen'), findsOneWidget);
    expect(find.text('Problemmeldungen'), findsNothing);
    expect(find.text('Zugriffsprotokoll'), findsNothing);
    expect(noc(a), isEmpty);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage von Problemmeldungen oder Zugriffen', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Problemmeldungen'), findsNothing);
    expect(find.text('Zugriffsprotokoll'), findsNothing);
    expect(noc(a), isEmpty);
  });
}
