// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/attrappe_web.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_web.dart';
import 'package:rosenweg_internet/seiten/mail_relay.dart';
import 'package:rosenweg_internet/seiten/netz.dart';
import 'package:rosenweg_internet/seiten/web_routing.dart';

/// Transport nur fuer diese Tests: bedient allein die [WebAttrappe] und merkt sich die Anfragen.
class _Leitung implements Transport {
  final web = WebAttrappe();
  final anfragen = <({String methode, String pfad, Object? koerper})>[];
  final erzwungen = <String, ApiAntwort>{};

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add((methode: methode, pfad: pfad, koerper: koerper));
    final z = erzwungen.remove('$methode $pfad');
    if (z != null) return z;
    return web.anfrage(methode, pfad, koerper is Map ? koerper : const {}) ?? (status: 404, json: {'error': 'Nicht gefunden: $methode $pfad'});
  }

  ({String methode, String pfad, Object? koerper}) letzte(String methode) => anfragen.lastWhere((a) => a.methode == methode);
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<_Leitung> zeigen(WidgetTester t, Widget Function(IspApi) seite, {_Leitung? leitung, Size groesse = const Size(412, 3000)}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final l = leitung ?? _Leitung();
    await t.pumpWidget(MaterialApp(home: seite(IspApi(RosenwegApi(l)))));
    await t.pumpAndSettle();
    return l;
  }

  Widget routing(IspApi api) => WebRoutingSeite(api: api);
  Widget relays(IspApi api) => MailRelaySeite(api: api);
  Finder inKarte(String schluessel, String text) => find.descendant(of: find.byKey(ValueKey(schluessel)), matching: find.text(text));
  Finder feld(String label) => find.widgetWithText(TextField, label);

  group('Regeln wie der Server', () {
    test('Hostname, Pfad, Ziel-URL, Mail-Ziel, Port', () {
      for (final gut in ['cloud.beispiel.ch', '*.beispiel.ch', 'a-b.c9.example', 'xn--mller-kva.ch']) {
        expect(hostnameGueltig(gut), isTrue, reason: gut);
      }
      for (final schlecht in ['', 'beispiel', 'Cloud.beispiel.ch', '-a.beispiel.ch', 'a..ch', 'a.beispiel.c', 'a b.ch', 'a.b.c3', 'cloud.beispiel.ch/', 'müller.ch', '${'a' * 64}.ch']) {
        expect(hostnameGueltig(schlecht), isFalse, reason: schlecht);
      }
      expect(pfadGueltig('/'), isTrue);
      expect(pfadGueltig('/alte-seite/x_1.html~'), isTrue);
      expect(pfadGueltig('alte-seite'), isFalse);
      expect(pfadGueltig('/a b'), isFalse);
      expect(pfadGueltig('/a?b=1'), isFalse);
      expect(zielUrlGueltig('https://www.beispiel.ch/neu'), isTrue);
      expect(zielUrlGueltig('http://192.168.1.10:8080'), isTrue);
      expect(zielUrlGueltig('ftp://beispiel.ch'), isFalse);
      expect(zielUrlGueltig('www.beispiel.ch'), isFalse);
      expect(zielUrlGueltig('https://'), isFalse);
      expect(mailNameGueltig('*.beispiel.ch'), isFalse);
      expect(mailNameGueltig('beispiel.ch'), isTrue);
      expect(mailZielGueltig('Mail.Beispiel.ch'), isTrue);
      expect(mailZielGueltig('10.0.5.10'), isTrue);
      expect(mailZielGueltig('2001:db8::10'), isTrue);
      expect(mailZielGueltig('10.0.5'), isFalse);
      expect(mailZielGueltig('10.0.5.256'), isFalse);
      expect(mailZielGueltig('mail_server'), isFalse);
      expect(portGueltig(1), isTrue);
      expect(portGueltig(65535), isTrue);
      expect(portGueltig(0), isFalse);
      expect(portGueltig(65536), isFalse);
      expect(portGueltig(null), isFalse);
    });

    test('Der geheime DKIM-Schluessel kommt in den Datenklassen nicht vor', () async {
      final quelle = File('lib/daten_web.dart').readAsStringSync();
      expect(quelle, isNot(contains('private_key')));
      expect(quelle, isNot(contains('privateKey')));
      // Die Attrappe liefert das Feld wie der Server mit; gelesen werden nur die bekannten Felder.
      final l = _Leitung();
      final roh = (await l.senden('GET', '/api/isp/mail-relays')).json as Map;
      expect((roh['mail_relays'] as List).any((r) => (r as Map)['dkim_private_key'] == 'NUR-ATTRAPPE-GEHEIM-NIE-ZEIGEN'), isTrue);
      final liste = await IspApi(RosenwegApi(l)).mailRelays();
      expect(liste.map((m) => m.domain), ['muster-verein.example', 'haus9.example']);
      expect(liste.last.dkimSelector, 'default');
      expect(liste.last.eintraege.map((e) => e.zweck), ['DKIM', 'Return-Path']);
    });

    test('Fremde oeffentliche Routen: wie im Web als Anzeige dabei, als fremd gekennzeichnet', () async {
      final routen = await IspApi(RosenwegApi(_Leitung())).webRouten();
      expect(routen.map((r) => r.hostname), ['cloud.beispiel.example', 'nas.haus9.example', 'fremd.beispiel.example']);
      expect(routen.map((r) => r.fremd), [false, false, true]);
    });
  });

  testWidgets('Web-Routing: Liste zeigt Stand, Ziel und DNS-Anleitung; nur eigene Routen', (t) async {
    await zeigen(t, routing);
    expect(find.text('Web-Routing'), findsOneWidget);
    expect(find.textContaining('Eigene Webadresse: Ein Name im Internet'), findsOneWidget);
    expect(find.text('public.beispiel.example'), findsOneWidget); // CNAME-Ziel aus dns-info
    expect(inKarte('route-61', 'cloud.beispiel.example'), findsOneWidget);
    expect(inKarte('route-61', 'DNS prüft'), findsOneWidget);
    expect(inKarte('route-61', 'nur intern (über VPN) · verschlüsselt (https) · mit Anmeldung'), findsOneWidget);
    expect(inKarte('route-61', '› http://192.168.99.20:8080'), findsOneWidget);
    expect(inKarte('route-61', 'DNS zeigt noch nicht auf uns'), findsOneWidget);
    expect(inKarte('route-62', 'im Internet erreichbar · verschlüsselt (https)'), findsOneWidget);
    // fremde oeffentliche Route: nur Anzeige (wie im Web), ohne Ziel und ohne Knoepfe
    expect(inKarte('route-63', 'fremd.beispiel.example'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('route-63')), matching: find.textContaining('Fremd: gehört einer anderen Person')), findsOneWidget);
    expect(inKarte('route-63', 'Löschen'), findsNothing);
    expect(inKarte('route-63', 'DNS prüfen'), findsNothing);
    expect(inKarte('umleitung-64', 'alt.beispiel.example'), findsOneWidget);
    expect(inKarte('umleitung-64', 'aktiv'), findsOneWidget);
    expect(inKarte('umleitung-64', '› https://www.beispiel.example/neu'), findsOneWidget);
    expect(inKarte('umleitung-64', '301 dauerhaft'), findsOneWidget);
    expect(inKarte('umleitung-64', 'DNS prüfen'), findsNothing); // schon aktiv
    // die festen Adressen stehen zugeklappt bereit
    await t.tap(find.textContaining('Nur wenn kein CNAME möglich ist'));
    await t.pumpAndSettle();
    expect(find.text('A (IPv4-Adresse): 192.0.2.10'), findsOneWidget);
    expect(find.text('AAAA (IPv6-Adresse): 2001:db8::10'), findsOneWidget);
  });

  testWidgets('Web-Routing: Fehler beim Laden als ganzer Satz mit Nochmals', (t) async {
    final l = _Leitung()..erzwungen['GET /api/isp/reverse-proxy'] = (status: 500, json: {'error': 'Datenbank nicht erreichbar'});
    await zeigen(t, routing, leitung: l);
    expect(find.byType(FehlerAnzeige), findsOneWidget);
    expect(find.text('cloud.beispiel.example'), findsNothing);
  });

  testWidgets('Webadresse anlegen: Name vorab geprueft, klein gesendet, Internet als Vorgabe aus', (t) async {
    final l = await zeigen(t, routing);
    await t.tap(find.widgetWithText(FilledButton, 'Webadresse anlegen'));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Im Internet erreichbar')).value, isFalse);
    expect(t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Anmeldung verlangen')).value, isFalse);

    await t.tap(find.widgetWithText(FilledButton, 'Route anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte den Namen eintragen.'), findsOneWidget);
    expect(find.textContaining('Bitte das Ziel eintragen'), findsOneWidget);

    await t.enterText(feld('Name im Internet (Hostname)'), 'meine cloud');
    await t.enterText(feld('Ziel: Adresse Ihres Geräts (Backend-URL)'), 'http://192.168.99.30:8080');
    await t.tap(find.widgetWithText(FilledButton, 'Route anlegen'));
    await t.pumpAndSettle();
    expect(find.textContaining('kein gültiger Name'), findsOneWidget);
    expect(l.anfragen.where((a) => a.methode == 'POST'), isEmpty);

    // schon vergeben: der Satz des Servers steht im Formular
    await t.enterText(feld('Name im Internet (Hostname)'), 'cloud.beispiel.example');
    await t.tap(find.widgetWithText(FilledButton, 'Route anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Hostname bereits vergeben'), findsOneWidget);

    await t.enterText(feld('Name im Internet (Hostname)'), ' Neu.Beispiel.Example ');
    await t.tap(find.widgetWithText(FilledButton, 'Route anlegen'));
    await t.pumpAndSettle();
    final post = l.letzte('POST');
    expect(post.pfad, '/api/isp/reverse-proxy');
    expect(post.koerper, {'hostname': 'neu.beispiel.example', 'backend_url': 'http://192.168.99.30:8080', 'public': false, 'auth_required': false, 'notizen': null, 'owner_group': null});
    // zurueck in der Liste: neu geladen, mit Meldung; fuer Bewohner nie sofort aktiv
    expect(find.textContaining('Die Webadresse ist angelegt.'), findsOneWidget);
    final neu = find.ancestor(of: find.text('neu.beispiel.example'), matching: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('route-')));
    expect(find.descendant(of: neu, matching: find.text('DNS prüft')), findsOneWidget);
  });

  testWidgets('Webadresse anlegen: Schalter gehen als public und auth_required mit; DNS stimmt schon -> wartet auf die Technik', (t) async {
    final l = _Leitung()..web.dnsStimmt.add('foto.beispiel.example');
    await zeigen(t, routing, leitung: l);
    await t.tap(find.widgetWithText(FilledButton, 'Webadresse anlegen'));
    await t.pumpAndSettle();
    await t.enterText(feld('Name im Internet (Hostname)'), 'foto.beispiel.example');
    await t.enterText(feld('Ziel: Adresse Ihres Geräts (Backend-URL)'), 'https://fotos.anderswo.example');
    await t.tap(find.text('Im Internet erreichbar'));
    await t.tap(find.text('Anmeldung verlangen'));
    await t.enterText(feld('Notizen (freiwillig)'), 'Fotoalbum');
    await t.tap(find.widgetWithText(FilledButton, 'Route anlegen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').koerper,
        {'hostname': 'foto.beispiel.example', 'backend_url': 'https://fotos.anderswo.example', 'public': true, 'auth_required': true, 'notizen': 'Fotoalbum', 'owner_group': null});
    expect(find.text('wartet auf die Technik'), findsOneWidget);
    expect(find.text('DNS ok — Backend wartet auf Admin-Freigabe'), findsOneWidget);
  });

  testWidgets('Webadresse anlegen: «Gehört» bietet nur die eigenen Betriebsgruppen an und geht als owner_group mit', (t) async {
    t.view.physicalSize = const Size(412, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final l = _Leitung();
    final api = IspApi(RosenwegApi(l), gruppen: () => ['Technik', 'r9-bewohner', 'bewohner']);
    // aus einer Seite heraus oeffnen: das Formular schliesst sich nach dem Anlegen selbst
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () => Navigator.of(c).push(MaterialPageRoute<bool>(builder: (_) => WebRouteNeuSeite(api: api))), child: const Text('auf')))));
    await t.tap(find.text('auf'));
    await t.pumpAndSettle();
    await t.tap(find.text('mir persönlich'));
    await t.pumpAndSettle();
    expect(find.text('der Gruppe Technik'), findsWidgets);
    expect(find.textContaining('bewohner'), findsNothing);
    await t.tap(find.text('der Gruppe Technik').last);
    await t.pumpAndSettle();
    await t.enterText(feld('Name im Internet (Hostname)'), 'status.beispiel.example');
    await t.enterText(feld('Ziel: Adresse Ihres Geräts (Backend-URL)'), 'http://192.168.99.40:3000');
    await t.tap(find.widgetWithText(FilledButton, 'Route anlegen'));
    await t.pumpAndSettle();
    expect((l.letzte('POST').koerper as Map)['owner_group'], 'technik');
  });

  testWidgets('DNS pruefen: Dialog mit Zustand, Empfehlung des Servers, Ist und Soll', (t) async {
    final l = await zeigen(t, routing);
    await t.tap(inKarte('route-61', 'DNS prüfen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').pfad, '/api/isp/reverse-proxy/61/recheck-dns');
    final dialog = find.byType(AlertDialog);
    expect(find.descendant(of: dialog, matching: find.text('DNS-Prüfung')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('cloud.beispiel.example')), findsOneWidget);
    expect(find.text('Zeigt noch nicht auf uns'), findsOneWidget);
    expect(find.textContaining('Empfohlen: ein CNAME auf public.beispiel.example'), findsOneWidget);
    expect(find.text('kein Eintrag gefunden'), findsOneWidget);
    expect(find.text('public.beispiel.example (empfohlen)'), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('192.0.2.10')), findsOneWidget);
    expect(find.text('DNS jetzt einrichten'), findsNothing); // nicht unsere Zone
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte('route-61', 'DNS prüft'), findsOneWidget);

    // jetzt zeigt der Name auf uns: Bewohner kommen damit zur Technik, nie direkt auf aktiv
    l.web.dnsStimmt.add('cloud.beispiel.example');
    await t.tap(inKarte('route-61', 'DNS prüfen'));
    await t.pumpAndSettle();
    expect(find.text('Zeigt auf uns'), findsOneWidget);
    expect(find.text('kein Eintrag gefunden'), findsNothing);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte('route-61', 'wartet auf die Technik'), findsOneWidget);
    expect(inKarte('route-61', 'DNS prüfen'), findsNothing);
  });

  testWidgets('DNS jetzt einrichten: nur in der eigenen Zone, zeigt den Grund des Servers', (t) async {
    final l = await zeigen(t, routing);
    await t.tap(inKarte('route-62', 'DNS prüfen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Der Name liegt in unserer Zone haus9.example'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'DNS jetzt einrichten'));
    await t.pumpAndSettle();
    final post = l.letzte('POST');
    expect(post.pfad, '/api/isp/reverse-proxy/62/dns-einrichten');
    expect(post.koerper, <String, dynamic>{});
    expect(find.text('CNAME nas.haus9.example › public.beispiel.example angelegt'), findsOneWidget);
    expect(find.text('Zeigt auf uns'), findsOneWidget);
    expect(find.text('DNS jetzt einrichten'), findsNothing);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte('route-62', 'wartet auf die Technik'), findsOneWidget);
  });

  testWidgets('DNS jetzt einrichten: Ablehnung mit Grund bleibt im Dialog', (t) async {
    final l = await zeigen(t, routing);
    await t.tap(inKarte('route-62', 'DNS prüfen'));
    await t.pumpAndSettle();
    l.erzwungen['POST /api/isp/reverse-proxy/62/dns-einrichten'] = (status: 409, json: {'ok': false, 'grund': 'Es gibt bereits einen Eintrag — den fassen wir nicht an'});
    await t.tap(find.widgetWithText(FilledButton, 'DNS jetzt einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Es gibt bereits einen Eintrag — den fassen wir nicht an'), findsOneWidget);
    expect(find.text('Zeigt noch nicht auf uns'), findsOneWidget);
  });

  testWidgets('Umleitung anlegen: Pfad und Ziel vorab geprueft; offen -> DNS pruefen -> aktiv; loeschen', (t) async {
    final l = await zeigen(t, routing);
    await t.tap(find.widgetWithText(FilledButton, 'Umleitung anlegen'));
    await t.pumpAndSettle();
    await t.enterText(feld('Name, der umgeleitet wird (Hostname)'), 'Kurz.Beispiel.Example');
    await t.enterText(feld('Pfad'), 'ohne-strich');
    await t.enterText(feld('Ziel-Adresse'), 'ftp://beispiel.example');
    await t.tap(find.widgetWithText(FilledButton, 'Umleitung anlegen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Der Pfad beginnt mit /'), findsOneWidget);
    expect(find.textContaining('http:// oder https://'), findsOneWidget);
    expect(l.anfragen.where((a) => a.methode == 'POST'), isEmpty);

    await t.enterText(feld('Pfad'), '/fest');
    await t.enterText(feld('Ziel-Adresse'), 'https://www.beispiel.example/sommerfest');
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('302 vorübergehend').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Pfad erhalten'));
    await t.tap(find.widgetWithText(FilledButton, 'Umleitung anlegen'));
    await t.pumpAndSettle();
    final post = l.letzte('POST');
    expect(post.pfad, '/api/isp/redirects');
    expect(post.koerper, {
      'source_host': 'kurz.beispiel.example',
      'source_path': '/fest',
      'target_url': 'https://www.beispiel.example/sommerfest',
      'http_code': 302,
      'preserve_path': true,
      'notizen': null,
    });
    expect(find.textContaining('Umleitung angelegt.'), findsOneWidget);
    final id = ((l.web.anfrage('GET', '/api/isp/redirects', const {})!.json as Map)['redirects'] as List).last['id'];
    expect(inKarte('umleitung-$id', 'kurz.beispiel.example/fest'), findsOneWidget);
    expect(inKarte('umleitung-$id', 'DNS prüft'), findsOneWidget);
    expect(inKarte('umleitung-$id', '302 vorübergehend · Pfad bleibt erhalten'), findsOneWidget);

    l.web.dnsStimmt.add('kurz.beispiel.example');
    await t.tap(inKarte('umleitung-$id', 'DNS prüfen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').pfad, '/api/isp/redirects/$id/recheck-dns');
    expect(find.text('Zeigt auf uns'), findsOneWidget);
    expect(find.text('DNS jetzt einrichten'), findsNothing);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte('umleitung-$id', 'aktiv'), findsOneWidget);

    await t.tap(inKarte('umleitung-$id', 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Umleitung löschen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(l.letzte('DELETE').pfad, '/api/isp/redirects/$id');
    expect(find.text('kurz.beispiel.example/fest'), findsNothing);
  });

  testWidgets('Umleitung anlegen: Vorgaben / und 301; stimmt das DNS schon, ist sie sofort aktiv', (t) async {
    final l = _Leitung()..web.dnsStimmt.add('umzug.beispiel.example');
    await zeigen(t, routing, leitung: l);
    await t.tap(find.widgetWithText(FilledButton, 'Umleitung anlegen'));
    await t.pumpAndSettle();
    await t.enterText(feld('Name, der umgeleitet wird (Hostname)'), 'umzug.beispiel.example');
    await t.enterText(feld('Ziel-Adresse'), 'https://neu.beispiel.example');
    await t.tap(find.widgetWithText(FilledButton, 'Umleitung anlegen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').koerper,
        {'source_host': 'umzug.beispiel.example', 'source_path': '/', 'target_url': 'https://neu.beispiel.example', 'http_code': 301, 'preserve_path': false, 'notizen': null});
    expect(inKarte('umleitung-64', 'aktiv'), findsOneWidget);
    final neu = find.ancestor(of: find.text('umzug.beispiel.example'), matching: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('umleitung-')));
    expect(find.descendant(of: neu, matching: find.text('aktiv')), findsOneWidget);
  });

  testWidgets('Reverse-Proxy loeschen: fragt nach, dann DELETE', (t) async {
    final l = await zeigen(t, routing);
    await t.tap(inKarte('route-61', 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Route löschen?'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(l.anfragen.where((a) => a.methode == 'DELETE'), isEmpty);
    await t.tap(inKarte('route-61', 'Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(l.letzte('DELETE').pfad, '/api/isp/reverse-proxy/61');
    expect(find.text('cloud.beispiel.example'), findsNothing);
  });

  testWidgets('Eigene Mail-Domain (Mail-Relay): Liste zeigt Stand und Ziel; Smarthost mit CNAMEs, nach dem Pruefen relayhost; kein Schluessel', (t) async {
    final l = await zeigen(t, relays);
    expect(find.textContaining('Der MX-Eintrag zeigt auf pmg.rosenweg4303.ch, Rosenweg filtert Spam'), findsOneWidget);
    expect(inKarte('relay-65', 'muster-verein.example'), findsOneWidget);
    expect(inKarte('relay-65', 'MX prüft'), findsOneWidget);
    expect(inKarte('relay-65', '› mail.muster-verein.example:25'), findsOneWidget);
    expect(inKarte('relay-65', 'MX prüfen'), findsOneWidget);
    expect(inKarte('relay-65', 'Mails versenden über Rosenweg (Smarthost)'), findsNothing);
    expect(inKarte('relay-66', 'aktiv'), findsOneWidget);
    expect(inKarte('relay-66', '› 192.168.99.25:587'), findsOneWidget);
    expect(inKarte('relay-66', 'MX prüfen'), findsNothing);
    expect(inKarte('relay-66', 'Diesen Monat versendet: 42'), findsOneWidget);
    expect(find.textContaining('DKIM geprüft').evaluate().single.widget, isA<Text>().having((w) => w.data, 'Text', endsWith(': ja')));
    expect(find.textContaining('Return-Path geprüft').evaluate().single.widget, isA<Text>().having((w) => w.data, 'Text', endsWith(': nein')));
    expect(find.text('Tragen Sie diese CNAMEs in Ihrer DNS-Zone ein:'), findsOneWidget);
    expect(find.text('s1234._domainkey.haus9.example'), findsOneWidget);
    expect(find.text('› return.versand.example'), findsOneWidget);
    expect(find.textContaining('relayhost'), findsNothing);
    expect(find.textContaining('GEHEIM'), findsNothing);

    await t.tap(find.text('Erneut prüfen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').pfad, '/api/isp/mail-relays/66/smarthost/recheck');
    expect(find.text('relayhost = [pmg.rosenweg4303.ch]:25'), findsOneWidget);
    expect(find.text('Tragen Sie diese CNAMEs in Ihrer DNS-Zone ein:'), findsNothing);
  });

  testWidgets('Mail-Domain erfassen: Domain, Ziel und Port vorab geprueft; Koerper wie im Web', (t) async {
    final l = await zeigen(t, relays);
    await t.tap(find.widgetWithText(FilledButton, 'Domain hinzufügen'));
    await t.pumpAndSettle();
    expect(find.textContaining('MX-Eintrag mit Priorität 10 auf pmg.rosenweg4303.ch'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte den Namen eintragen.'), findsOneWidget);
    expect(find.text('Bitte den Ziel-Host eintragen.'), findsOneWidget);

    await t.enterText(feld('Domain'), '*.Neue-Domain.example'); // fuer Mail kein Stern
    await t.enterText(feld('Ziel-Host'), 'mail_server');
    await t.enterText(feld('Port').first, '70000');
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    expect(find.textContaining('kein gültiger Name'), findsOneWidget);
    expect(find.text('Ein Name wie mail.beispiel.ch oder eine IP-Adresse.'), findsOneWidget);
    expect(find.text('Eine Zahl von 1 bis 65535.'), findsOneWidget);
    expect(l.anfragen.where((a) => a.methode == 'POST'), isEmpty);

    await t.enterText(feld('Port').first, '0');
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Eine Zahl von 1 bis 65535.'), findsOneWidget);

    await t.enterText(feld('Domain'), 'Neue-Domain.example');
    await t.enterText(feld('Ziel-Host'), '192.168.99.26');
    await t.enterText(feld('Port').first, '587');
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    final post = l.letzte('POST');
    expect(post.pfad, '/api/isp/mail-relays');
    expect(post.koerper, {
      'domain': 'neue-domain.example',
      'target_host': '192.168.99.26',
      'target_port': 587,
      'target_use_mx': false,
      'dkim_selector': null,
      'imap_sni_hostname': null,
      'imap_host': null,
      'imap_port': 993,
      'smtps_sni_hostname': null,
      'smtps_host': null,
      'smtps_port': 465,
      'notizen': null,
    });
    expect(find.textContaining('Die Mail-Domain ist erfasst.'), findsOneWidget);
    expect(find.text('neue-domain.example'), findsOneWidget);
    expect(find.text('MX prüft'), findsNWidgets(2));
  });

  testWidgets('Mail-Domain erfassen: Postfach-Zugriff aufklappbar, leerer Port = 25, schon vergebene Domain', (t) async {
    final l = await zeigen(t, relays);
    await t.tap(find.widgetWithText(FilledButton, 'Domain hinzufügen'));
    await t.pumpAndSettle();
    expect(feld('IMAP: Name (SNI)'), findsNothing);
    await t.tap(find.text('Optional: Postfach-Zugriff (IMAP/SMTPS)'));
    await t.pumpAndSettle();
    await t.enterText(feld('Domain'), 'postfach.example');
    await t.enterText(feld('Ziel-Host'), 'Mail.Postfach.example');
    await t.enterText(feld('Port').first, '');
    await t.tap(find.text('Ziel über den MX-Eintrag nachschlagen'));
    await t.enterText(feld('DKIM-Selector (freiwillig)'), 'mail2026');
    await t.enterText(feld('IMAP: Name (SNI)'), 'imap.postfach.example');
    await t.enterText(feld('IMAP: Server dahinter'), '10.0.5');
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Ein Name wie mail.beispiel.ch oder eine IP-Adresse.'), findsOneWidget);
    expect(l.anfragen.where((a) => a.methode == 'POST'), isEmpty);

    await t.enterText(feld('IMAP: Server dahinter'), '10.0.5.10');
    await t.enterText(feld('SMTPS: Server dahinter'), 'smtp.postfach.example');
    await t.enterText(feld('Port').last, '587');
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').koerper, {
      'domain': 'postfach.example',
      'target_host': 'Mail.Postfach.example',
      'target_port': 25,
      'target_use_mx': true,
      'dkim_selector': 'mail2026',
      'imap_sni_hostname': 'imap.postfach.example',
      'imap_host': '10.0.5.10',
      'imap_port': 993,
      'smtps_sni_hostname': null,
      'smtps_host': 'smtp.postfach.example',
      'smtps_port': 587,
      'notizen': null,
    });
    expect(find.text('postfach.example'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Domain hinzufügen'));
    await t.pumpAndSettle();
    await t.enterText(feld('Domain'), 'haus9.example');
    await t.enterText(feld('Ziel-Host'), '192.168.99.27');
    await t.tap(find.widgetWithText(FilledButton, 'Mail-Domain erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Domain bereits registriert'), findsOneWidget);
  });

  testWidgets('MX pruefen: meldet das Ergebnis; mit passender MX wartet das Relay auf die Technik; loeschen', (t) async {
    final l = await zeigen(t, relays);
    await t.tap(inKarte('relay-65', 'MX prüfen'));
    await t.pumpAndSettle();
    expect(l.letzte('POST').pfad, '/api/isp/mail-relays/65/recheck-dns');
    expect(find.text('MX zeigt noch nicht auf pmg.rosenweg4303.ch.'), findsOneWidget);
    expect(inKarte('relay-65', 'MX prüft'), findsOneWidget);

    l.web.mxStimmt.add('muster-verein.example');
    await t.tap(inKarte('relay-65', 'MX prüfen'));
    await t.pumpAndSettle();
    expect(find.text('MX stimmt – wartet auf die Technik.'), findsOneWidget);
    expect(inKarte('relay-65', 'wartet auf die Technik'), findsOneWidget);
    expect(inKarte('relay-65', 'MX prüfen'), findsNothing);

    await t.tap(inKarte('relay-65', 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Mail-Domain löschen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(l.letzte('DELETE').pfad, '/api/isp/mail-relays/65');
    expect(find.text('muster-verein.example'), findsNothing);
    expect(find.text('haus9.example'), findsOneWidget);
  });

  testWidgets('Desktop-Breite: beide Seiten ohne Ueberlauf', (t) async {
    await zeigen(t, routing, groesse: const Size(1280, 2400));
    expect(find.text('Web-Routing'), findsOneWidget);
    await zeigen(t, relays, groesse: const Size(1280, 2400));
    expect(find.text('Eigene Mail-Domain (Mail-Relay)'), findsWidgets);
  });
  testWidgets('Portweiterleitung: Gerät an einem allgemeinen Anschluss nie aus dem Internet', (t) async {
    final daten = PortDaten.aus({
      'anschluesse': [
        {
          'id': 1, 'label': 'RW9-3.OG',
          'geraete': [
            {'ip': '100.64.99.34', 'bezeichnung': 'NAS'},
            {'ip': '100.64.99.37', 'bezeichnung': 'Kellergerät', 'allgemein': true},
            {'ip': '100.64.99.38', 'bezeichnung': 'Altbestand', 'allgemein': null},
          ],
        }
      ],
      'haeuser': [9, 13],
    });
    expect(daten.geraete.map((g) => g.allgemein), [false, true, false]);
    final l = await zeigen(t, (api) => PortNeuSeite(api: api, daten: daten));
    // Gerät der Wohnung: Schalter da, nach der Warnung an
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    await t.tap(find.text('Ja, aus dem Internet'));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    // Ziel wechseln auf das Gerät am allgemeinen Anschluss: Schalter weg, Erklärung da, wieder nur Rosenweg-Netz
    await t.tap(find.textContaining('NAS').first);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Kellergerät').last);
    await t.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.textContaining('nur für Nachbarn im Rosenweg erreichbar, nicht aus dem Internet'), findsOneWidget);
    expect(find.textContaining('Nur für Nachbarn im Rosenweg, aus den gewählten Häusern'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Port am Gerät'), '8080');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Sensor Keller');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final k = l.letzte('POST').koerper as Map;
    expect(k['umfang'], 'gbt');
    expect(k['ziel_ip'], '100.64.99.37');
  });
}
