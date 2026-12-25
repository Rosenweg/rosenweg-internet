// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/attrappe_technik.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_technik_anschluss.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

/// Klappt «Weitere Angaben» im Formular auf, falls es zu ist.
Future<void> weitere(WidgetTester t) async {
  if (find.text('Notizen').evaluate().isNotEmpty) return;
  await t.ensureVisible(find.byKey(const ValueKey('tk-weitere-angaben')));
  await t.tap(find.byKey(const ValueKey('tk-weitere-angaben')));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  /// Die App nach der Anmeldung als Technik, Bereich «Technik», Seite «Anschlüsse» offen.
  Future<Attrappe> zeigen(WidgetTester t, {String? reiter = 'Anschlüsse', void Function(Attrappe a)? vorher}) async {
    // Handy-Anordnung und schmaler als die Tabelle der Listen (tkTabelleAb): die Karten stehen untereinander
    t.view.physicalSize = const Size(690, 4000);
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
    if (reiter != null) {
      await tkOeffnen(t, reiter);
    }
    return a;
  }

  Finder inKarte(String schluessel, String text) => find.descendant(of: find.byKey(ValueKey(schluessel)), matching: find.text(text));

  /// Eintrag einer Auswahl waehlen: Feld antippen, dann den Eintrag im aufgeklappten Menue.
  Future<void> waehlen(WidgetTester t, String feld, String eintrag) async {
    await t.tap(find.byKey(ValueKey(feld)));
    await t.pumpAndSettle();
    await t.tap(find.text(eintrag).last);
    await t.pumpAndSettle();
  }

  ({String methode, String pfad, Object? koerper}) letzte(Attrappe a, String methode) => a.anfragen.lastWhere((x) => x.methode == methode);

  test('Attrappe: ohne Rolle 403; Regeln des Servers fuer Anschluesse und Fix-IPs', () {
    final at = TechnikAttrappe();
    for (final (m, p) in [
      ('GET', '/api/isp/subscribers'),
      ('POST', '/api/isp/subscribers'),
      ('PUT', '/api/isp/subscribers/1'),
      ('DELETE', '/api/isp/subscribers/1'),
      ('GET', '/api/isp/subscribers/1/adressblock'),
      ('POST', '/api/isp/subscribers/1/reservierungen'),
      ('DELETE', '/api/isp/subscribers/1/reservierungen/21'),
      ('GET', '/api/isp/wohnungen-options'),
      ('GET', '/api/isp/unifi-options'),
      ('POST', '/api/isp/fixed-ips'),
      ('DELETE', '/api/isp/fixed-ips/5'),
    ]) {
      expect(at.anfrage(m, p, {}, darf: false)!.status, 403, reason: '$m $p');
    }
    // Was Bewohner selbst duerfen, gehoert nicht hierher; Fix-IPs lesen duerfen alle (nur eigene)
    expect(at.anfrage('GET', '/api/isp/subscribers/me', {}, darf: false), isNull);
    expect(at.anfrage('POST', '/api/isp/subscribers/me/1/reservierungen', {}, darf: true), isNull);
    expect((at.anfrage('GET', '/api/isp/fixed-ips', {}, darf: false)!.json as Map)['fixed_ips'], isEmpty);

    expect(at.anfrage('POST', '/api/isp/subscribers', {}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/subscribers', {'wohnung_id': 43}, darf: true)!.status, 409); // Objekt hat schon einen
    expect(at.anfrage('PUT', '/api/isp/subscribers/999', {'status': 'aktiv'}, darf: true)!.status, 404);
    expect(at.anfrage('DELETE', '/api/isp/subscribers/6', {}, darf: true)!.status, 409); // Geraet an allgemeinem Port
    expect(at.anfrage('POST', '/api/isp/subscribers/1/reservierungen', {'ip': '100.64.99.49', 'mac': '02:aa:00:00:00:99', 'bezeichnung': 'x'}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/subscribers/1/reservierungen', {'ip': '100.64.99.52', 'mac': 'd8:3a:dd:10:20:31', 'bezeichnung': 'x'}, darf: true)!.status, 409);
    expect(at.anfrage('DELETE', '/api/isp/subscribers/1/reservierungen/999', {}, darf: true)!.status, 404);
    expect(at.anfrage('POST', '/api/isp/fixed-ips', {'ip_address': '100.64.2.60', 'ip_typ': 'lan'}, darf: true)!.status, 400);
    // Abgleich mit UniFi geht nicht: «aktiv» faellt auf «geplant»
    at.syncFehler = true;
    final r = at.anfrage('PUT', '/api/isp/subscribers/9', {'status': 'aktiv'}, darf: true)!.json as Map;
    expect(r['status'], 'geplant');
    expect((r['unifi_sync'] as Map)['ok'], isFalse);
  });

  test('Daten lesen: Anschluesse mit Live-Zustand, Auswahllisten, Adressblock, Fix-IPs', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    final s = await api.tkAnschluesse();
    expect(s.map((x) => x.id), [6, 9, 1]);
    expect(s.last.wohnung, 'RW9-3.OG');
    expect(s.last.ort, 'sw-haus9 :12');
    expect(s.last.bandbreite, 'Down 1000 Up 1000');
    expect(s.last.eigenleistung, 450.0);
    expect(s.last.eigenleistungDatum, '2026-03-01');
    expect(s.last.live!.text, 'aktiv');
    expect(s.last.live!.details, 'Port verbunden · MAC 94:2a:6f:1c:3b:af (stimmt) · IP 100.64.99.50 (stimmt) · MAC-Filter aktiv');
    expect(s.first.live!.text, 'falsche MAC');
    expect(s.first.live!.details, 'Port verbunden · MAC 02:bb:00:00:00:01 (≠Soll) · MAC-Filter aktiv');
    expect(s.first.mac, '02:aa:00:00:00:06');
    expect(s[1].live, isNull);
    expect(s[1].ort, '—');
    expect(TkLive.aus({'checked': false, 'state': 'routeros'}), isNull);

    expect((await api.tkWohnungen()).first.titel, 'STWEG RW13 · 13.2.1');
    final u = await api.tkUnifiOptionen();
    expect(u.switches.map((x) => x.titel), ['r9-wohnungen (CRS309) (MikroTik)', 'sw-haus13 (USW-48)', 'sw-haus9 (USW-24)']);
    expect(u.switches.first.ports.first.titel, 'sfp1-uplink (Uplink) [aktiv 10G]');
    expect(u.switches.first.ports.first.uplink, isTrue);
    expect(u.switches.first.ports.last.titel, 'sfp6-9.EG.3 · Whg 9.EG.3 [aktiv 1G] — 99›br-haus9');
    expect(u.switches.last.ports.first.idx, '12');
    expect(u.switches.last.ports.first.titel, '12: Port 12 [GE]');
    expect(u.vlans.map((v) => v.wert), ['vlan:8', 'vlan:99', 'vlan:139', 'profile:pp-haus9']);
    expect(u.vlans.last.titel, 'Port-Profil: Wohnung Haus 9');

    final blk = (await api.tkAdressblock(1))!.adressblock!;
    expect(blk.netz, '100.64.99.48/28');
    expect(blk.adressen.map((x) => x.eigeneReservierung), [null, null, 21, null]);
    final ohne = (await api.tkAdressblock(6))!;
    expect(ohne.adressblock, isNull);
    expect(ohne.adressblockHinweis, 'Kein Adressblock zugeteilt');

    final f = await api.tkFixIps();
    expect(f.first.zugeordnet, 'Dienst: pmg');
    expect(f.last.zugeordnet, 'RW9-3.OG (STWEG RW9)');
    expect(const TkUnifiSync().ok, isTrue);
    expect(TkUnifiSync.aus({'ok': false, 'errors': [{'step': 'port_config', 'error': 'x'}]}).fehler, ['port_config: x']);
  });

  testWidgets('Liste der Anschluesse: Soll-Status, Live-Zustand, Angaben', (t) async {
    await zeigen(t);
    expect(find.text('Anschluss erfassen'), findsOneWidget);
    expect(find.byKey(const ValueKey('erschl-71')), findsNothing, reason: 'die Anträge stehen auf ihrer eigenen Seite');
    expect(inKarte('anschluss-1', 'RW9-3.OG'), findsOneWidget);
    expect(inKarte('anschluss-1', '#1 · STWEG RW9'), findsOneWidget);
    expect(inKarte('anschluss-1', 'aktiv'), findsNWidgets(2)); // Soll und Live
    expect(inKarte('anschluss-1', 'Port verbunden · MAC 94:2a:6f:1c:3b:af (stimmt) · IP 100.64.99.50 (stimmt) · MAC-Filter aktiv'), findsOneWidget);
    expect(inKarte('anschluss-1', 'sw-haus9 :12'), findsOneWidget);
    expect(inKarte('anschluss-1', 'Down 1000 Up 1000'), findsOneWidget);
    expect(inKarte('anschluss-1', 'CHF 450.00'), findsOneWidget);
    expect(inKarte('anschluss-6', 'falsche MAC'), findsOneWidget);
    expect(inKarte('anschluss-9', 'geplant'), findsOneWidget);
    expect(inKarte('anschluss-9', 'Bearbeiten'), findsOneWidget);
  });

  testWidgets('Anschluesse nicht ladbar: die Antraege bleiben stehen', (t) async {
    final a = await zeigen(t, reiter: 'Erschliessung', vorher: (a) => a.erzwungenImmer['GET /api/isp/subscribers'] = (status: 502, json: {'error': 'UniFi antwortet nicht'}));
    expect(find.byKey(const ValueKey('erschl-71')), findsOneWidget);
    await tkOeffnen(t, 'Anschlüsse');
    expect(find.text('Die Anschlüsse liessen sich nicht laden (UniFi antwortet nicht).'), findsOneWidget);
    a.erzwungenImmer.clear();
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.text('Die Anschlüsse liessen sich nicht laden (UniFi antwortet nicht).'), findsNothing);
    expect(find.byKey(const ValueKey('anschluss-1')), findsOneWidget);
  });

  testWidgets('Anschluss erfassen: Wohnung Pflicht, Switch/Port/VLAN aus UniFi, Rueckfrage nennt den Port', (t) async {
    final a = await zeigen(t);
    await t.tap(find.text('Anschluss erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Neuen Anschluss erfassen'), findsOneWidget);
    expect(find.text('Adressen: erst nach dem Anlegen des Anschlusses.'), findsOneWidget);
    // Selten Gebrauchtes steht zugeklappt unter «Weitere Angaben»
    expect(find.text('MAC (alt, sperrt die Dose)'), findsNothing);
    await weitere(t);
    expect(find.text('MAC (alt, sperrt die Dose)'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Bitte die Wohnung wählen.'), findsOneWidget);
    expect(a.anfragen.where((x) => x.methode == 'POST'), isEmpty);

    await waehlen(t, 'tk-wohnung', 'STWEG RW13 · 13.2.1');
    await waehlen(t, 'tk-switch', 'sw-haus13 (USW-48)');
    await waehlen(t, 'tk-port-sw-haus13', '7: Zivilschutz [GE]');
    await waehlen(t, 'tk-vlan', 'VLAN 139 — Haus 13');
    await t.enterText(find.widgetWithText(TextField, 'Down (Mbps)'), '500');
    await t.enterText(find.widgetWithText(TextField, 'Eigenleistung CHF'), '120,50');
    await t.enterText(find.widgetWithText(TextField, 'Datum'), '1.3.2026');
    await t.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Datum bitte als JJJJ-MM-TT.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Datum'), '2026-03-01');
    await t.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Anschluss anlegen?'), findsOneWidget);
    expect(find.text('STWEG RW13 · 13.2.1 · Status geplant'), findsOneWidget);
    expect(find.textContaining('Der Switch-Port sw-haus13 :7 wird sofort umgestellt'), findsOneWidget);
    // Abbrechen: nichts geht an den Server
    await t.tap(find.text('Abbrechen').last);
    await t.pumpAndSettle();
    expect(a.anfragen.where((x) => x.methode == 'POST'), isEmpty);
    await t.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    final p = letzte(a, 'POST');
    expect(p.pfad, '/api/isp/subscribers');
    expect(p.koerper, {
      'wohnung_id': 40, 'status': 'geplant', 'anschluss_typ': null, 'switch_name': 'sw-haus13', 'switch_port': '7', 'vlan': 139, 'port_profile_id': null,
      'fixed_ip': null, 'mac_dot1x': null, 'bandbreite_down_mbps': 500, 'bandbreite_up_mbps': null, 'eigenleistung_chf': 120.5, 'eigenleistung_datum': '2026-03-01',
      'gastnetz': false, 'notizen': null,
    });
    expect(find.text('Neuen Anschluss erfassen'), findsNothing);
    expect(inKarte('anschluss-10', '13.2.1'), findsOneWidget);
    // Der Antrag auf Erschliessung zeigt jetzt auf den neuen Anschluss
    await tkOeffnen(t, 'Erschliessung');
    expect(inKarte('erschl-71', 'Anschluss #10 besteht schon (geplant). Bitte öffnen und aktiv setzen.'), findsOneWidget);
  });

  testWidgets('Aus dem Antrag: Formular vorbelegt; geht der Abgleich mit UniFi nicht, sagt die App es', (t) async {
    final a = await zeigen(t, reiter: 'Erschliessung');
    await t.tap(inKarte('erschl-71', 'Anschluss anlegen …'));
    await t.pumpAndSettle();
    expect(find.text('STWEG RW13 · 13.2.1'), findsOneWidget);
    expect(find.text('glasfaser'), findsWidgets); // im Formular und in der Karte des Antrags dahinter
    await waehlen(t, 'tk-status', 'aktiv');
    a.tk.syncFehler = true;
    await t.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Ohne Switch und Port wird am Netz nichts umgestellt.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Gespeichert, aber der Abgleich mit UniFi ist nicht vollständig'), findsOneWidget);
    expect(find.textContaining('• port_config: Switch nicht erreichbar'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    final k = letzte(a, 'POST').koerper as Map;
    expect(k['wohnung_id'], 40);
    expect(k['anschluss_typ'], 'glasfaser');
    expect(k['status'], 'aktiv');
    await tkOeffnen(t, 'Anschlüsse');
    expect(inKarte('anschluss-10', 'geplant'), findsOneWidget);
    // «Öffnen und aktiv setzen» fuehrt in denselben Anschluss
    await tkOeffnen(t, 'Erschliessung');
    await t.tap(inKarte('erschl-71', 'Öffnen und aktiv setzen …'));
    await t.pumpAndSettle();
    expect(find.text('Anschluss bearbeiten'), findsOneWidget);
    expect(find.text('STWEG RW13 · 13.2.1'), findsOneWidget);
  });

  testWidgets('Anschluss bearbeiten: Adressblock mit reservieren und loesen; alte Felder nur ohne Block', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte('anschluss-1', 'Bearbeiten'));
    await t.pumpAndSettle();
    expect(find.text('Anschluss bearbeiten'), findsOneWidget);
    expect(find.text('Adressen · 100.64.99.48/28 (VLAN 99)'), findsOneWidget);
    expect(find.text('MAC (alt, sperrt die Dose)'), findsNothing);
    expect(find.text('Die Wohnung eines bestehenden Anschlusses bleibt, wie sie ist.'), findsOneWidget);
    Finder zeile(String ip, String knopf) => find.descendant(of: find.byKey(ValueKey('tk-adresse-$ip')), matching: find.text(knopf));
    expect(zeile('100.64.99.49', 'eintragen'), findsNothing); // Technik
    expect(zeile('100.64.99.50', 'eintragen'), findsOneWidget); // laufendes Geraet festhalten
    expect(zeile('100.64.99.51', 'entfernen'), findsOneWidget);

    await t.tap(zeile('100.64.99.52', 'eintragen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät eintragen'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'MAC-Adresse des Geräts'), '02-AA-00-00-00-99');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Kamera');
    await t.tap(find.widgetWithText(FilledButton, 'Eintragen'));
    await t.pumpAndSettle();
    final p = letzte(a, 'POST');
    expect(p.pfad, '/api/isp/subscribers/1/reservierungen');
    expect(p.koerper, {'ip': '100.64.99.52', 'mac': '02:aa:00:00:00:99', 'bezeichnung': 'Kamera'});
    expect(zeile('100.64.99.52', 'entfernen'), findsOneWidget);

    await t.tap(zeile('100.64.99.51', 'entfernen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät entfernen?'), findsOneWidget);
    expect(find.text('Das Gerät verliert seine feste Adresse (UniFi).'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Gerät entfernen'));
    await t.pumpAndSettle();
    expect(letzte(a, 'DELETE').pfad, '/api/isp/subscribers/1/reservierungen/21');
    expect(zeile('100.64.99.51', 'eintragen'), findsOneWidget);

    // Gastnetz zuschalten und speichern: die alten Felder bleiben unberuehrt
    await weitere(t);
    await t.tap(find.byKey(const ValueKey('tk-gastnetz')));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Anschluss speichern?'), findsOneWidget);
    expect(find.textContaining('Der Switch-Port sw-haus9 :12 wird sofort umgestellt'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Speichern').last);
    await t.pumpAndSettle();
    final put = letzte(a, 'PUT');
    expect(put.pfad, '/api/isp/subscribers/1');
    final k = put.koerper as Map;
    expect(k.containsKey('fixed_ip'), isFalse);
    expect(k.containsKey('mac_dot1x'), isFalse);
    expect(k['gastnetz'], isTrue);
    expect(k['eigenleistung_chf'], 450.0);
    expect(k['eigenleistung_datum'], '2026-03-01');
    expect(k['bandbreite_down_mbps'], 1000);
    expect(k['vlan'], 99);
    expect(find.text('Anschluss bearbeiten'), findsNothing);

    // Anschluss ohne Adressblock: MAC und fixe IP wie frueher
    await t.tap(inKarte('anschluss-6', 'Bearbeiten'));
    await t.pumpAndSettle();
    expect(find.text('Kein Adressblock zugeteilt — feste Adresse unten (alt).'), findsOneWidget);
    // dort steht schon etwas: «Weitere Angaben» ist gleich offen
    expect(t.widget<TextField>(find.widgetWithText(TextField, 'MAC (alt, sperrt die Dose)')).controller!.text, '02:aa:00:00:00:06');
    expect(t.widget<TextField>(find.widgetWithText(TextField, 'Feste Adresse (optional)')).controller!.text, '100.64.139.200');
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
  });

  testWidgets('Anschluss loeschen: Rueckfrage mit Folgen; der Server lehnt ab, solange Geraete daran haengen', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte('anschluss-6', 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Anschluss löschen?'), findsOneWidget);
    expect(find.text('Gemeinschaftsraum 13 (STWEG RW13) · sw-haus13 :8'), findsOneWidget);
    expect(find.text('Der Switch-Port wird zurückgestellt (UniFi/MikroTik).'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(a.anfragen.where((x) => x.methode == 'DELETE'), isEmpty);
    await t.tap(inKarte('anschluss-6', 'Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(find.textContaining('zuerst dort entziehen'), findsOneWidget);
    expect(find.byKey(const ValueKey('anschluss-6')), findsOneWidget);
    await t.tap(inKarte('anschluss-9', 'Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(letzte(a, 'DELETE').pfad, '/api/isp/subscribers/9');
    expect(find.byKey(const ValueKey('anschluss-9')), findsNothing);
  });

  testWidgets('Fix-IPs: Liste, erfassen (Wohnung oder Dienst), loeschen; 403 als Hinweis', (t) async {
    final a = await zeigen(t, reiter: 'Feste Adressen (Fix-IP)');
    expect(inKarte('fixip-5', '100.64.2.50'), findsOneWidget);
    expect(inKarte('fixip-5', 'Dienst: pmg'), findsOneWidget);
    expect(inKarte('fixip-5', 'pmg.beispiel.example'), findsOneWidget);
    expect(inKarte('fixip-6', 'RW9-3.OG (STWEG RW9)'), findsOneWidget);
    expect(inKarte('fixip-6', 'public_v4'), findsOneWidget);

    await t.tap(find.text('Feste Adresse erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Eines von beiden: Wohnung wählen oder den Namen des Dienstes eintragen.'), findsOneWidget);
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.text('ip_address + ip_typ Pflicht'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'IP-Adresse *'), '100.64.2.60');
    await t.enterText(find.widgetWithText(TextField, 'ODER Name des Dienstes (pmg, traefik …)'), 'traefik');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    final p = letzte(a, 'POST');
    expect(p.pfad, '/api/isp/fixed-ips');
    expect(p.koerper, {'ip_address': '100.64.2.60', 'ip_typ': 'lan', 'wohnung_id': null, 'service_name': 'traefik', 'hostname': null, 'mac_address': null, 'zweck': null});
    expect(inKarte('fixip-7', 'Dienst: traefik'), findsOneWidget);

    await t.tap(inKarte('fixip-6', 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Feste Adresse löschen?'), findsOneWidget);
    expect(find.text('203.0.113.9 (public_v4) · RW9-3.OG (STWEG RW9)'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(letzte(a, 'DELETE').pfad, '/api/isp/fixed-ips/6');
    expect(find.byKey(const ValueKey('fixip-6')), findsNothing);
  });

  testWidgets('Fix-IPs: 403 vom Server als ruhiger Hinweis', (t) async {
    await zeigen(t, vorher: (a) => a.erzwungenImmer['GET /api/isp/fixed-ips'] = (status: 403, json: {'error': 'Nur Technik/Präsident'}), reiter: 'Feste Adressen (Fix-IP)');
    expect(find.textContaining('Keine Berechtigung'), findsOneWidget);
    expect(find.text('Feste Adresse erfassen'), findsNothing);
  });
}
