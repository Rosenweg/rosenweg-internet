// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/attrappe_technik.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_technik_ports.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  /// Die App nach der Anmeldung als Technik, Bereich «Technik», Reiter «Portweiterleitungen» offen.
  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    // breit genug fuer alle Reiter der Technik (die Testschrift laeuft weit), aber noch die Handy-Anordnung
    t.view.physicalSize = const Size(800, 4000);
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
    await t.ensureVisible(find.text('Von aussen erreichbar (Portweiterleitung)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Von aussen erreichbar (Portweiterleitung)'));
    await t.pumpAndSettle();
    return a;
  }

  Finder inKarte(int id, String text) => find.descendant(of: find.byKey(ValueKey('pf-$id')), matching: find.text(text));

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/portfreigaben'));

  Map<String, dynamic> eintrag(Attrappe a, int id) => a.tk.pf.firstWhere((x) => x['id'] == id);

  test('Attrappe: ohne Rolle 403; Regeln des Servers fuer Portweiterleitungen', () {
    final at = TechnikAttrappe();
    for (final (m, p) in [
      ('GET', '/api/isp/portfreigaben'),
      ('POST', '/api/isp/portfreigaben'),
      ('DELETE', '/api/isp/portfreigaben/90'),
      ('POST', '/api/isp/portfreigaben/91/bewilligen'),
      ('POST', '/api/isp/portfreigaben/91/ablehnen'),
      ('POST', '/api/isp/portfreigaben/abgleich'),
    ]) {
      expect(at.anfrage(m, p, {}, darf: false)!.status, 403, reason: '$m $p');
    }
    // Was Bewohner selbst duerfen, gehoert nicht hierher
    expect(at.anfrage('GET', '/api/isp/portfreigaben/me', {}, darf: false), isNull);
    expect(at.anfrage('POST', '/api/isp/portfreigaben/me', {}, darf: true), isNull);
    expect(at.anfrage('POST', '/api/isp/vlan-requests', {}, darf: true), isNull);
    // Die Liste der Netzwerk-Antraege: Bewohner bekommen vom Server ihre eigenen (kein 403), die Technik mit «nur=meine» ebenso
    expect(at.anfrage('GET', '/api/isp/vlan-requests', {}, darf: false), isNull);
    expect(at.anfrage('GET', '/api/isp/vlan-requests?nur=meine', {}, darf: true), isNull);
    expect(((at.anfrage('GET', '/api/isp/vlan-requests', {}, darf: true)!.json as Map)['vlan_requests'] as List).length, 4);

    expect(at.anfrage('POST', '/api/isp/portfreigaben/90/bewilligen', {}, darf: true)!.status, 409); // schon aktiv
    expect(at.anfrage('POST', '/api/isp/portfreigaben/90/ablehnen', {'grund': 'x'}, darf: true)!.status, 409);
    expect(at.anfrage('POST', '/api/isp/portfreigaben/91/ablehnen', {'grund': ' '}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/portfreigaben/91/bewilligen', {'quell_haeuser': <int>[]}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/portfreigaben/999/bewilligen', {}, darf: true)!.status, 404);
    expect(at.anfrage('DELETE', '/api/isp/portfreigaben/999', {}, darf: true)!.status, 404);
    expect(at.anfrage('POST', '/api/isp/portfreigaben', {'subscriber_id': 999}, darf: true)!.status, 404);
    expect(at.anfrage('POST', '/api/isp/portfreigaben', {'vlan_request_id': 13}, darf: true)!.status, 404); // Netz noch nicht eingerichtet
    expect(at.anfrage('POST', '/api/isp/portfreigaben', {'subscriber_id': 1, 'ziel_ip': '100.64.99.50', 'ziel_port': '0', 'bezeichnung': 'x'}, darf: true)!.status, 400);
    // Einrichten geht nicht: der Eintrag bleibt mit «fehler» stehen
    at.einrichtenFehler = true;
    expect(at.anfrage('POST', '/api/isp/portfreigaben/91/bewilligen', {'quell_haeuser': [13]}, darf: true)!.status, 502);
    expect(at.pf.firstWhere((x) => x['id'] == 91)['status'], 'fehler');
    at.abgleichFehler = true;
    final r = at.anfrage('POST', '/api/isp/portfreigaben/abgleich', {}, darf: true)!;
    expect(r.status, 502);
    expect((r.json as Map)['fehler'], ['UDM: nicht erreichbar']);
  });

  test('Daten lesen: Liste aller mit Zaehler und Haeusern, Ziele fuer «Direkt anlegen»', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    final d = await api.tkPortfreigaben();
    expect(d.liste.map((x) => x.id), [91, 92, 90]);
    expect(d.offen, 1);
    expect(d.haeuser, [9, 11, 13, 0]);
    expect(d.liste.map((x) => x.offen), [true, true, false]);
    expect(d.liste[0].zielText, 'Anschluss #5 · 13.EG.2 · Haus 13');
    expect(d.liste[0].wegText, '→ 100.64.139.21:8080 TCP');
    expect(d.liste[0].umfangText, 'nur für Nachbarn im Rosenweg · aus Haus 13');
    expect(d.liste[0].quellHaeuser, [13]);
    expect(d.liste[1].zielText, 'Eigenes Netz büro (Antrag #12) · RW9-3.OG · Haus 9');
    expect(d.liste[1].wegText, '→ 10.99.12.5:443 TCP+UDP');
    expect(d.liste[1].umfangText, 'aus dem Internet · aus keine Häuser · öffentlicher Port 40001 · über 203.0.113.7');
    expect(d.liste[2].bewilligtVon, 'technik@example.org');
    expect(tkHausName(0), 'Kooperation (RK)');
    expect(tkHausName(11), 'Haus 11');
    expect(tkZeit(null), '');
    expect(tkZeit('quatsch'), '');

    final z = await api.tkPortZiele();
    expect(z.map((x) => x.wert), ['s:6', 's:9', 's:1', 'v:12']); // das noch nicht eingerichtete Netz 13 fehlt
    expect(z.last.titel, 'Eigenes Netz #12 büro 10.99.12.0/24');

    expect(tkFehlerText(ApiFehler(502, 'Fehler 502', {'ok': false, 'fehler': ['UDM: nicht erreichbar', 'Router 12: Zeit abgelaufen']})), 'UDM: nicht erreichbar\nRouter 12: Zeit abgelaufen');
    expect(tkFehlerText(ApiFehler(400, 'Bezeichnung fehlt', {'error': 'Bezeichnung fehlt'})), 'Bezeichnung fehlt');
  });

  testWidgets('Liste: Antraege, Fehler und aktive mit den passenden Knoepfen', (t) async {
    await zeigen(t);
    expect(inKarte(91, '#91 Kamera Keller'), findsOneWidget);
    expect(inKarte(91, 'wartet'), findsOneWidget);
    expect(inKarte(91, 'von nora.neu@example.org'), findsOneWidget);
    expect(inKarte(91, 'Anschluss #5 · 13.EG.2 · Haus 13'), findsOneWidget);
    expect(inKarte(91, 'nur für Nachbarn im Rosenweg · aus Haus 13'), findsOneWidget);
    expect(inKarte(91, 'Bewilligen'), findsOneWidget);
    expect(inKarte(91, 'Ablehnen'), findsOneWidget);
    expect(inKarte(91, 'Löschen'), findsOneWidget);
    expect(inKarte(92, 'fehler'), findsOneWidget);
    expect(inKarte(92, 'Router nicht erreichbar'), findsOneWidget);
    expect(inKarte(92, 'Erneut einrichten'), findsOneWidget);
    expect(inKarte(92, 'Eigenes Netz büro (Antrag #12) · RW9-3.OG · Haus 9'), findsOneWidget);
    expect(inKarte(90, 'läuft'), findsOneWidget);
    expect(inKarte(90, 'Bewilligen'), findsNothing);
    expect(inKarte(90, 'Ablehnen'), findsNothing);
    expect(inKarte(90, 'Löschen'), findsOneWidget);
    expect(find.textContaining('bewilligt von technik@example.org'), findsOneWidget);
  });

  testWidgets('403 vom Server: ruhiger Hinweis statt Liste', (t) async {
    // Die Rolle wurde eben entzogen: /auth/me nennt die Gruppe noch, der Endpunkt antwortet schon 403.
    final a = await zeigen(t);
    a.erzwungen['GET /api/isp/portfreigaben'] = (status: 403, json: {'error': 'Nur Technik/Präsident'});
    for (final reiter in ['Erschliessung', 'Von aussen erreichbar (Portweiterleitung)']) {
      await t.ensureVisible(find.text(reiter));
      await t.pumpAndSettle();
      await t.tap(find.text(reiter));
      await t.pumpAndSettle();
    }
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('pf-91')), findsNothing);
    expect(find.text('Direkt anlegen'), findsNothing);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pf-91')), findsOneWidget);
  });

  testWidgets('Bewilligen: Haeuser des Bewohners stehen da und lassen sich anpassen', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte(91, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung #91 bewilligen'), findsOneWidget);
    expect(find.textContaining('Das Gerät ist dann aus den gewählten Häusern erreichbar.'), findsOneWidget);
    expect(t.widget<FilterChip>(find.byKey(const ValueKey('pf-haus-13'))).selected, isTrue);
    expect(t.widget<FilterChip>(find.byKey(const ValueKey('pf-haus-9'))).selected, isFalse);

    // ohne Haus geht im Rosenweg-Netz nichts an den Server
    await t.tap(find.text('keine'));
    await t.pump();
    await t.tap(find.text('Bewilligen und einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Mindestens ein Haus wählen.'), findsOneWidget);
    expect(schreibend(a), isEmpty);

    await t.tap(find.byKey(const ValueKey('pf-haus-13')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pf-haus-0')));
    await t.pump();
    await t.tap(find.text('Bewilligen und einrichten'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/portfreigaben/91/bewilligen');
    expect(schreibend(a).single.koerper, {
      'quell_haeuser': [13, 0],
    });
    expect(find.text('Portweiterleitung #91 bewilligen'), findsNothing);
    expect(inKarte(91, 'läuft'), findsOneWidget);
    expect(inKarte(91, 'nur für Nachbarn im Rosenweg · aus Häuser 13, RK'), findsOneWidget);
    expect(inKarte(91, 'Bewilligen'), findsNothing);
  });

  testWidgets('Bewilligen: Abbrechen schickt nichts; halb gelungenes Einrichten bleibt als Fehler stehen', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte(91, 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    expect(eintrag(a, 91)['status'], 'beantragt');

    a.tk.einrichtenFehler = true;
    await t.tap(inKarte(91, 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bewilligen und einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Einrichten unvollständig: UDM nicht erreichbar'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(inKarte(91, 'fehler'), findsOneWidget);
    expect(inKarte(91, 'UDM nicht erreichbar'), findsOneWidget);

    // Nach dem Fehler: erneut einrichten
    await t.tap(inKarte(91, 'Erneut einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung #91 erneut einrichten'), findsOneWidget);
    await t.tap(find.text('Bewilligen und einrichten'));
    await t.pumpAndSettle();
    expect(inKarte(91, 'läuft'), findsOneWidget);
  });

  testWidgets('Ablehnen verlangt den Grund; Loeschen sagt, was passiert', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte(92, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung ablehnen?'), findsOneWidget);
    expect(find.textContaining('Der Bewohner sieht die Ablehnung und den Grund.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty, reason: 'ohne Grund geht nichts an den Server');
    await t.enterText(find.byType(TextField), 'Kein Dienst für das Internet');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/portfreigaben/92/ablehnen');
    expect((schreibend(a).single.koerper as Map)['grund'], 'Kein Dienst für das Internet');
    expect(inKarte(92, 'abgelehnt'), findsOneWidget);
    expect(inKarte(92, 'Ablehnung: Kein Dienst für das Internet'), findsOneWidget);
    expect(inKarte(92, 'Ablehnen'), findsNothing);

    await t.tap(inKarte(90, 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung #90 löschen?'), findsOneWidget);
    expect(find.textContaining('Sie ist aktiv und wird sofort geschlossen'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a).length, 1);
    expect(find.byKey(const ValueKey('pf-90')), findsOneWidget);

    await t.tap(inKarte(90, 'Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/portfreigaben/90');
    expect(find.byKey(const ValueKey('pf-90')), findsNothing);
  });

  testWidgets('Abgleich: Rueckfrage mit den Folgen; Fehlerliste des Servers wird gezeigt', (t) async {
    final a = await zeigen(t);
    await t.tap(find.text('Abgleich'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitungen abgleichen?'), findsOneWidget);
    expect(find.textContaining('was dort nicht steht, wird gelöscht'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await t.tap(find.text('Abgleich'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Abgleichen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/portfreigaben/abgleich');
    expect(find.text('Abgleich fertig.'), findsOneWidget);
  });

  testWidgets('Abgleich: die Fehlerliste des Servers wird gezeigt', (t) async {
    final a = await zeigen(t);
    a.tk.abgleichFehler = true;
    await t.tap(find.text('Abgleich'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Abgleichen'));
    await t.pumpAndSettle();
    expect(find.text('UDM: nicht erreichbar'), findsOneWidget);
  });

  testWidgets('Direkt anlegen: eigenes Netz als Ziel, Rueckfrage, Fehler des Servers bleibt im Dialog', (t) async {
    final a = await zeigen(t);
    await t.tap(find.text('Direkt anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung direkt anlegen'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pfa-ziel')));
    await t.pumpAndSettle();
    await t.tap(find.text('Eigenes Netz #12 büro 10.99.12.0/24').last);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'IPv4 des Geräts (am Anschluss eingetragen oder im eigenen Netz)'), '10.99.12.9');
    await t.enterText(find.widgetWithText(TextField, 'Port am Gerät'), '8443');
    await t.pump();

    // ohne Bezeichnung: der Server lehnt ab, der Dialog bleibt offen
    await t.tap(find.text('Anlegen und einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung anlegen und einrichten?'), findsOneWidget);
    expect(find.textContaining('Das Gerät ist danach aus den gewählten Häusern erreichbar.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Bezeichnung fehlt'), findsOneWidget);
    expect(a.tk.pf.length, 3);

    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'NAS');
    await t.pump();
    await t.tap(find.text('Anlegen und einrichten'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/portfreigaben');
    expect(schreibend(a).last.koerper, {
      'vlan_request_id': 12,
      'ziel_ip': '10.99.12.9',
      'ziel_port': '8443',
      'protokoll': 'tcp',
      'umfang': 'gbt',
      'quell_haeuser': [9, 11, 13, 0],
      'ziel_ip6': null,
      'bezeichnung': 'NAS',
    });
    expect(find.text('Portweiterleitung direkt anlegen'), findsNothing);
    expect(inKarte(93, '#93 NAS'), findsOneWidget);
    expect(inKarte(93, 'läuft'), findsOneWidget);
    expect(inKarte(93, 'nur für Nachbarn im Rosenweg · aus alle Häuser'), findsOneWidget);
  });

  testWidgets('Direkt anlegen: Abbrechen schickt nichts; 502 = angelegt, aber nicht eingerichtet', (t) async {
    final a = await zeigen(t);
    await t.tap(find.text('Direkt anlegen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    a.tk.einrichtenFehler = true;
    await t.tap(find.text('Direkt anlegen'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'IPv4 des Geräts (am Anschluss eingetragen oder im eigenen Netz)'), '100.64.99.40');
    await t.enterText(find.widgetWithText(TextField, 'Port am Gerät'), '22');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Wartung');
    await t.pump();
    await t.tap(find.text('Anlegen und einrichten'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await t.pumpAndSettle();
    expect((schreibend(a).single.koerper as Map)['subscriber_id'], 6);
    expect(find.text('Portweiterleitung direkt anlegen'), findsNothing);
    expect(find.text('Einrichten unvollständig: UDM nicht erreichbar'), findsOneWidget);
    expect(inKarte(93, 'fehler'), findsOneWidget);
    expect(inKarte(93, 'Erneut einrichten'), findsOneWidget);
  });

  testWidgets('Anmeldung mit der Karte: Bestaetigung per E-Mail wird gezeigt, nichts ist passiert', (t) async {
    final a = await zeigen(t);
    a.tk.perEmail = true;
    await t.tap(inKarte(90, 'Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pf-90')), findsOneWidget);

    a.tk.perEmail = true;
    await t.tap(inKarte(91, 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bewilligen und einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung #91 bewilligen'), findsNothing);
    expect(eintrag(a, 91)['status'], 'beantragt');
    expect(inKarte(91, 'Bewilligen'), findsOneWidget);
  });
}
