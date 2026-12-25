// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/attrappe_technik.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_technik.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  late List<Uri> geoeffnet;

  /// Die App nach der Anmeldung; [technik]: die Person gehoert zur Gruppe Technik.
  Future<Attrappe> zeigen(WidgetTester t, {bool technik = true, bool geteilt = false, void Function(Attrappe a)? vorher}) async {
    // breit genug fuer alle Reiter der Technik (die Testschrift laeuft weit), aber noch die Handy-Anordnung
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    geoeffnet = [];
    final a = Attrappe()..technik = technik;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    s.geteiltesTelefon = geteilt;
    final dienste = Dienste(
      vpn: SpeicherVpnSpeicher(),
      oeffnen: (u) async {
        geoeffnet.add(u);
        return true;
      },
    );
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: dienste)));
    await t.pumpAndSettle();
    return a;
  }

  final reiterTechnik = find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik'));

  /// Bereich «Technik» und darin eine Seite (ohne Angabe die Anträge der Erschliessung; Start wäre «Aufgaben»).
  Future<void> oeffnen(WidgetTester t, {String reiter = 'Erschliessung'}) async {
    await t.tap(reiterTechnik);
    await t.pumpAndSettle();
    await tkOeffnen(t, reiter);
  }

  Finder inKarte(String schluessel, String text) => find.descendant(of: find.byKey(ValueKey(schluessel)), matching: find.text(text));

  Iterable<({String methode, String pfad, Object? koerper})> technikAnfragen(Attrappe a) => a.anfragen.where((x) =>
      x.pfad == '/api/isp/erschliessung' ||
      RegExp(r'^/api/isp/erschliessung/\d').hasMatch(x.pfad) ||
      x.pfad == '/api/isp/allgemeine-ports' ||
      RegExp(r'^/api/isp/allgemeine-ports/(\d|antraege)').hasMatch(x.pfad));

  test('Attrappe: ohne Rolle 403, mit Rolle die Regeln des Servers', () {
    final at = TechnikAttrappe();
    for (final (m, p) in [
      ('GET', '/api/isp/erschliessung'),
      ('POST', '/api/isp/erschliessung/71/ablehnen'),
      ('GET', '/api/isp/allgemeine-ports'),
      ('DELETE', '/api/isp/allgemeine-ports/3'),
      ('POST', '/api/isp/allgemeine-ports/antraege/81/freigeben'),
    ]) {
      final r = at.anfrage(m, p, {}, darf: false)!;
      expect(r.status, 403, reason: '$m $p');
      expect((r.json as Map)['error'], 'Nur Technik/Präsident');
    }
    // Was Bewohner selbst duerfen, gehoert nicht hierher
    expect(at.anfrage('GET', '/api/isp/erschliessung/me', {}, darf: false), isNull);
    expect(at.anfrage('GET', '/api/isp/allgemeine-ports/me', {}, darf: true), isNull);
    expect(at.anfrage('GET', '/api/isp/subscribers/me', {}, darf: true), isNull);

    expect(at.anfrage('POST', '/api/isp/erschliessung/71/ablehnen', {'grund': ' '}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/erschliessung/71/erledigen', {}, darf: true)!.status, 409); // kein aktiver Anschluss
    expect(at.anfrage('POST', '/api/isp/erschliessung/70/ablehnen', {'grund': 'x'}, darf: true)!.status, 409); // nicht mehr offen
    expect(at.anfrage('POST', '/api/isp/erschliessung/999/erledigen', {}, darf: true)!.status, 404);
    expect(at.anfrage('DELETE', '/api/isp/allgemeine-ports/2', {}, darf: true)!.status, 409); // hat Antraege
    expect(at.anfrage('POST', '/api/isp/allgemeine-ports', {'bezeichnung': ''}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/allgemeine-ports', {'bezeichnung': 'Veloraum, Dose links'}, darf: true)!.status, 409);
    // Stillgelegter Port: nicht waehlbar
    expect(at.anfrage('POST', '/api/isp/allgemeine-ports/antraege/81/freigeben', {'port_id': 3, 'ip': '100.64.139.21'}, darf: true)!.status, 400);
    // Haengt an der Dose einer anderen Wohnung: auch mit Haken nicht
    at.gesehenAn[81] = 'fremd';
    expect(at.anfrage('POST', '/api/isp/allgemeine-ports/antraege/81/freigeben', {'port_id': 2, 'ip': '100.64.139.21', 'abweichung_ok': true}, darf: true)!.status, 409);
    expect(at.anfrage('POST', '/api/isp/allgemeine-ports/antraege/80/entziehen', {'grund': ''}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/allgemeine-ports/antraege/80/entziehen', {'grund': 'Umzug'}, darf: true)!.status, 200);
    expect(at.antraege.last['status'], 'entzogen');
  });

  test('Daten lesen: Erschliessung, Ports, Antraege, Auskunft von UniFi', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    final e = await api.tkErschliessung();
    expect(e.map((x) => x.id), [71, 72, 70]);
    expect(e.first.wohnung, '13.2.1');
    expect(e.first.erstellt, '2026-12-20');
    expect(e.first.offen, isTrue);
    expect(e.first.anschlussId, isNull);
    expect(e[1].kontaktUngueltig, isTrue);
    expect(e[1].anschlussId, 9);
    expect(e[1].anschlussStatus, 'geplant');
    expect(e[2].ausgeblendet, isTrue);
    expect(e[2].statusText, 'abgelehnt');
    expect(e[2].grund, 'Leerrohr fehlt');

    final d = await api.tkAllgemein();
    expect(d.offen, 2);
    expect(d.ports.first.ort, 'Haus 13 · sw-haus13 :7');
    expect(d.ports.last.ort, 'Haus 9 · sw-haus9 :21 · stillgelegt');
    expect(d.ports.first.geraete.single.bezeichnung, 'Wetterstation');
    expect(d.ports.first.geraete.single.wohnung, '13.1.1');
    expect(d.antraege[1].portId, isNull);
    expect(d.antraege[1].ort, 'Waschküche Haus 9, neben dem Fenster');
    expect(d.antraege[1].fuer, 'RW9-3.OG');
    expect(d.antraege.last.statusText, 'läuft');

    final g = await api.tkAllgGesehen(81, port: 2);
    expect(g.passt, isTrue);
    expect(g.abweichung, isFalse);
    expect(g.blockVlan, 139);
    expect(a.anfragen.last.pfad, '/api/isp/allgemeine-ports/antraege/81/gesehen?port_id=2');
    expect((await api.tkAllgGesehen(82)).abweichung, isTrue);

    expect(tkAbweichungVerlangt(ApiFehler(409, 'x', {'error': 'x', 'abweichung': true})), isTrue);
    expect(tkAbweichungVerlangt(ApiFehler(409, 'x', {'error': 'x'})), isFalse);
    expect(tkAbweichungVerlangt(StateError('x')), isFalse);
  });

  testWidgets('Bewohner: kein Reiter «Technik», keine Technik-Anfrage', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.text('Übersicht'), findsWidgets);
    expect(reiterTechnik, findsNothing);
    expect(find.text('Technik'), findsNothing);
    expect(technikAnfragen(a), isEmpty);
  });

  testWidgets('Technik: Reiter da, auch auf dem geteilten Telefon; Erschliessung mit Zaehlern', (t) async {
    for (final geteilt in [false, true]) {
      final a = await zeigen(t, geteilt: geteilt);
      expect(reiterTechnik, findsOneWidget, reason: 'geteilt: $geteilt');
      expect(technikAnfragen(a), isEmpty, reason: 'erst beim Oeffnen laden');
      await oeffnen(t);
      // Das Menue (am Handy hinter der Kopfzeile) nennt die Seiten mit ihren Zaehlern
      await t.tap(find.byKey(const Key('tk-navi-kopf')));
      await t.pumpAndSettle();
      expect(find.text('Erschliessung (Anträge)'), findsOneWidget);
      expect(find.text('Allgemeine Anschlüsse (Ports)'), findsOneWidget);
      for (final id in ['erschliessung', 'allgemein', 'pvemsg', 'problem']) {
        // je zwei offene Antraege, zwei ungelesene Host-Meldungen, zwei offene Problemmeldungen
        expect(find.descendant(of: tkEintrag(id), matching: find.text('2')), findsOneWidget, reason: id);
      }
      await t.tap(tkEintrag('erschliessung'));
      await t.pumpAndSettle();
      expect(inKarte('erschl-71', '13.2.1'), findsOneWidget);
      expect(inKarte('erschl-71', 'Gewünscht: Glasfaser'), findsOneWidget);
      expect(inKarte('erschl-71', 'Dose im Wohnzimmer gewünscht'), findsOneWidget);
      expect(inKarte('erschl-71', '#71 · STWEG RW13 · hans.beispiel@example.org (Eigentümer) · 2026-12-20'), findsOneWidget);
      expect(inKarte('erschl-72', 'Anschluss #9 besteht schon (geplant). Bitte öffnen und aktiv setzen.'), findsOneWidget);
      expect(find.textContaining('Kontakt nicht mehr gültig'), findsOneWidget);
      // Erledigte und abgelehnte Antraege: nur Anzeige
      expect(inKarte('erschl-70', 'Grund: Leerrohr fehlt'), findsOneWidget);
      expect(inKarte('erschl-70', 'Erledigt'), findsNothing);
      expect(inKarte('erschl-70', 'Ablehnen'), findsNothing);
      // Der Weg zum Anschluss wie im Web (Formular: technik_anschluss_test.dart)
      expect(inKarte('erschl-71', 'Anschluss anlegen …'), findsOneWidget);
      expect(inKarte('erschl-72', 'Öffnen und aktiv setzen …'), findsOneWidget);
      expect(geoeffnet, isEmpty);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('403 vom Server: ruhiger Hinweis statt Liste, nochmals versuchen', (t) async {
    // Die Rolle wurde eben entzogen: /auth/me nennt die Gruppe noch, die Endpunkte antworten schon 403.
    final a = await zeigen(t);
    const nein = (status: 403, json: {'error': 'Nur Technik/Präsident'});
    a.erzwungenImmer['GET /api/isp/erschliessung'] = nein; // auch der Zaehler und die Aufgaben fragen dort
    await oeffnen(t);
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('erschl-71')), findsNothing);
    a.erzwungenImmer.clear();
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('erschl-71')), findsOneWidget);
    // Auch der zweite Reiter
    a.erzwungen['GET /api/isp/allgemeine-ports'] = nein;
    await tkOeffnen(t, 'Allgemeine Anschlüsse (Ports)');
    expect(find.textContaining('Keine Berechtigung'), findsOneWidget);
    expect(find.text('Allgemeinen Anschluss erfassen'), findsNothing);
  });

  testWidgets('Erschliessung: Erledigt nur mit aktivem Anschluss; Ablehnen verlangt den Grund', (t) async {
    final a = await zeigen(t);
    await oeffnen(t);
    await t.tap(inKarte('erschl-71', 'Erledigt'));
    await t.pumpAndSettle();
    expect(find.text('Antrag abschliessen?'), findsOneWidget);
    expect(find.text('Erschliessung 13.2.1 als erledigt markieren.'), findsOneWidget);
    expect(find.text('Geht nur, wenn der Anschluss für die Wohnung angelegt und aktiv ist.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Erledigt'));
    await t.pumpAndSettle();
    expect(find.textContaining('noch keinen aktiven Anschluss'), findsOneWidget);
    expect(a.tk.erschl.first['status'], 'beantragt');

    a.tk.erschl.first['anschluss_aktiv'] = true;
    await t.tap(inKarte('erschl-71', 'Erledigt'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Erledigt'));
    await t.pumpAndSettle();
    expect(a.tk.erschl.first['status'], 'erledigt');
    expect(inKarte('erschl-71', 'Erledigt'), findsNothing);
    expect(inKarte('erschl-71', 'erledigt'), findsOneWidget);

    await t.tap(inKarte('erschl-72', 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag ablehnen?'), findsOneWidget);
    expect(find.text('Die Person sieht die Ablehnung und den Grund.'), findsOneWidget);
    final ja = find.widgetWithText(FilledButton, 'Ablehnen');
    expect(t.widget<FilledButton>(ja).onPressed, isNull); // ohne Grund gesperrt
    await t.enterText(find.byType(TextField), 'Objekt hat keinen Kontakt mehr');
    await t.pump();
    await t.tap(ja);
    await t.pumpAndSettle();
    final p = a.anfragen.lastWhere((x) => x.methode == 'POST');
    expect(p.pfad, '/api/isp/erschliessung/72/ablehnen');
    expect(p.koerper, {'grund': 'Objekt hat keinen Kontakt mehr'});
    expect(inKarte('erschl-72', 'Grund: Objekt hat keinen Kontakt mehr'), findsOneWidget);
  });

  testWidgets('Abbrechen im Dialog: nichts geht an den Server', (t) async {
    final a = await zeigen(t);
    await oeffnen(t, reiter: 'Allgemeine Anschlüsse (Ports)');
    for (final (karte, knopf) in [('allg-antrag-81', 'Ablehnen'), ('allg-antrag-80', 'Entziehen'), ('allg-port-3', 'Löschen'), ('allg-antrag-81', 'Bewilligen')]) {
      await t.tap(inKarte(karte, knopf));
      await t.pumpAndSettle();
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
    }
    expect(technikAnfragen(a).where((x) => x.methode != 'GET'), isEmpty);
  });

  testWidgets('Allgemeine Ports: Freigeben, wenn UniFi das Geraet am Port sieht', (t) async {
    final a = await zeigen(t);
    await oeffnen(t, reiter: 'Allgemeine Anschlüsse (Ports)');
    expect(inKarte('allg-antrag-81', 'Kühltruhe Keller'), findsOneWidget);
    expect(inKarte('allg-antrag-81', '#81 · 13.EG.2 · nora.neu@example.org'), findsOneWidget);
    expect(inKarte('allg-antrag-82', 'Ort (nicht in der Liste): Waschküche Haus 9, neben dem Fenster'), findsOneWidget);
    expect(inKarte('allg-port-2', 'Haus 13 · sw-haus13 :7'), findsOneWidget);
    expect(inKarte('allg-port-2', '02:aa:00:00:00:80 · 100.64.139.11 · Wetterstation · 13.1.1'), findsOneWidget);
    expect(inKarte('allg-port-3', 'Keine bewilligten Geräte.'), findsOneWidget);

    await t.tap(inKarte('allg-antrag-81', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät bewilligen'), findsOneWidget);
    expect(find.textContaining('bekommt das Gerät eine feste Adresse aus dem Bereich der Wohnung (UniFi)'), findsOneWidget);
    expect(find.text('UniFi sieht das Gerät an diesem Port.'), findsOneWidget);
    expect(find.textContaining('(VLAN 139)'), findsOneWidget);
    // An der Dose haengt schon ein Geraet einer anderen Wohnung
    expect(find.textContaining('Achtung: an dieser Dose ist schon ein Gerät von 13.1.1 bewilligt.'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät bewilligen'), findsNothing);
    final p = a.anfragen.lastWhere((x) => x.methode == 'POST');
    expect(p.pfad, '/api/isp/allgemeine-ports/antraege/81/freigeben');
    expect(p.koerper, {'port_id': 2, 'ip': '100.64.139.21', 'abweichung_ok': false});
    expect(inKarte('allg-antrag-81', 'Entziehen'), findsOneWidget);
    expect(inKarte('allg-port-2', '02:aa:00:00:00:81 · 100.64.139.21 · Kühltruhe Keller · 13.EG.2'), findsOneWidget);
  });

  testWidgets('Allgemeine Ports: Abweichung nur mit ausdruecklichem Haken', (t) async {
    final a = await zeigen(t);
    await oeffnen(t, reiter: 'Allgemeine Anschlüsse (Ports)');
    await t.tap(inKarte('allg-antrag-82', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Ort laut Antrag: Waschküche Haus 9, neben dem Fenster.'), findsOneWidget);
    // Ohne Port geht nichts an den Server
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte den allgemeinen Anschluss wählen.'), findsOneWidget);
    expect(technikAnfragen(a).where((x) => x.methode == 'POST'), isEmpty);
    // Port waehlen: nur aktive stehen zur Wahl
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    expect(find.text('Veloraum, Dose links'), findsOneWidget); // nur in der Liste dahinter, nicht im Menue
    await t.tap(find.text('Zivilschutz Nord, Dose 3').last);
    await t.pumpAndSettle();
    expect(a.anfragen.last.pfad, '/api/isp/allgemeine-ports/antraege/82/gesehen?port_id=2');
    expect(find.text('UniFi sieht das Gerät gerade nirgends.'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    // Ohne Haken lehnt der Server ab
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Bitte prüfen und die Abweichung bestätigen.'), findsOneWidget);
    expect(a.tk.antraege[1]['status'], 'beantragt');
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät bewilligen'), findsNothing);
    expect(a.anfragen.lastWhere((x) => x.methode == 'POST').koerper, {'port_id': 2, 'ip': '100.64.99.62', 'abweichung_ok': true});
    expect(a.tk.antraege[1]['status'], 'aktiv');
  });

  testWidgets('Allgemeine Ports: fremde Dose sperrt; Ablehnen und Entziehen mit Grund', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.gesehenAn[81] = 'fremd');
    await oeffnen(t, reiter: 'Allgemeine Anschlüsse (Ports)');
    await t.tap(inKarte('allg-antrag-81', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Das Gerät hängt an der Dose einer anderen Wohnung. Bewilligen ist so nicht möglich.'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät bewilligen'), findsOneWidget); // bleibt offen
    expect(a.tk.antraege.first['status'], 'beantragt');
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();

    await t.tap(inKarte('allg-antrag-81', 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Kühltruhe Keller (02:aa:00:00:00:81) für 13.EG.2 ablehnen.'), findsOneWidget);
    expect(find.text('Am Netz ändert sich nichts.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Dose gehört nicht dazu');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((x) => x.methode == 'POST').koerper, {'grund': 'Dose gehört nicht dazu'});
    expect(inKarte('allg-antrag-81', 'Grund: Dose gehört nicht dazu'), findsOneWidget);
    expect(inKarte('allg-antrag-81', 'Bewilligen'), findsNothing);

    await t.tap(inKarte('allg-antrag-80', 'Entziehen'));
    await t.pumpAndSettle();
    expect(find.text('Bewilligung entziehen?'), findsOneWidget);
    expect(find.textContaining('Die feste Adresse wird gelöscht (UniFi)'), findsOneWidget);
    expect(find.text('Die MAC verschwindet aus der Liste des allgemeinen Anschlusses.'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Entziehen')).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'Gerät ist weg');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Entziehen'));
    await t.pumpAndSettle();
    final p = a.anfragen.lastWhere((x) => x.methode == 'POST');
    expect(p.pfad, '/api/isp/allgemeine-ports/antraege/80/entziehen');
    expect(p.koerper, {'grund': 'Gerät ist weg'});
    expect(inKarte('allg-antrag-80', 'entzogen'), findsOneWidget);
    expect(inKarte('allg-port-2', 'Keine bewilligten Geräte.'), findsOneWidget);
  });

  testWidgets('Allgemeine Ports: Port erfassen, stilllegen, loeschen', (t) async {
    final a = await zeigen(t);
    await oeffnen(t, reiter: 'Allgemeine Anschlüsse (Ports)');
    await t.tap(find.text('Allgemeinen Anschluss erfassen'));
    await t.pumpAndSettle();
    expect(find.text('Neuer allgemeiner Anschluss'), findsOneWidget);
    Finder feld(String name) => find.widgetWithText(TextField, name);
    // Der Server prueft: ohne Bezeichnung bleibt das Formular offen
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.textContaining('Bezeichnung fehlt oder ist zu lang'), findsOneWidget);
    await t.enterText(feld('Bezeichnung (so sehen sie die Bewohner)'), 'Bastelraum, Dose 1');
    await t.enterText(feld('Haus'), '11');
    await t.enterText(feld('Switch'), 'sw-haus11');
    await t.enterText(feld('Port'), '14');
    await t.enterText(feld('Notiz (nur Technik)'), 'hinter dem Regal');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Neuer allgemeiner Anschluss'), findsNothing);
    final neu = a.anfragen.lastWhere((x) => x.methode == 'POST');
    expect(neu.pfad, '/api/isp/allgemeine-ports');
    expect(neu.koerper, {'bezeichnung': 'Bastelraum, Dose 1', 'haus': '11', 'switch_name': 'sw-haus11', 'switch_port': '14', 'notiz': 'hinter dem Regal', 'aktiv': true});
    expect(inKarte('allg-port-4', 'Haus 11 · sw-haus11 :14'), findsOneWidget);
    expect(inKarte('allg-port-4', 'hinter dem Regal'), findsOneWidget);

    // Bearbeiten: stilllegen
    await t.tap(inKarte('allg-port-4', 'Bearbeiten'));
    await t.pumpAndSettle();
    expect(find.text('Allgemeinen Anschluss bearbeiten'), findsOneWidget);
    expect(t.widget<TextField>(feld('Switch')).controller!.text, 'sw-haus11');
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    final put = a.anfragen.lastWhere((x) => x.methode == 'PUT');
    expect(put.pfad, '/api/isp/allgemeine-ports/4');
    expect((put.koerper as Map)['aktiv'], isFalse);
    expect(inKarte('allg-port-4', 'Haus 11 · sw-haus11 :14 · stillgelegt'), findsOneWidget);

    // Loeschen: mit Antraegen lehnt der Server ab, ohne geht es
    await t.tap(inKarte('allg-port-2', 'Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Allgemeinen Anschluss löschen?'), findsOneWidget);
    expect(find.text('„Zivilschutz Nord, Dose 3“ aus der Liste der allgemeinen Anschlüsse löschen.'), findsOneWidget);
    expect(find.text('Am Switch wird nichts umgestellt.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(find.textContaining('bitte stilllegen statt löschen'), findsOneWidget);
    expect(find.byKey(const ValueKey('allg-port-2')), findsOneWidget);
    await t.tap(inKarte('allg-port-4', 'Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((x) => x.methode == 'DELETE').pfad, '/api/isp/allgemeine-ports/4');
    expect(find.byKey(const ValueKey('allg-port-4')), findsNothing);
  });

  testWidgets('Anmeldung mit der Karte: Bestaetigung per E-Mail wird gezeigt, nichts ist passiert', (t) async {
    final a = await zeigen(t);
    await oeffnen(t, reiter: 'Allgemeine Anschlüsse (Ports)');
    a.tk.perEmail = true;
    await t.tap(inKarte('allg-antrag-80', 'Entziehen'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Gerät ist weg');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Entziehen'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(a.tk.antraege.last['status'], 'aktiv');
    expect(inKarte('allg-antrag-80', 'Entziehen'), findsOneWidget);

    a.tk.perEmail = true;
    await t.tap(inKarte('allg-antrag-81', 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(find.text('Gerät bewilligen'), findsNothing);
    expect(a.tk.antraege.first['status'], 'beantragt');
  });
}
