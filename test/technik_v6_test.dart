// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/attrappe_technik.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_technik_v6.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  const fritz = '2a02:16a:1400:9:da3a:ddff:fe10:2031';

  /// Die App nach der Anmeldung als Technik, Bereich «Technik», Reiter «IPv6 Client-Router» offen.
  Future<Attrappe> zeigen(WidgetTester t) async {
    // breit genug fuer alle Reiter der Technik (die Testschrift laeuft weit), aber noch die Handy-Anordnung
    t.view.physicalSize = const Size(800, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('IPv6 für eigene Router (/60)'));
    await t.pumpAndSettle();
    await t.tap(find.text('IPv6 für eigene Router (/60)'));
    await t.pumpAndSettle();
    return a;
  }

  Finder inKarte(int id, String text) => find.descendant(of: find.byKey(ValueKey('v6c-$id')), matching: find.text(text));

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) =>
      a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/ipv6-client') && !x.pfad.contains('/me'));

  Map<String, dynamic> eintrag(Attrappe a, int id) => a.tk.v6.firstWhere((x) => x['id'] == id);

  test('Attrappe: ohne Rolle 403; Regeln des Servers fuer IPv6-/60', () {
    final at = TechnikAttrappe();
    for (final (m, p) in [
      ('GET', '/api/isp/ipv6-client'),
      ('POST', '/api/isp/ipv6-client'),
      ('GET', '/api/isp/ipv6-client/geraete/1'),
      ('POST', '/api/isp/ipv6-client/61/bestaetigen'),
      ('POST', '/api/isp/ipv6-client/60/next-hop'),
      ('POST', '/api/isp/ipv6-client/61/ablehnen'),
      ('POST', '/api/isp/ipv6-client/60/entziehen'),
    ]) {
      expect(at.anfrage(m, p, {}, darf: false)!.status, 403, reason: '$m $p');
    }
    // Was Bewohner selbst duerfen, gehoert nicht hierher
    expect(at.anfrage('GET', '/api/isp/ipv6-client/me', {}, darf: false), isNull);
    expect(at.anfrage('POST', '/api/isp/ipv6-client/me', {}, darf: true), isNull);
    expect(at.anfrage('DELETE', '/api/isp/ipv6-client/me/51', {}, darf: true), isNull);

    expect(at.anfrage('POST', '/api/isp/ipv6-client/61/bestaetigen', {}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/ipv6-client/61/bestaetigen', {'next_hop': 'fe80::1'}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/ipv6-client/60/bestaetigen', {'next_hop': fritz}, darf: true)!.status, 409); // schon aktiv
    expect(at.anfrage('POST', '/api/isp/ipv6-client/999/bestaetigen', {'next_hop': fritz}, darf: true)!.status, 404);
    expect(at.anfrage('POST', '/api/isp/ipv6-client/61/next-hop', {'next_hop': fritz}, darf: true)!.status, 409); // noch nicht aktiv
    expect(at.anfrage('POST', '/api/isp/ipv6-client/60/ablehnen', {'grund': 'x'}, darf: true)!.status, 409);
    expect(at.anfrage('POST', '/api/isp/ipv6-client/61/ablehnen', {}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/ipv6-client/61/entziehen', {}, darf: true)!.status, 409);
    expect(at.anfrage('GET', '/api/isp/ipv6-client/geraete/999', {}, darf: true)!.status, 404);
    expect(at.anfrage('POST', '/api/isp/ipv6-client', {'subscriber_id': 1, 'mac': 'quatsch', 'next_hop': fritz}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/ipv6-client', {'subscriber_id': 9, 'mac': 'd8:3a:dd:10:20:32', 'next_hop': fritz}, darf: true)!.status, 400); // nicht an diesem Anschluss
    expect(at.anfrage('POST', '/api/isp/ipv6-client', {'subscriber_id': 1, 'mac': 'd8:3a:dd:10:20:31', 'next_hop': fritz}, darf: true)!.status, 409); // offener Antrag
    // Die UDM nimmt die Route nicht an: nichts vergeben, kein Antrag bleibt haengen
    at.routeFehler = true;
    expect(at.anfrage('POST', '/api/isp/ipv6-client', {'subscriber_id': 1, 'mac': 'd8:3a:dd:10:20:32', 'next_hop': fritz}, darf: true)!.status, 502);
    expect(at.v6.length, 4);
    at.routeFehler = true;
    expect(at.anfrage('POST', '/api/isp/ipv6-client/61/bestaetigen', {'next_hop': fritz}, darf: true)!.status, 502);
    expect(at.v6.first['status'], 'beantragt');
  });

  test('Daten lesen: Antraege aller mit Vorschlag, Geraete fuer «Direkt anlegen»', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    final d = await api.tkV6Antraege();
    expect(d.offen, 1);
    expect(d.antraege.map((x) => x.id), [61, 60, 58, 57]);
    final o = d.antraege.first;
    expect(o.offen, isTrue);
    expect(o.titel, 'Fritzbox Büro');
    expect(o.ortText, 'Anschluss #1 · RW9-3.OG · Haus 9');
    expect(o.geraetText, '100.64.99.52 · d8:3a:dd:10:20:31');
    expect(o.naechstesPraefix, '2a02:16a:1400:f940::/60');
    expect(o.vorschlag!.nextHop, fritz);
    expect(o.vorschlag!.zeile, 'von UniFi gesehen (EUI-64)');
    expect(o.vorschlag!.gesehen, [fritz, '2a02:16a:1400:9::1234']);
    expect(o.vorschlag!.hausnetz, '2a02:16a:1400:9::/64');
    expect(d.antraege[1].aktiv, isTrue);
    expect(d.antraege[1].praefix, '2a02:16a:1400:f930::/60');
    expect(d.antraege[1].vorschlag, isNull);
    expect(d.antraege[2].titel, '02:cc:00:00:00:09');
    expect(d.antraege[2].ortText, 'Anschluss #9 · Hobbyraum 9-U2 · Haus 9 · Anschluss geplant');
    expect(d.antraege[2].geraetText, 'nicht mehr eingetragen! · 02:cc:00:00:00:09');
    expect(d.antraege[3].praefix, '2a02:16a:1400:f920::/60'); // bleibt nach dem Entziehen sichtbar

    final g = await api.tkV6Geraete(1);
    expect(g.naechstesPraefix, '2a02:16a:1400:f940::/60');
    expect(g.geraete.map((x) => x.titel), [
      'Router am Anschluss · 100.64.99.50 · 94:2a:6f:1c:3b:af',
      'Fritzbox Büro · 100.64.99.52 · d8:3a:dd:10:20:31',
      'd8:3a:dd:10:20:32 · 100.64.99.53 · d8:3a:dd:10:20:32',
    ]);
    expect(g.geraete.last.vorschlag.zeile, '⚠ NICHT gesehen — aus MAC berechnet (EUI-64) — Gerät einschalten und Adresse prüfen');
    expect((await api.tkV6Geraete(9)).geraete, isEmpty);

    expect(const TkV6Vorschlag().zeile, '⚠ kein Vorschlag');
    expect(TkV6Vorschlag.aus({'quelle': 'gesehen'}).quelleArt, StatusArt.warn);
    expect(TkV6Vorschlag.aus({'quelle': 'gesehen-mehrdeutig'}).quelleArt, StatusArt.schlecht);
    expect(
        TkV6Vergabe.aus({
          'ok': true, 'praefix': 'p', 'next_hop': 'n',
          'udm_route': {'aktion': 'aendern'},
        }).text,
        'Vergeben: p via n (UDM: aendern)');
    expect(TkV6Vergabe.aus(null).text, 'Vergeben: ? via ? (UDM: ?)');
  });

  testWidgets('Liste: offener Antrag mit Vorschlag, aktive und erledigte mit den passenden Knoepfen', (t) async {
    await zeigen(t);
    expect(inKarte(61, '#61 Fritzbox Büro'), findsOneWidget);
    expect(inKarte(61, 'wartet'), findsOneWidget);
    expect(inKarte(61, 'Anschluss #1 · RW9-3.OG · Haus 9'), findsOneWidget);
    expect(inKarte(61, 'Vergabe: 2a02:16a:1400:f940::/60 (nächstes freies, wird beim Bewilligen festgelegt)'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('v6c-nh-61'))).controller!.text, fritz);
    expect(inKarte(61, 'von UniFi gesehen (EUI-64)'), findsOneWidget);
    expect(inKarte(61, 'Hausnetz: 2a02:16a:1400:9::/64'), findsOneWidget);
    expect(inKarte(61, 'Bewilligen'), findsOneWidget);
    expect(inKarte(61, 'Ablehnen'), findsOneWidget);
    expect(inKarte(61, 'Entziehen'), findsNothing);
    expect(inKarte(60, 'läuft'), findsOneWidget);
    expect(inKarte(60, 'Next Hop ändern'), findsOneWidget);
    expect(inKarte(60, 'Entziehen'), findsOneWidget);
    expect(inKarte(60, 'Bewilligen'), findsNothing);
    expect(inKarte(58, 'abgelehnt'), findsOneWidget);
    expect(inKarte(58, 'Ablehnung: Anschluss ist noch nicht in Betrieb'), findsOneWidget);
    expect(inKarte(58, 'Anschluss #9 · Hobbyraum 9-U2 · Haus 9 · Anschluss geplant'), findsOneWidget);
    expect(inKarte(57, 'entzogen'), findsOneWidget);
    expect(inKarte(57, 'Entziehen'), findsNothing);

    // Eine gesehene Adresse antippen uebernimmt sie als Next Hop
    await t.tap(find.widgetWithText(ActionChip, '2a02:16a:1400:9::1234'));
    await t.pump();
    expect(t.widget<TextField>(find.byKey(const ValueKey('v6c-nh-61'))).controller!.text, '2a02:16a:1400:9::1234');
  });

  testWidgets('403 vom Server: ruhiger Hinweis statt Liste', (t) async {
    // Die Rolle wurde eben entzogen: /auth/me nennt die Gruppe noch, der Endpunkt antwortet schon 403.
    final a = await zeigen(t);
    a.erzwungen['GET /api/isp/ipv6-client'] = (status: 403, json: {'error': 'Nur Technik/Präsident'});
    for (final reiter in ['Erschliessung', 'IPv6 für eigene Router (/60)']) {
      await t.ensureVisible(find.text(reiter));
      await t.pumpAndSettle();
      await t.tap(find.text(reiter));
      await t.pumpAndSettle();
    }
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('v6c-61')), findsNothing);
    expect(find.text('Direkt anlegen'), findsNothing);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('v6c-61')), findsOneWidget);
  });

  testWidgets('Bestaetigen: ohne Next Hop nichts; Rueckfrage sagt, was passiert; danach aktiv', (t) async {
    final a = await zeigen(t);
    await t.enterText(find.byKey(const ValueKey('v6c-nh-61')), ' ');
    await t.pump();
    await t.tap(inKarte(61, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Next Hop fehlt.'), findsOneWidget);
    expect(find.text('Antrag #61 bewilligen?'), findsNothing);
    expect(schreibend(a), isEmpty);

    await t.enterText(find.byKey(const ValueKey('v6c-nh-61')), fritz);
    await t.pump();
    await t.tap(inKarte(61, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #61 bewilligen?'), findsOneWidget);
    expect(find.textContaining('(voraussichtlich 2a02:16a:1400:f940::/60)'), findsOneWidget);
    expect(find.textContaining('Auf der UDM wird die Route dafür an $fritz angelegt.'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await t.tap(inKarte(61, 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/ipv6-client/61/bestaetigen');
    expect(schreibend(a).single.koerper, {'next_hop': fritz});
    expect(find.text('Vergeben: 2a02:16a:1400:f940::/60 via $fritz (UDM: anlegen)'), findsOneWidget);
    expect(inKarte(61, 'läuft'), findsOneWidget);
    expect(inKarte(61, 'Bewilligen'), findsNothing);
    expect(inKarte(61, 'Entziehen'), findsOneWidget);
    expect(find.byKey(const ValueKey('v6c-nh-61')), findsNothing);
  });

  testWidgets('Bestaetigen: nimmt die UDM die Route nicht an, bleibt der Antrag offen', (t) async {
    final a = await zeigen(t);
    a.tk.routeFehler = true;
    await t.tap(inKarte(61, 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('UDM-Route nicht angelegt: Zeit abgelaufen — nichts vergeben'), findsOneWidget);
    expect(eintrag(a, 61)['status'], 'beantragt');
    expect(inKarte(61, 'Bewilligen'), findsOneWidget);
  });

  testWidgets('Ablehnen verlangt den Grund; Entziehen sagt, was passiert', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte(61, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #61 ablehnen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty, reason: 'ohne Grund geht nichts an den Server');
    await t.enterText(find.byType(TextField).last, 'Router steht nicht am Anschluss');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/ipv6-client/61/ablehnen');
    expect((schreibend(a).single.koerper as Map)['grund'], 'Router steht nicht am Anschluss');
    expect(inKarte(61, 'abgelehnt'), findsOneWidget);
    expect(inKarte(61, 'Ablehnung: Router steht nicht am Anschluss'), findsOneWidget);

    await t.tap(inKarte(60, 'Entziehen'));
    await t.pumpAndSettle();
    expect(find.text('Präfix von Antrag #60 entziehen?'), findsOneWidget);
    expect(find.textContaining('Die Route auf der UDM wird gelöscht.'), findsOneWidget);
    expect(find.textContaining('der Router des Bewohners verliert sein IPv6-Präfix'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a).length, 1);
    expect(eintrag(a, 60)['status'], 'aktiv');

    await t.tap(inKarte(60, 'Entziehen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Entziehen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/ipv6-client/60/entziehen');
    expect(inKarte(60, 'entzogen'), findsOneWidget);
    expect(inKarte(60, 'Entziehen'), findsNothing);
  });

  testWidgets('Next Hop aendern: Dialog sagt, was passiert; Fehler des Servers bleibt im Dialog', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte(60, 'Next Hop ändern'));
    await t.pumpAndSettle();
    expect(find.text('Next Hop von Antrag #60 ändern'), findsOneWidget);
    expect(find.textContaining('Die Route auf der UDM zeigt nach dem Speichern sofort auf die neue Adresse.'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('v6c-nh-neu'))).controller!.text, '2a02:16a:1400:9:962a:6fff:fe1c:3baf');
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await t.tap(inKarte(60, 'Next Hop ändern'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('v6c-nh-neu')), 'fe80::1');
    await t.pump();
    await t.tap(find.text('Route umstellen'));
    await t.pumpAndSettle();
    expect(find.text('Next Hop muss eine globale IPv6-Adresse sein'), findsOneWidget);
    expect(find.text('Next Hop von Antrag #60 ändern'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('v6c-nh-neu')), '2a02:16a:1400:9::77');
    await t.pump();
    await t.tap(find.text('Route umstellen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/ipv6-client/60/next-hop');
    expect(schreibend(a).last.koerper, {'next_hop': '2a02:16a:1400:9::77'});
    expect(find.text('Next Hop von Antrag #60 ändern'), findsNothing);
    expect(eintrag(a, 60)['next_hop'], '2a02:16a:1400:9::77');
  });

  testWidgets('Direkt anlegen: Anschluss, Geraet, Vorschlag; Rueckfrage; Fehler des Servers bleibt im Dialog', (t) async {
    final a = await zeigen(t);
    await t.tap(find.text('Direkt anlegen'));
    await t.pumpAndSettle();
    expect(find.text('IPv6-/60 direkt vergeben'), findsOneWidget);
    expect(find.text('Gerät: zuerst den Anschluss wählen.'), findsOneWidget);
    await t.tap(find.text('Vergeben und routen'));
    await t.pumpAndSettle();
    expect(find.text('Anschluss und Gerät wählen.'), findsOneWidget);

    // Anschluss ohne Geraet
    await t.tap(find.byKey(const ValueKey('v6cd-anschluss')));
    await t.pumpAndSettle();
    await t.tap(find.text('#9 Hobbyraum 9-U2').last);
    await t.pumpAndSettle();
    expect(find.text('Gerät: Am Anschluss ist kein Gerät eingetragen und kein Router.'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('v6cd-anschluss')));
    await t.pumpAndSettle();
    await t.tap(find.text('#1 RW9-3.OG').last);
    await t.pumpAndSettle();
    expect(find.text('Vergabe: 2a02:16a:1400:f940::/60'), findsOneWidget);
    expect(find.text('Next Hop von UniFi gesehen (EUI-64)'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('v6cd-nh'))).controller!.text, '2a02:16a:1400:9:962a:6fff:fe1c:3baf');

    // Der Router am Anschluss hat schon ein /60: der Server lehnt ab, der Dialog bleibt offen
    await t.tap(find.text('Vergeben und routen'));
    await t.pumpAndSettle();
    expect(find.text('IPv6-/60 vergeben und routen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Vergeben'));
    await t.pumpAndSettle();
    expect(find.textContaining('Für dieses Gerät gibt es schon einen offenen oder aktiven Antrag'), findsOneWidget);
    expect(a.tk.v6.length, 4);

    // Anderes Geraet: der Vorschlag wechselt mit
    await t.tap(find.byKey(const ValueKey('v6cd-geraet-1')));
    await t.pumpAndSettle();
    await t.tap(find.text('d8:3a:dd:10:20:32 · 100.64.99.53 · d8:3a:dd:10:20:32').last);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const ValueKey('v6cd-nh'))).controller!.text, '2a02:16a:1400:9:da3a:ddff:fe10:2032');
    expect(find.textContaining('⚠ NICHT gesehen — aus MAC berechnet (EUI-64)'), findsOneWidget);
    await t.tap(find.text('Vergeben und routen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Vergeben'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/ipv6-client');
    expect(schreibend(a).last.koerper, {'subscriber_id': 1, 'mac': 'd8:3a:dd:10:20:32', 'next_hop': '2a02:16a:1400:9:da3a:ddff:fe10:2032'});
    expect(find.text('IPv6-/60 direkt vergeben'), findsNothing);
    expect(find.text('Vergeben: 2a02:16a:1400:f940::/60 via 2a02:16a:1400:9:da3a:ddff:fe10:2032 (UDM: anlegen)'), findsOneWidget);
    expect(inKarte(63, 'läuft'), findsOneWidget);
  });

  testWidgets('Anmeldung mit der Karte: Bestaetigung per E-Mail wird gezeigt, nichts ist passiert', (t) async {
    final a = await zeigen(t);
    a.tk.perEmail = true;
    await t.tap(inKarte(60, 'Entziehen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Entziehen'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(eintrag(a, 60)['status'], 'aktiv');

    a.tk.perEmail = true;
    await t.tap(inKarte(60, 'Next Hop ändern'));
    await t.pumpAndSettle();
    await t.tap(find.text('Route umstellen'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(find.text('Next Hop von Antrag #60 ändern'), findsNothing);
    expect(eintrag(a, 60)['next_hop'], '2a02:16a:1400:9:962a:6fff:fe1c:3baf');
    expect(inKarte(60, 'Entziehen'), findsOneWidget);
  });
}
