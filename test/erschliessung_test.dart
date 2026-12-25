// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_internet/attrappe_erschliessung.dart';
import 'package:rosenweg_internet/daten_erschliessung.dart';

void main() {
  const pfad = '/api/isp/erschliessung/me';

  test('Bemerkung wie der Server: freiwillig, Zeilenumbruch erlaubt, keine spitzen Klammern', () {
    expect(erschlBemerkungFehler(''), isNull);
    expect(erschlBemerkungFehler('Dose im Wohnzimmer\nlinks vom Fenster'), isNull);
    expect(erschlBemerkungFehler('a<b'), isNotNull);
    expect(erschlBemerkungFehler('x' * 1001), isNotNull);
  });

  test('Daten lesen: Wohnung oder Raume, Arten und Kostenhinweis kommen vom Server', () {
    final at = ErschlAttrappe();
    final d = ErschlDaten.aus(at.anfrage('GET', pfad, {}, ohneAnschluss: true)!.json as Map<String, dynamic>);
    expect(d.objekte.single.bezeichnung, 'RW11-2.OG');
    expect(d.arten.map((a) => a.wert), ['glasfaser', 'lan', 'wlan-only', 'tv-only']);
    expect(d.kostenHinweis, ErschlAttrappe.kostenHinweis);
    expect(d.beantragbar, isTrue);
    expect(d.leer, isFalse);
    // mit Anschluss: nichts zu zeigen
    final mit = ErschlDaten.aus(at.anfrage('GET', pfad, {}, ohneAnschluss: false)!.json as Map<String, dynamic>);
    expect(mit.leer, isTrue);
    expect(mit.beantragbar, isFalse);
    // ohne Kostenhinweis vom Server bietet die App keinen Antrag an
    expect(ErschlDaten.aus({'objekte': [{'wohnung_id': 1, 'bezeichnung': 'A'}], 'arten': ErschlAttrappe.arten}).beantragbar, isFalse);
    expect(const ErschlDaten().leer, isTrue);
  });

  test('Antrag lesen: Grund nur wie geliefert, Statustexte', () {
    final a = ErschlAntrag.aus({'id': 3, 'wohnung_id': 80, 'objekt': 'RW11-2.OG', 'art': 'lan', 'art_text': 'LAN (Netzwerkkabel)', 'status': 'abgelehnt', 'ablehnung_grund': 'Kein Leerrohr'})!;
    expect(a.statusText, 'Abgelehnt');
    expect(a.grund, 'Kein Leerrohr');
    expect(a.offen, isFalse);
    expect(ErschlAntrag.aus({'id': 4, 'status': 'erledigt'})!.statusText, 'Erledigt – der Anschluss ist angelegt');
    expect(ErschlAntrag.aus({'id': 5, 'status': 'zurueckgezogen'})!.statusText, 'Zurückgezogen');
    expect(ErschlAntrag.aus({'id': 5, 'status': 'zurueckgezogen'})!.offen, isFalse);
    expect(ErschlAntrag.aus({'status': 'beantragt'}), isNull);
  });

  test('Attrappe: Regeln wie der Server; unbekannte Funktion = 404', () {
    final at = ErschlAttrappe();
    Map<String, dynamic> k({Object? objekt = 80, String art = 'lan', Object? gelesen = true}) =>
        {'wohnung_id': objekt, 'art': art, 'bemerkung': '', 'kosten_gelesen': gelesen};
    expect(at.anfrage('POST', pfad, k(objekt: null), ohneAnschluss: true)!.status, 400);
    expect(at.anfrage('POST', pfad, k(art: 'kupfer'), ohneAnschluss: true)!.status, 400);
    expect(at.anfrage('POST', pfad, k(gelesen: false), ohneAnschluss: true)!.status, 400);
    expect(at.anfrage('POST', pfad, k(gelesen: 'true'), ohneAnschluss: true)!.status, 400); // genau true
    expect(at.anfrage('POST', pfad, k(objekt: 81), ohneAnschluss: true)!.status, 403);
    expect(at.anfrage('POST', pfad, k(), ohneAnschluss: false)!.status, 403);
    expect(at.anfrage('POST', pfad, k(), ohneAnschluss: true)!.status, 200);
    expect(at.anfrage('POST', pfad, k(), ohneAnschluss: true)!.status, 409); // laeuft schon
    // mit offenem Antrag ist das Wohnung oder Raum nicht mehr waehlbar
    expect((at.anfrage('GET', pfad, {}, ohneAnschluss: true)!.json as Map)['objekte'], isEmpty);
    expect(at.anfrage('DELETE', '$pfad/999', {}, ohneAnschluss: true)!.status, 404);
    // zurueckziehen: der Antrag bleibt als «zurueckgezogen» stehen, das Wohnung oder Raum ist wieder waehlbar
    expect(at.anfrage('DELETE', '$pfad/${at.antraege.single['id']}', {}, ohneAnschluss: true)!.status, 200);
    expect(at.antraege.single['status'], 'zurueckgezogen');
    expect((at.anfrage('GET', pfad, {}, ohneAnschluss: true)!.json as Map)['objekte'], isNotEmpty);
    // danach: aus der eigenen Liste nehmen
    expect(at.anfrage('DELETE', '$pfad/${at.antraege.single['id']}', {}, ohneAnschluss: true)!.status, 200);
    expect(at.antraege, isEmpty);
    expect(at.anfrage('GET', '/api/isp/anderes', {}, ohneAnschluss: true), isNull);
    at.vorhanden = false;
    expect(at.anfrage('GET', pfad, {}, ohneAnschluss: true)!.status, 404);
  });
}
