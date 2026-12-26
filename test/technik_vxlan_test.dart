// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_vxlan.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

/// Technik-Sicht auf die VXLANs (ISP-Admin im Web: Abschnitt «VXLANs» unter den Netzwerk-Antraegen).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  const schluessel = 'Qm1hZ2ljLWV4YW1wbGUta2V5LW5vdC1yZWFsLTAwMDA=';

  /// Die App nach der Anmeldung als Technik, Bereich «Technik», Reiter «Netzwerk-Anträge» offen.
  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    // schmaler als die Tabelle der Listen (tkTabelleAb): die Karten der Anträge stehen untereinander
    t.view.physicalSize = const Size(690, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await tkOeffnen(t, 'Eigene Netze');
    return a;
  }

  Finder inKarte(int id, String text) => find.descendant(of: find.byKey(ValueKey('vx-$id')), matching: find.text(text));
  Finder inKarteMit(int id, String text) => find.descendant(of: find.byKey(ValueKey('vx-$id')), matching: find.textContaining(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/vxlans'));

  testWidgets('Technik sieht alle VXLANs und handelt ausdruecklich als Technik', (t) async {
    final a = await zeigen(t);
    // Liste und Zustimmungen ohne «nur=meine»: alle VXLANs, auch das der Technik
    expect(a.anfragen.any((x) => x.methode == 'GET' && x.pfad == '/api/isp/vxlans'), isTrue);
    expect(a.anfragen.any((x) => x.methode == 'GET' && x.pfad == '/api/isp/vxlans/zustimmungen'), isTrue);
    expect(find.text('Verbindungen (VXLAN)'), findsOneWidget);
    expect(find.text('Verbindung direkt anlegen'), findsOneWidget);
    expect(find.textContaining('GBT'), findsNothing);
    expect(inKarte(5, 'Juro'), findsOneWidget);
    expect(inKarte(8, 'Werkhof'), findsOneWidget);
    expect(inKarteMit(8, 'VNI 1005 · Besitzerin Technik'), findsOneWidget);
    expect(inKarteMit(8, 'Netz «Lager» ins VXLAN gehängt · 13.Hobbyraum'), findsOneWidget);
    // Technik uebernimmt nur, was noch einer Wohnung gehoert; abgleichen geht ueberall
    expect(inKarte(5, 'Technik übernimmt'), findsOneWidget);
    expect(inKarte(8, 'Technik übernimmt'), findsNothing);
    for (final id in [5, 6, 8]) {
      expect(inKarte(id, 'Neu abgleichen'), findsOneWidget);
      expect(inKarte(id, 'Löschen'), findsOneWidget);
    }
    // Zustimmungen: die Gegenstelle ausserhalb der Wohnungsbloecke wartet auf die Technik
    expect(find.text('Zustimmungen'), findsOneWidget);
    expect(find.text('Wartet auf dich'), findsNothing);
    expect(find.textContaining('Gegenstelle 100.64.1.20 (Werkhof-Switch) im Adressbereich von Technik'), findsOneWidget);
    expect(schreibend(a), isEmpty);
  });

  testWidgets('Technik uebernimmt: erst nach Rueckfrage, dann gehoert das VXLAN der Technik', (t) async {
    final a = await zeigen(t);
    await tippen(t, inKarte(5, 'Technik übernimmt'));
    expect(find.text('Technik übernimmt?'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    await tippen(t, inKarte(5, 'Technik übernimmt'));
    await t.tap(find.text('Übernehmen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/vxlans/5/besitz');
    expect(schreibend(a).single.koerper, {'technik': true, 'als_technik': true});
    expect(inKarteMit(5, 'VNI 1000 · Besitzerin Technik'), findsOneWidget);
    expect(inKarte(5, 'Technik übernimmt'), findsNothing);
    expect(inKarteMit(5, 'Die Technik hat den Besitz übernommen'), findsOneWidget);
  });

  testWidgets('Neu abgleichen: Rueckfrage, Erfolg und Meldung des Routers', (t) async {
    final a = await zeigen(t);
    await tippen(t, inKarte(8, 'Neu abgleichen'));
    expect(find.text('Neu abgleichen?'), findsOneWidget);
    expect(schreibend(a), isEmpty);
    await t.tap(find.text('Abgleichen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/vxlans/8/abgleich');
    expect(schreibend(a).single.koerper, {'als_technik': true});
    expect(find.text('Der Router ist abgeglichen.'), findsOneWidget);

    a.vx.abgleichFehler = 'bridge vxlan1005: no such item';
    await tippen(t, inKarte(8, 'Neu abgleichen'));
    await t.tap(find.text('Abgleichen'));
    await t.pumpAndSettle();
    expect(find.text('Der Router meldet: bridge vxlan1005: no such item'), findsOneWidget);
    expect(find.text('Der Router ist abgeglichen.'), findsNothing);
  });

  testWidgets('Gegenstelle als Technik bewilligen; nicht freigeben fragt nach', (t) async {
    final a = await zeigen(t);
    expect(inKarte(8, 'wartet auf die Technik'), findsOneWidget);
    await tippen(t, find.text('Zustimmen').last);
    expect(schreibend(a).single.pfad, '/api/isp/vxlans/8/gegenstellen/entscheid');
    expect(schreibend(a).single.koerper, {'adresse': '100.64.1.20', 'entscheid': 'ja', 'als_technik': true});
    expect(inKarte(8, 'wartet auf die Technik'), findsNothing);
    await tippen(t, find.text('Zustimmung zurückziehen'));
    expect(find.text('Nicht zustimmen?'), findsOneWidget);
    expect(schreibend(a), hasLength(1));
    await t.tap(find.text('Nicht zustimmen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.koerper, {'adresse': '100.64.1.20', 'entscheid': 'nein', 'als_technik': true});
    expect(inKarte(8, 'abgelehnt'), findsOneWidget);
  });

  testWidgets('VXLAN direkt anlegen: Wohnung per Nummer, Besitz Technik, keine Schleifen-Bestaetigung', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Verbindung direkt anlegen'));
    await t.enterText(find.byKey(const ValueKey('vx-wohnung-id')), 'zwölf');
    await t.tap(find.text('Weiter'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('vx-wohnung-id')), findsOneWidget, reason: 'ohne Nummer geht es nicht weiter');
    await t.enterText(find.byKey(const ValueKey('vx-wohnung-id')), '12');
    await t.tap(find.text('Weiter'));
    await t.pumpAndSettle();
    expect(a.anfragen.last.pfad, '/api/isp/vxlans/formular?wohnung_id=12');
    expect(find.textContaining('Ich habe das geprüft.'), findsNothing);
    await t.tap(find.byKey(const ValueKey('vx-technik')));
    await t.enterText(find.widgetWithText(TextField, 'Adresse 1'), '100.64.1.21');
    await t.pump();
    expect(find.text('ausserhalb der Wohnungsblöcke: Antrag an die Technik (sie wird Besitzerin)'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Adresse 1'), '100.64.99.31');
    await t.pump();
    expect(find.text('braucht die Zustimmung von RW9-3.OG'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Öffentlicher WireGuard-Schlüssel der Gegenstelle'), schluessel);
    await tippen(t, find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    final post = schreibend(a).single;
    expect(post.pfad, '/api/isp/vxlans');
    expect(post.koerper, {
      'wohnung_id': 12, 'vni': 1002, 'port': 51821, 'mtu': 1370, 'unterlage': 'wireguard', 'lernen': false, 'quelle': '100.64.99.30',
      'gegenstellen': [
        {'adresse': '100.64.99.31', 'schluessel': schluessel},
      ],
      'schleife_bestaetigt': true,
      'netze': <Object>[],
      'besitz': 'technik',
      'als_technik': true,
    });
    // zurueck in der Liste: das neue VXLAN gehoert der Technik, die Wohnung ist eingeladen
    expect(inKarteMit(9, 'VNI 1002 · Besitzerin Technik'), findsOneWidget);
    expect(inKarteMit(9, '13.Hobbyraum (eingeladen)'), findsOneWidget);
  });

  testWidgets('VXLAN der Technik ohne angenommene Wohnung: die Technik bearbeitet im eigenen Namen, ohne Netze', (t) async {
    final a = await zeigen(t);
    // Werkhof (8): eine Wohnung ist dabei – dort bleibt es beim Bearbeiten fuer die Wohnung
    expect(find.byKey(const ValueKey('vx-bearbeiten-technik-8')), findsNothing);
    // VXLAN der Technik anlegen: die Wohnung ist erst eingeladen
    await tippen(t, find.text('Verbindung direkt anlegen'));
    await t.enterText(find.byKey(const ValueKey('vx-wohnung-id')), '12');
    await t.tap(find.text('Weiter'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('vx-technik')));
    await t.enterText(find.widgetWithText(TextField, 'Adresse 1'), '100.64.99.31');
    await t.enterText(find.widgetWithText(TextField, 'Öffentlicher WireGuard-Schlüssel der Gegenstelle'), schluessel);
    await tippen(t, find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    expect(inKarteMit(9, '13.Hobbyraum (eingeladen)'), findsOneWidget);
    await tippen(t, find.byKey(const ValueKey('vx-bearbeiten-technik-9')));
    // Formular ohne wohnung_id, ausdruecklich als Technik
    expect(a.anfragen.last.pfad, '/api/isp/vxlans/formular?als_technik=1&vxlan_id=9');
    expect(find.text('Verbindung bearbeiten'), findsOneWidget);
    expect(find.text('Ohne Wohnung: Netze hängt jede eingeladene Wohnung nach der Annahme selbst an.'), findsOneWidget);
    expect(find.textContaining('Ich habe das geprüft.'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Name (freiwillig)'), 'Werkhof 2');
    await tippen(t, find.widgetWithText(FilledButton, 'Speichern'));
    final put = schreibend(a).last;
    expect(put.methode, 'PUT');
    expect(put.pfad, '/api/isp/vxlans/9');
    final k = put.koerper! as Map;
    expect(k.containsKey('wohnung_id'), isFalse, reason: 'die Technik handelt im eigenen Namen');
    expect(k['als_technik'], isTrue);
    expect(k['name'], 'Werkhof 2');
    expect(schreibend(a).any((x) => x.pfad.endsWith('/netze')), isFalse, reason: 'ohne Wohnung keine Netze');
    expect(inKarte(9, 'Werkhof 2'), findsOneWidget);
  });

  test('Formular ohne Wohnung: nur die Technik und nur fuer ein VXLAN der Technik, sonst 400', () async {
    final technik = IspApi(RosenwegApi(Attrappe()..technik = true));
    final f = await technik.vxFormular(null, vxlan: 8);
    expect(f.netze, isEmpty);
    expect(f.quellen.map((q) => q['ip']), ['100.64.139.60']);
    // Juro (5) gehoert einer Wohnung; ein neues VXLAN braucht die Wohnung
    await expectLater(technik.vxFormular(null, vxlan: 5), throwsA(anything));
    await expectLater(technik.vxFormular(null), throwsA(anything));
    // Bewohner: als_technik zaehlt nicht
    await expectLater(IspApi(RosenwegApi(Attrappe())).vxFormular(null, vxlan: 8), throwsA(anything));
  });

  testWidgets('VNI belegt: der Vorschlag des Servers wird eingetragen', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Verbindung direkt anlegen'));
    await t.enterText(find.byKey(const ValueKey('vx-wohnung-id')), '3');
    await t.tap(find.text('Weiter'));
    await t.pumpAndSettle();
    a.erzwungen['POST /api/isp/vxlans'] = (status: 409, json: {'error': 'VNI auf diesem Router belegt', 'vni_vorschlag': 1007});
    await tippen(t, find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    expect(find.text('VNI auf diesem Router belegt – die nächste freie (1007) ist eingetragen.'), findsOneWidget);
    await tippen(t, find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    expect((schreibend(a).last.koerper as Map)['vni'], 1007);
  });

  testWidgets('403 vom Server: ruhiger Hinweis statt VXLAN-Liste, die Antraege bleiben', (t) async {
    await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/vxlans'] = (status: 403, json: {'error': 'Nur Technik/Präsident'}));
    expect(find.textContaining('Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('netz-13')), findsOneWidget);
    expect(find.byKey(const ValueKey('vx-5')), findsNothing);
    expect(find.text('Verbindung direkt anlegen'), findsNothing);
  });

  testWidgets('Unter «Mehr» handelt auch die Technik als Bewohner: nur eigene VXLANs, kein als_technik', (t) async {
    t.view.physicalSize = const Size(412, 6400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Mehr')));
    await t.pumpAndSettle();
    await tippen(t, find.byKey(const ValueKey('mehr-vxlan')));
    expect(a.anfragen.any((x) => x.pfad == '/api/isp/vxlans?nur=meine'), isTrue);
    expect(a.anfragen.any((x) => x.pfad == '/api/isp/vxlans/zustimmungen?nur=meine'), isTrue);
    expect(a.anfragen.any((x) => x.pfad == '/api/isp/vxlans' || x.pfad == '/api/isp/vxlans/zustimmungen'), isFalse);
    expect(find.text('Juro'), findsOneWidget);
    expect(find.text('Werkhof'), findsNothing);
    expect(find.text('Technik übernimmt'), findsNothing);
    expect(find.text('Bearbeiten (Technik)'), findsNothing);
    expect(find.text('Neu abgleichen'), findsNothing);
    expect(find.text('Wartet auf dich'), findsOneWidget);
    await tippen(t, find.text('Zustimmen'));
    expect(schreibend(a).single.koerper, {'adresse': '100.64.99.33', 'entscheid': 'ja'});
  });
}
