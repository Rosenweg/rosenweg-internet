// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Technik-Reiter «App-Versionen» (GET /api/isp/apps-stand, vom Kern bei der Telefonanlage geholt).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {String reiter = 'App-Versionen', void Function(Attrappe a)? vorher, bool technik = true}) async {
    t.view.physicalSize = const Size(800, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = technik;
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
    if (!technik) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text(reiter));
    await t.pumpAndSettle();
    await t.tap(find.text(reiter));
    await t.pumpAndSettle();
    return a;
  }

  Finder inApp(String paket, String plattform, String text) => find.descendant(of: find.byKey(ValueKey('appstand-$paket-$plattform')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> stand(Attrappe a) => a.anfragen.where((x) => x.pfad.startsWith('/api/isp/apps-stand'));

  testWidgets('App-Versionen: je App und Plattform freigegebene Fassung und Anteil veralteter Geraete', (t) async {
    final a = await zeigen(t);
    expect(stand(a).every((x) => x.methode == 'GET' && x.pfad == '/api/isp/apps-stand'), isTrue);
    expect(find.textContaining('· 6 Geräte, letzte 30 Tage'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.vm', 'windows', 'Rosenweg VM'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.vm', 'windows', 'Windows'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.vm', 'windows', 'aktuell 1.3.0'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.vm', 'windows', '2 von 2 veraltet (100 %)'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', 'Android'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', 'aktuell 1.2.0 (20)'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', '1 von 3 veraltet (33 %)'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.salz', 'linux-deb', 'Linux'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.salz', 'linux-deb', 'aktuell ?'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.salz', 'linux-deb', '0 von 1 veraltet (0 %)'), findsOneWidget);
    // die Geraete stehen erst nach dem Aufklappen da
    expect(find.text('aaaaaaaaaaaa'), findsNothing);
    expect(inApp('ch.rosenweg4303.notes', 'android', 'Geräte zeigen (3)'), findsOneWidget);
  });

  testWidgets('Geraete aufklappen: Kennung, Art, Fassung mit Zeichen fuer veraltet und unbekannt', (t) async {
    final a = await zeigen(t);
    final vorher = stand(a).length;
    await tippen(t, inApp('ch.rosenweg4303.notes', 'android', 'Geräte zeigen (3)'));
    expect(inApp('ch.rosenweg4303.notes', 'android', 'aaaaaaaaaaaa'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', '1.1.0 (19) ⚠'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', 'Android SDK 36'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', 'eigenes Gerät'), findsNWidgets(2));
    expect(inApp('ch.rosenweg4303.notes', 'android', 'Telefon 2098'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', 'geteiltes Telefon'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', '(20)'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.notes', 'android', '1.2.0 (20)'), findsOneWidget);
    expect(find.text('cccccccccccc'), findsNothing);
    await tippen(t, inApp('ch.rosenweg4303.notes', 'android', 'Geräte schliessen'));
    expect(find.text('aaaaaaaaaaaa'), findsNothing);

    await tippen(t, inApp('ch.rosenweg4303.salz', 'linux-deb', 'Geräte zeigen (1)'));
    expect(inApp('ch.rosenweg4303.salz', 'linux-deb', '1.0.0 ?'), findsOneWidget);
    expect(inApp('ch.rosenweg4303.salz', 'linux-deb', '—'), findsOneWidget);
    await tippen(t, inApp('ch.rosenweg4303.vm', 'windows', 'Geräte zeigen (2)'));
    expect(inApp('ch.rosenweg4303.vm', 'windows', 'Station/verwaltet'), findsOneWidget);
    // auf- und zuklappen fragt den Server nicht
    expect(stand(a).length, vorher);
    expect(stand(a).where((x) => x.methode != 'GET'), isEmpty);
  });

  testWidgets('Aktualisieren laedt neu; ohne Meldungen steht das da', (t) async {
    final a = await zeigen(t);
    final vorher = stand(a).length;
    (a.tk.appsStand['apps'] as List).clear();
    a.tk.appsStand['geraete'] = 0;
    await tippen(t, find.text('Aktualisieren'));
    expect(stand(a).length, vorher + 1);
    expect(find.text('Noch keine Meldungen.'), findsOneWidget);
    expect(find.textContaining('· 0 Geräte, letzte 30 Tage'), findsOneWidget);
  });

  testWidgets('Stoerung der Telefonanlage (502) und Server ohne die Abfrage (404): Hinweis und «Nochmals»', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.appsStandStoerung = (status: 502, json: {'error': 'App-Versionen nicht lesbar (Telefonanlage)'}));
    expect(find.textContaining('App-Versionen nicht lesbar (Telefonanlage)'), findsOneWidget);
    expect(find.byKey(const ValueKey('appstand-ch.rosenweg4303.vm-windows')), findsNothing);
    a.tk.appsStandStoerung = (status: 404, json: {'error': 'Nicht gefunden'});
    await tippen(t, find.text('Nochmals'));
    expect(find.byKey(const ValueKey('appstand-ch.rosenweg4303.vm-windows')), findsNothing);
    expect(find.textContaining('Nicht gefunden'), findsOneWidget);
    a.tk.appsStandStoerung = null;
    await tippen(t, find.text('Nochmals'));
    expect(find.byKey(const ValueKey('appstand-ch.rosenweg4303.vm-windows')), findsOneWidget);
  });

  testWidgets('403 vom Server: ruhiger Hinweis statt Liste', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.appsStandStoerung = (status: 403, json: {'error': 'Nur für Technik oder Präsident'}));
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('appstand-ch.rosenweg4303.vm-windows')), findsNothing);
    a.tk.appsStandStoerung = null;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(find.byKey(const ValueKey('appstand-ch.rosenweg4303.vm-windows')), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage der App-Versionen', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('App-Versionen'), findsNothing);
    expect(stand(a), isEmpty);
  });
}
