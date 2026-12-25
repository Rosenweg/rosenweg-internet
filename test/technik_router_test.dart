// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Technik-Reiter «Router-LXCs»: Usernetz-Router je Client-VLAN und das IPv6-Verzeichnis.
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = const Size(800, 5000);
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
    await t.ensureVisible(find.text('Router für eigene Netze (Usernetz-Router)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Router für eigene Netze (Usernetz-Router)'));
    await t.pumpAndSettle();
    return a;
  }

  Finder inRouter(int id, String text) => find.descendant(of: find.byKey(ValueKey('router-$id')), matching: find.text(text));
  Finder inPraefix(String praefix, String text) => find.descendant(of: find.byKey(ValueKey('v6p-$praefix')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/client-vlan-routers'));

  const haus11 = <String, dynamic>{
    'id': 9, 'client_vlan_id': 119, 'art': 'lxc', 'routeros_switch': null, 'lxc_id': 219, 'bezeichnung': 'Haus 11', 'active': true,
    'pve_host': null, 'mgmt_ip': null, 'upstream_gateway': null, 'notizen': null,
  };

  testWidgets('Liste: Geraet, Zustand im Cluster, Antraege; dazu das IPv6-Verzeichnis', (t) async {
    final a = await zeigen(t);
    expect(inRouter(1, 'Client-VLAN 99 · Haus 9'), findsOneWidget);
    expect(inRouter(1, 'RouterOS r9-wohnungen'), findsOneWidget);
    expect(inRouter(1, 'läuft'), findsOneWidget);
    expect(inRouter(1, '2 eigene Netze eingerichtet'), findsOneWidget);
    expect(inRouter(1, 'Mgmt-IP 100.64.99.1 · Upstream-GW 10.0.99.1'), findsOneWidget);
    expect(inRouter(1, '1 Antrag'), findsOneWidget);
    expect(inRouter(1, 'aktiv'), findsOneWidget);
    expect(inRouter(1, 'Anlegen'), findsNothing);
    expect(inRouter(2, 'CT 213'), findsOneWidget);
    expect(inRouter(2, 'pve2'), findsOneWidget);
    expect(inRouter(2, 'läuft'), findsOneWidget);
    expect(inRouter(2, '1 Antrag · PVE-Host pve2'), findsOneWidget);
    expect(inRouter(2, 'Umzug auf RouterOS geplant'), findsOneWidget);
    expect(inRouter(2, 'Anlegen'), findsNothing);
    // der CT fehlt im Cluster: er laesst sich anlegen
    expect(inRouter(3, 'fehlt'), findsOneWidget);
    expect(inRouter(3, 'nicht aktiv'), findsOneWidget);
    expect(inRouter(3, '0 Anträge'), findsOneWidget);
    expect(inRouter(3, 'Anlegen'), findsOneWidget);

    expect(find.text('IPv6-Verzeichnis 2a02:16a:1400:f000::/52'), findsOneWidget);
    expect(inPraefix('2a02:16a:1400:f000::/60', 'Kooperation (RK) · — · 0 eigene Netze'), findsOneWidget);
    expect(inPraefix('2a02:16a:1400:f000::/60', 'Kooperation'), findsOneWidget);
    expect(inPraefix('2a02:16a:1400:f090::/60', 'Router für eigene Netze · RouterOS r9-wohnungen · Haus 9 · 2 eigene Netze'), findsOneWidget);
    expect(inPraefix('2a02:16a:1400:f090::/60', '1.12.2026 · technik@example.org'), findsOneWidget);
    expect(inPraefix('2a02:16a:1400:f900::/60', 'eigener Router · RW9-3.OG · via 2a02:16a:1400:9::1234 · 0 eigene Netze'), findsOneWidget);
    expect(schreibend(a), isEmpty);
  });

  testWidgets('Router-CT anlegen: Rueckfrage sagt, was im Cluster passiert; danach Ergebnis mit Init-Script', (t) async {
    final a = await zeigen(t);
    await tippen(t, inRouter(3, 'Anlegen'));
    expect(find.text('Router-CT anlegen?'), findsOneWidget);
    expect(find.text('CT 218 für Client-VLAN 118'), findsOneWidget);
    expect(find.textContaining('über die PVE-API im Cluster angelegt und gestartet'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await tippen(t, inRouter(3, 'Anlegen'));
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.pfad, '/api/isp/client-vlan-routers/3/bootstrap');
    expect(find.text('Ergebnis: Router-CTs anlegen'), findsOneWidget);
    expect(find.text('1 neu angelegt · 0 existierten schon · 0 fehlgeschlagen'), findsOneWidget);
    expect(find.text('✓ CT 218 auf pve3 (router-vlan118)'), findsOneWidget);
    expect(find.textContaining('apt-get install -y -q dnsmasq nftables iproute2'), findsOneWidget);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inRouter(3, 'läuft'), findsOneWidget);
    expect(inRouter(3, 'Anlegen'), findsNothing);
  });

  testWidgets('Fehlende anlegen: bestehende bleiben, Fehler des Servers wird gezeigt', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.router.add({...haus11}));
    a.tk.bootstrapFehler = 'Keine PVE-Nodes online';
    await tippen(t, find.text('Fehlende anlegen'));
    expect(find.text('Fehlende Router-CTs anlegen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Keine PVE-Nodes online'), findsOneWidget);
    expect(find.text('Ergebnis: Router-CTs anlegen'), findsNothing);

    a.tk.bootstrapFehler = null;
    await tippen(t, find.text('Fehlende anlegen'));
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/client-vlan-routers/bootstrap-all');
    expect(find.text('1 neu angelegt · 1 existierten schon · 0 fehlgeschlagen'), findsOneWidget);
    expect(find.text('⚪ CT 213 auf pve2 (router-vlan139) — existiert schon'), findsOneWidget);
    expect(find.text('✓ CT 219 auf pve1 (router-vlan119)'), findsOneWidget);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inRouter(9, 'läuft'), findsOneWidget);
    // der Router ausser Betrieb wird nicht angelegt
    expect(inRouter(3, 'fehlt'), findsOneWidget);
  });

  testWidgets('Router hinterlegen und aendern: Felder wie im Web, Fehler des Servers bleibt im Formular', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Router erfassen'));
    expect(find.text('Router für eigene Netze anlegen (Usernetz-Router)'), findsOneWidget);
    await tippen(t, find.text('Speichern'));
    expect(find.text('Client-VLAN-ID und LXC-ID sind Pflicht.'), findsOneWidget);
    expect(schreibend(a), isEmpty);
    await t.enterText(find.byKey(const ValueKey('cvr-vlan')), '119');
    await t.enterText(find.byKey(const ValueKey('cvr-name')), 'Haus 11');
    await t.enterText(find.byKey(const ValueKey('cvr-lxc')), '219');
    await tippen(t, find.text('Speichern'));
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.koerper, {
      'client_vlan_id': 119, 'bezeichnung': 'Haus 11', 'art': 'lxc', 'routeros_switch': null, 'lxc_id': 219, 'pve_host': null, 'mgmt_ip': null,
      'upstream_gateway': null, 'notizen': null, 'active': true,
    });
    expect(inRouter(4, 'Client-VLAN 119 · Haus 11'), findsOneWidget);
    expect(inRouter(4, 'fehlt'), findsOneWidget);

    // Geraet wechseln geht nicht, solange Netze auf dem Router laufen: der Satz des Servers bleibt stehen
    await tippen(t, inRouter(2, 'Bearbeiten'));
    expect(find.text('Router für eigene Netze bearbeiten (Usernetz-Router)'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('cvr-lxc'))).controller!.text, '213');
    await tippen(t, find.byKey(const ValueKey('cvr-art')));
    await t.tap(find.text('MikroTik RouterOS (z. B. CRS309)').last);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cvr-lxc')), findsNothing);
    await tippen(t, find.text('Speichern'));
    expect(find.text('Client-VLAN-ID und RouterOS-Gerät sind Pflicht.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('cvr-ros')), 'r13-wohnungen');
    await tippen(t, find.text('Speichern'));
    expect((schreibend(a).last.koerper as Map)['lxc_id'], isNull);
    expect(find.text('Router hat 1 ausgerollte Usernetze — Gerät erst nach dem Umzug wechseln'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(inRouter(2, 'CT 213'), findsOneWidget);

    await tippen(t, inRouter(3, 'Bearbeiten'));
    await t.enterText(find.byKey(const ValueKey('cvr-mgmt')), '100.64.118.1');
    await tippen(t, find.text('Speichern'));
    expect(schreibend(a).last.methode, 'PUT');
    expect(schreibend(a).last.pfad, '/api/isp/client-vlan-routers/3');
    expect((schreibend(a).last.koerper as Map)['mgmt_ip'], '100.64.118.1');
    expect((schreibend(a).last.koerper as Map)['active'], isFalse);
    expect(inRouter(3, 'Mgmt-IP 100.64.118.1 · Upstream-GW —'), findsOneWidget);
  });

  testWidgets('Loeschen fragt nach; ein Router mit Netzen bleibt (Regel des Servers)', (t) async {
    final a = await zeigen(t);
    await tippen(t, inRouter(2, 'Löschen'));
    expect(find.text('Router-Eintrag löschen?'), findsOneWidget);
    expect(find.textContaining('der Router selbst (CT bzw. RouterOS-Gerät) wird nicht angefasst'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Router wird noch von 1 aktiven Antraegen benutzt — erst neu zuweisen'), findsOneWidget);
    expect(find.byKey(const ValueKey('router-2')), findsOneWidget);

    await tippen(t, inRouter(3, 'Löschen'));
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/client-vlan-routers/3');
    expect(find.byKey(const ValueKey('router-3')), findsNothing);
  });

  testWidgets('Cluster nicht abfragbar: Hinweis, Zustand der CTs fehlt', (t) async {
    await zeigen(t, vorher: (a) => a.tk.pveFehler = 'PVE_API_TOKEN fehlt');
    expect(find.textContaining('Der PVE-Cluster liess sich nicht abfragen (PVE_API_TOKEN fehlt).'), findsOneWidget);
    expect(inRouter(2, 'läuft'), findsNothing);
    expect(inRouter(2, 'pve2'), findsNothing);
    expect(inRouter(1, 'läuft'), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage der Router', (t) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Router für eigene Netze (Usernetz-Router)'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad.startsWith('/api/isp/client-vlan-routers') || x.pfad == '/api/isp/ipv6-praefixe'), isEmpty);
  });

  testWidgets('403 vom Server: ruhiger Hinweis; Verzeichnis nicht ladbar: die Router bleiben', (t) async {
    final a = await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/client-vlan-routers'] = (status: 403, json: {'error': 'Nur Admin'}));
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('router-1')), findsNothing);
    expect(find.text('Fehlende anlegen'), findsNothing);
    a.erzwungen['GET /api/isp/ipv6-praefixe'] = (status: 500, json: {'error': 'Datenbank nicht erreichbar'});
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('router-1')), findsOneWidget);
    expect(find.text('Das Verzeichnis liess sich nicht laden.'), findsOneWidget);
  });
}
