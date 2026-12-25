// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

/// Technik-Reiter «Routing»: Reverse-Proxy-Routen und Umleitungen aller.
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher, bool technik = true}) async {
    t.view.physicalSize = const Size(800, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = technik;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    if (!technik) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await tkOeffnen(t, 'Eigene Webadresse (Reverse-Proxy)');
    return a;
  }

  Finder inRoute(int id, String text) => find.descendant(of: find.byKey(ValueKey('route-$id')), matching: find.text(text));
  Finder inUmleitung(int id, String text) => find.descendant(of: find.byKey(ValueKey('umleitung-$id')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) =>
      a.anfragen.where((x) => x.methode != 'GET' && (x.pfad.startsWith('/api/isp/reverse-proxy') || x.pfad.startsWith('/api/isp/redirects')));

  testWidgets('Liste: Routen und Umleitungen aller, mit Stand und Besitzer', (t) async {
    final a = await zeigen(t);
    expect(inRoute(71, 'tool.rosenweg4303.example'), findsOneWidget);
    expect(inRoute(71, '› http://10.0.9.20:8080'), findsOneWidget);
    expect(inRoute(71, 'technik@example.org · 120/min'), findsOneWidget);
    expect(inRoute(71, 'mit Anmeldung'), findsOneWidget);
    expect(inRoute(71, 'Bewilligen'), findsNothing);
    // wartet auf die Freigabe der Technik
    expect(inRoute(72, 'wartet auf die Technik'), findsOneWidget);
    expect(inRoute(72, 'aus'), findsOneWidget);
    expect(inRoute(72, 'erika.muster@example.org · RW9-3.OG'), findsOneWidget);
    expect(inRoute(72, 'DNS ok — Backend wartet auf Admin-Freigabe'), findsOneWidget);
    expect(inRoute(72, 'Bewilligen'), findsOneWidget);
    // TCP-Route ohne Besitzer
    expect(inRoute(73, 'TCP-SNI'), findsOneWidget);
    expect(inRoute(73, 'imaps'), findsOneWidget);
    expect(inRoute(73, 'System'), findsOneWidget);
    expect(inRoute(73, 'TLS'), findsNothing);
    expect(inUmleitung(81, 'alt.beispiel.example › https://www.beispiel.example/neu'), findsOneWidget);
    expect(inUmleitung(81, '301'), findsOneWidget);
    expect(inUmleitung(81, 'Bewilligen'), findsNothing);
    expect(inUmleitung(82, 'kurz.verein.example/los › https://verein.example/anmeldung'), findsOneWidget);
    expect(inUmleitung(82, 'Pfad bleibt'), findsOneWidget);
    expect(inUmleitung(82, 'DNS wird geprüft'), findsOneWidget);
    expect(inUmleitung(82, 'Bewilligen'), findsOneWidget);
    expect(schreibend(a), isEmpty);
  });

  testWidgets('Route genehmigen: Rueckfrage sagt, was passiert; erst dann aktiv', (t) async {
    final a = await zeigen(t);
    await tippen(t, inRoute(72, 'Bewilligen'));
    expect(find.text('Webadresse bewilligen?'), findsOneWidget);
    expect(find.textContaining('Der Edge leitet nas.haus9.example ab sofort an dieses Ziel (Backend)'), findsOneWidget);
    expect(find.textContaining('Ohne Anmeldung am Edge ist das Ziel für alle erreichbar'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    await tippen(t, inRoute(72, 'Bewilligen'));
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen').last);
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'PUT');
    expect(schreibend(a).single.pfad, '/api/isp/reverse-proxy/72');
    expect(schreibend(a).single.koerper, {'approval_status': 'approved', 'active': true});
    expect(inRoute(72, 'wartet auf die Technik'), findsNothing);
    expect(inRoute(72, 'aus'), findsNothing);
    expect(inRoute(72, 'Bewilligen'), findsNothing);
  });

  testWidgets('Route anlegen und bearbeiten: Felder wie im Web, TCP ohne Anmeldung und Strip-Prefix', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Webadresse anlegen'));
    expect(find.text('Webadresse anlegen (Reverse-Proxy)'), findsOneWidget);
    await tippen(t, find.text('Speichern'));
    expect(find.text('Webadresse und Ziel sind Pflicht.'), findsOneWidget);
    expect(schreibend(a), isEmpty);
    await t.enterText(find.byKey(const ValueKey('rp-host')), 'Wiki.Rosenweg4303.example');
    await t.enterText(find.byKey(const ValueKey('rp-be')), 'http://10.0.9.40:3000');
    // Pflichtfelder stehen oben; der Rest liegt zugeklappt unter «Weitere Angaben»
    expect(find.byKey(const ValueKey('rp-strip')), findsNothing);
    await tippen(t, find.text('Weitere Angaben'));
    await t.enterText(find.byKey(const ValueKey('rp-strip')), '/wiki');
    await t.enterText(find.byKey(const ValueKey('rp-rate')), '60');
    await tippen(t, find.text('Anmeldung mit dem Rosenweg-Konto (authentik, nur HTTP)'));
    await tippen(t, find.text('Speichern'));
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.koerper, {
      'protocol': 'http', 'entry_point': 'websecure', 'hostname': 'Wiki.Rosenweg4303.example', 'backend_url': 'http://10.0.9.40:3000', 'owner_email': null,
      'ssl': true, 'auth_required': true, 'active': true, 'preserve_host': true, 'cert_resolver': 'cf', 'read_timeout_s': 0, 'strip_prefix': '/wiki',
      'rate_limit_per_min': 60, 'notizen': null,
    });
    expect(find.text('Webadresse anlegen (Reverse-Proxy)'), findsNothing);
    expect(find.text('wiki.rosenweg4303.example'), findsOneWidget);

    // Bearbeiten: die Werte stehen da; TCP schaltet Anmeldung und Strip-Prefix ab
    await tippen(t, inRoute(71, 'Bearbeiten'));
    expect(find.text('Webadresse bearbeiten (Reverse-Proxy)'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('rp-host'))).controller!.text, 'tool.rosenweg4303.example');
    // weicht etwas von der Vorgabe ab (hier die Grenze je Minute), ist der Teil schon aufgeklappt
    expect(t.widget<TextField>(find.byKey(const ValueKey('rp-rate'))).controller!.text, '120');
    await tippen(t, find.byKey(const ValueKey('rp-proto')));
    await t.tap(find.text('TCP SNI-Passthrough (Mail/IMAPS)').last);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const ValueKey('rp-strip'))).enabled, isFalse);
    await tippen(t, find.text('Speichern'));
    final put = schreibend(a).last;
    expect(put.methode, 'PUT');
    expect(put.pfad, '/api/isp/reverse-proxy/71');
    expect((put.koerper as Map)['protocol'], 'tcp_sni');
    expect((put.koerper as Map)['auth_required'], isFalse);
    expect((put.koerper as Map)['strip_prefix'], isNull);
    expect((put.koerper as Map)['entry_point'], 'websecure');
    expect(inRoute(71, 'TCP-SNI'), findsOneWidget);
    expect(inRoute(71, 'mit Anmeldung'), findsNothing);
  });

  testWidgets('Fehler des Servers bleibt im Formular; Route loeschen fragt nach', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Webadresse anlegen'));
    await t.enterText(find.byKey(const ValueKey('rp-host')), 'tool.rosenweg4303.example');
    await t.enterText(find.byKey(const ValueKey('rp-be')), 'http://10.0.9.41:80');
    await tippen(t, find.text('Speichern'));
    expect(find.text('Hostname bereits vergeben'), findsOneWidget);
    expect(find.text('Webadresse anlegen (Reverse-Proxy)'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();

    await tippen(t, inRoute(71, 'Löschen'));
    expect(find.text('Webadresse löschen?'), findsOneWidget);
    expect(find.textContaining('Sie ist aktiv: tool.rosenweg4303.example ist danach über den Edge nicht mehr erreichbar.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen').last);
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/reverse-proxy/71');
    expect(find.byKey(const ValueKey('route-71')), findsNothing);
  });

  testWidgets('Umleitung anlegen, genehmigen (mit Hinweis, wenn der Server sie nicht uebernimmt) und loeschen', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Weiterleitung anlegen'));
    expect(find.text('Webadresse weiterleiten (Umleitung)'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('rd-host')), 'umzug.verein.example');
    await t.enterText(find.byKey(const ValueKey('rd-target')), 'verein.example');
    await tippen(t, find.text('Speichern'));
    expect(find.text('Ziel muss eine http(s)-URL sein'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('rd-target')), 'https://verein.example/neu');
    await tippen(t, find.text('Pfad beibehalten'));
    await tippen(t, find.text('Speichern'));
    expect(schreibend(a).last.koerper, {
      'source_host': 'umzug.verein.example', 'source_path': '/', 'target_url': 'https://verein.example/neu', 'http_code': 301, 'preserve_path': true, 'owner_email': null,
    });
    // auch fuer die Technik entscheidet die DNS-Pruefung: die neue Umleitung wartet
    expect(inUmleitung(90, 'DNS wird geprüft'), findsOneWidget);

    a.erzwungen['PUT /api/isp/redirects/90'] = (status: 200, json: {'id': 90, 'approval_status': 'pending_dns'});
    await tippen(t, inUmleitung(90, 'Bewilligen'));
    expect(find.text('Weiterleitung bewilligen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen').last);
    await t.pumpAndSettle();
    expect(find.text('Der Server hat die Bewilligung noch nicht übernommen (Stand: DNS wird geprüft).'), findsOneWidget);

    await tippen(t, inUmleitung(90, 'Bewilligen'));
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen').last);
    await t.pumpAndSettle();
    expect(schreibend(a).last.koerper, {'approval_status': 'approved', 'active': true});
    expect(inUmleitung(90, 'DNS wird geprüft'), findsNothing);
    expect(inUmleitung(90, 'Bewilligen'), findsNothing);

    await tippen(t, inUmleitung(81, 'Löschen'));
    expect(find.text('Weiterleitung löschen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen').last);
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/redirects/81');
    expect(find.byKey(const ValueKey('umleitung-81')), findsNothing);
  });

  testWidgets('403 und fehlende Rolle: ruhiger Hinweis statt Liste', (t) async {
    // Die Rolle wurde eben entzogen: der Server gibt auf dem Pfad nur noch die eigenen Eintraege (is_admin: false).
    final a = await zeigen(t, vorher: (a) => a.erzwungenImmer['GET /api/isp/reverse-proxy'] = (status: 200, json: {'routes': <Object>[], 'is_admin': false}));
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.text('Webadresse anlegen'), findsNothing);
    expect(find.byKey(const ValueKey('route-71')), findsNothing);
    a.erzwungenImmer.clear();
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-71')), findsOneWidget);
  });

  testWidgets('Bewohner sieht weder den Bereich Technik noch den Reiter Routing', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Eigene Webadresse (Reverse-Proxy)'), findsNothing);
    expect(a.anfragen.any((x) => x.pfad == '/api/isp/redirects'), isFalse);
  });
}
