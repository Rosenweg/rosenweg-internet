// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_internet/attrappe_allgemein.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_allgemein.dart';

void main() {
  test('MAC lesen und pruefen wie der Server', () {
    expect(allgMacLesen('AA-BB-CC-00-11-22'), 'aa:bb:cc:00:11:22');
    expect(allgMacLesen('aabb.cc00.1122'), 'aa:bb:cc:00:11:22');
    expect(allgMacLesen('aa:bb'), isNull);
    expect(allgMacFehler('02:aa:00:00:00:01'), isNull);
    expect(allgMacFehler('01:00:5e:00:00:01'), 'Das ist keine Geräte-MAC');
    expect(allgMacFehler('00:00:00:00:00:00'), 'Das ist keine Geräte-MAC');
    expect(allgMacFehler('ff:ff:ff:ff:ff:ff'), 'Das ist keine Geräte-MAC');
    expect(allgMacFehler(''), 'Keine gültige MAC-Adresse');
  });

  test('Name und Ort', () {
    expect(allgNameFehler('Access Point'), isNull);
    expect(allgNameFehler('  '), isNotNull);
    expect(allgNameFehler('a<b'), isNotNull);
    expect(allgNameFehler('x' * 81), isNotNull);
    expect(allgOrtFehler('Veloraum'), isNull);
    expect(allgOrtFehler(''), isNotNull);
    expect(allgOrtFehler('x' * 201), isNotNull);
  });

  test('Daten lesen; freie Adressen ohne die schon vorgesehenen', () {
    final at = AllgAttrappe();
    final d = AllgDaten.aus(at.anfrage('GET', '/api/isp/allgemeine-ports/me', {})!.json as Map<String, dynamic>);
    expect(d.ports.map((p) => p.titel), ['Haus 13 – Zivilschutz Nord, Dose 3', 'Haus 9 – Veloraum, Dose links']);
    expect(d.antraege.length, 2);
    expect(d.antraege.first.statusText, 'Aktiv');
    // Angaben fuers Einrichten von Hand: nur beim aktiven Geraet, samt IPv6
    expect(d.antraege.first.angaben?['gateway'], '100.64.99.1');
    expect(v6Zeilen(d.antraege.first.angaben?['ipv6']).map((z) => z.$1), contains('IPv6-Gateway'));
    expect(d.antraege.last.angaben, isNull);
    expect(d.antraege.first.wo, 'Zivilschutz Nord, Dose 3');
    expect(d.antraege.last.wo, 'Ort: Waschküche Haus 9, neben dem Fenster');
    expect(d.antraege.last.offen, isFalse);
    expect(d.anschluesse.single.name, 'RW9-3.OG');
    expect(d.leer, isFalse);
    const anschluss = Anschluss(
      id: 1,
      name: 'RW9-3.OG',
      adressblock: Adressblock(adressen: [
        BlockAdresse(ip: '100.64.99.49', technik: true),
        BlockAdresse(ip: '100.64.99.60', belegt: true),
        BlockAdresse(ip: '100.64.99.61'), // im aktiven Antrag vorgesehen
        BlockAdresse(ip: '100.64.99.62'), // nur im abgelehnten Antrag: wieder frei
        BlockAdresse(ip: '100.64.99.63'),
      ]),
    );
    expect(d.freieAdressen(anschluss), ['100.64.99.62', '100.64.99.63']);
    expect(d.freieAdressen(null), isEmpty);
    expect(const AllgDaten().leer, isTrue);
  });

  test('Attrappe: Regeln wie der Server; unbekannte Funktion = 404', () {
    final at = AllgAttrappe();
    Map<String, dynamic> k({Object? port = 2, String ort = '', String mac = '02:aa:00:00:00:50', String ip = '100.64.99.63'}) =>
        {'subscriber_id': 1, 'port_id': port, 'ort': ort, 'bezeichnung': 'Test', 'mac': mac, 'ip': ip};
    const pfad = '/api/isp/allgemeine-ports/me';
    expect(at.anfrage('POST', pfad, k(port: null))!.status, 400);
    expect(at.anfrage('POST', pfad, k(ort: 'beides'))!.status, 400);
    expect(at.anfrage('POST', pfad, k(port: 99))!.status, 400);
    expect(at.anfrage('POST', pfad, k(mac: '02:aa:00:00:00:41'))!.status, 409); // schon aktiv
    expect(at.anfrage('POST', pfad, k(ip: '100.64.99.61'))!.status, 409); // Adresse schon vorgesehen
    expect(at.anfrage('POST', pfad, k(ip: '10.0.0.1'))!.status, 400);
    expect(at.anfrage('POST', pfad, k())!.status, 200);
    expect(at.anfrage('DELETE', '$pfad/999', {})!.status, 404);
    expect(at.anfrage('GET', '/api/isp/anderes', {}), isNull);
    at.vorhanden = false;
    expect(at.anfrage('GET', pfad, {})!.status, 404);
  });
}
