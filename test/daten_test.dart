// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/seiten/anschluss.dart';
import 'package:rosenweg_internet/speedtest.dart';
import 'package:rosenweg_internet/stoerung.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  test('IPv6-Angaben: Zeilen aus dem, was der Server liefert; ohne Gateway nichts', () {
    const v6 = {'praefix': '2a02:16a:1400:15::/64', 'praefixlaenge': 64, 'gateway': '2a02:16a:1400:15::1', 'gateway_link_local': 'fe80::1:2ff:fe03:405', 'dns': ['2a02:16a:1400:15::1'], 'automatisch': true};
    expect(v6Zeilen(v6), [
      ('IPv6-Netz', '2a02:16a:1400:15::/64'),
      ('IPv6-Präfixlänge', '/64'),
      ('IPv6-Gateway', '2a02:16a:1400:15::1'),
      ('IPv6-Gateway (Link-Local)', 'fe80::1:2ff:fe03:405'),
      ('IPv6-DNS', '2a02:16a:1400:15::1'),
    ]);
    // Aelterer Server (Feld fehlt), Netz ohne IPv6 (null) oder unvollstaendig: keine Zeile, nichts geraten.
    expect(v6Zeilen(null), isEmpty);
    expect(v6Zeilen(const {'praefix': '2a02:16a:1400:15::/64'}), isEmpty);
    expect(v6Zeilen(const {'gateway': '2a02:16a:1400:15::1', 'gateway_link_local': null, 'dns': []}), [('IPv6-Gateway', '2a02:16a:1400:15::1')]);
  });

  test('IPv6 fuer eigenen Router: WAN-Angaben mit der Adresse des Routers', () {
    final a = V6Antrag.aus({
      'id': 1, 'subscriber_id': 1, 'geraet_mac': '00:11:22:33:44:55', 'status': 'aktiv',
      'einrichtung': {
        'praefix': '2a02:16a:1400:f900::/60',
        'wan': {'adresse': '2a02:16a:1400:15:211:22ff:fe33:4455', 'praefix': '2a02:16a:1400:15::/64', 'praefixlaenge': 64, 'gateway': '2a02:16a:1400:15::1', 'gateway_link_local': null, 'dns': ['2a02:16a:1400:15::1']},
      },
    });
    expect(a.wanZeilen.first, ('Adresse des Routers', '2a02:16a:1400:15:211:22ff:fe33:4455'));
    expect(a.wanZeilen.map((z) => z.$1), ['Adresse des Routers', 'IPv6-Netz', 'IPv6-Präfixlänge', 'IPv6-Gateway', 'IPv6-DNS']);
    // Aelterer Server ohne «wan»: kein Kasten.
    expect(V6Antrag.aus({'id': 2, 'subscriber_id': 1, 'geraet_mac': 'x', 'status': 'aktiv', 'einrichtung': {'praefix': 'p'}}).wanZeilen, isEmpty);
  });

  test('WLAN-QR: Sonderzeichen werden maskiert, Gast ohne Passwort', () {
    expect(wlanQrText('Rosenweg', 'abc'), 'WIFI:T:WPA;S:Rosenweg;P:abc;;');
    expect(wlanQrText('Ro;se', r'a\b;c,d"e:f'), r'WIFI:T:WPA;S:Ro\;se;P:a\\b\;c\,d\"e\:f;;');
    expect(wlanQrText('Rosenweg-Guest', null), 'WIFI:T:nopass;S:Rosenweg-Guest;;');
    expect(wlanQrText('Rosenweg-Guest', ''), 'WIFI:T:nopass;S:Rosenweg-Guest;;');
  });

  test('WLAN-Karten: Art aus den Feldern der API (Haus, Kooperation, eigenes Netz)', () {
    final d = WlanDaten.aus({
      'ssid': 'Rosenweg',
      'wlans': [
        {'hausNr': 13, 'password': 'p1', 'network': 'RW13-Clients', 'vlan': 139, 'rolle': 'bewohner'},
        {'hausNr': null, 'isRkClients': true, 'password': 'p2', 'network': 'RK-Clients', 'vlan': 9},
        {'hausNr': null, 'isUserVlan': true, 'password': 'p3', 'network': 'Werkstatt', 'vlan': 1001, 'rolle': 'mitnutzer', 'ownerEmail': 'a@example.org'},
      ],
      'guest': {'ssid': 'Rosenweg-Guest', 'password': null},
    });
    expect(d.karten.map((k) => k.art), [WlanArt.haus, WlanArt.kooperation, WlanArt.eigenesNetz]);
    expect(d.karten[0].titel, 'Rosenweg 13');
    expect(d.karten[2].antragsteller, isFalse);
    expect(d.karten[2].hinweis, contains('a@example.org'));
    expect(d.gastSsid, 'Rosenweg-Guest');
  });

  test('Anschluss: Adressblock, Gastnetz und was sich reservieren laesst', () {
    final a = Anschluss.aus({
      'id': 1,
      'label': 'RW9-3.OG',
      'switch': 'sw-haus9',
      'port': 12,
      'gastnetz': true,
      'adressblock': {
        'einheit_nr': 3,
        'vlan': 99,
        'netz': '100.64.99.0/24',
        'angaben': {'maske': '255.255.255.0', 'praefix': 24, 'gateway': '100.64.99.1', 'dns': ['100.64.99.1']},
        'adressen': [
          {'ip': '100.64.99.30', 'zweck': 'Usernetz-Router', 'technik': true, 'belegt': true, 'quelle': 'technik'},
          {'ip': '100.64.99.31', 'belegt': true, 'quelle': 'reservierung', 'mac': 'D8:3A:DD:10:20:31', 'name': 'Drucker', 'reserviert': true, 'eigene_reservierung_id': 21},
          {'ip': '100.64.99.32', 'belegt': true, 'quelle': 'client', 'mac': '3c:22:fb:10:20:32', 'name': 'laptop'},
          {'ip': '100.64.99.33', 'belegt': true, 'quelle': 'client', 'mac': 'd8:3a:dd:10:20:31'},
          {'ip': '100.64.99.34', 'belegt': true, 'quelle': 'client', 'mac': 'kaputt'},
          {'ip': '100.64.99.35', 'belegt': false},
        ],
      },
    });
    expect(a.gastnetz, isTrue);
    expect(a.hatPort, isTrue);
    final b = a.adressblock!;
    expect(b.bereich, '100.64.99.30 – 100.64.99.35');
    expect(b.freie.map((x) => x.ip), ['100.64.99.35']);
    expect(b.adressen.map((x) => x.statusText), ['reserviert', 'belegt (reserviert)', 'belegt', 'belegt', 'belegt', 'frei']);
    // Ein reserviertes Geraet, das gerade laeuft: der Server meldet quelle client + reserviert.
    expect(BlockAdresse.aus({'ip': '100.64.99.36', 'belegt': true, 'quelle': 'client', 'reserviert': true, 'eigene_reservierung_id': 5}).statusText, 'belegt (reserviert)');
    expect(mehrzahl('4 Gerät(e) im VLAN, keine MAC hinterlegt'), '4 Geräte im VLAN, keine MAC hinterlegt');
    expect(mehrzahl('1 Gerät(e) im VLAN'), '1 Gerät im VLAN');
    expect(b.adressen[1].eigeneReservierung, 21);
    expect(b.adressen[1].mac, 'd8:3a:dd:10:20:31');
    // festhalten: nur ein laufendes Geraet ohne Reservierung, mit sauberer MAC, die noch keine Reservierung hat
    expect(b.adressen.map(b.festhaltbar), [null, null, '3c:22:fb:10:20:32', null, null, null]);

    final ohne = Anschluss.aus({'id': 2, 'adressblock': null, 'adressblock_hinweis': 'Deine Wohnung hat noch keine festen Adressen'});
    expect(ohne.adressblock, isNull);
    expect(ohne.adressblockHinweis, 'Deine Wohnung hat noch keine festen Adressen');
    expect(ohne.hatPort, isFalse);
    expect(bezeichnungFehler(''), isNotNull);
    expect(bezeichnungFehler('<b>'), isNotNull);
    expect(bezeichnungFehler('Drucker Büro'), isNull);
  });

  test('VPN-Konto: VLAN aus den Notizen, Name, gesperrt', () {
    final k = VpnKonto.aus({'id': 4, 'bezeichnung': 'Handy', 'notizen': 'vlan=99 name=Handy', 'assigned_ip': '100.64.99.9', 'gesperrt': true, 'gesperrt_grund': 'ausgezogen', 'schluessel': 'geraet'});
    expect(k.vlan, 99);
    expect(k.gesperrt, isTrue);
    expect(k.bezeichnung, 'Handy');
    expect(vpnNameFuerApi('Handy von Max (Büro)'), 'Handy von Max -B-ro-');
    expect(vpnNameFuerApi('   '), 'Konto');
    expect(vpnNameFuerApi('x' * 100).length, 80);
  });

  test('MAC: Eingabeformen, Gruppen-Adresse und Sonderfaelle wie die API', () {
    expect(macNormal('94:2A:6F:1C:3B:AF'), '94:2a:6f:1c:3b:af');
    expect(macNormal('94-2a-6f-1c-3b-af'), '94:2a:6f:1c:3b:af');
    expect(macNormal('942a.6f1c.3baf'), '94:2a:6f:1c:3b:af');
    expect(macNormal('zz'), isNull);
    expect(macFehler('94:2a:6f:1c:3b:af'), isNull);
    expect(macFehler('01:00:5e:00:00:01'), isNotNull);
    expect(macFehler('00:00:00:00:00:00'), isNotNull);
    expect(macFehler('ff:ff:ff:ff:ff:ff'), isNotNull);
  });

  test('Welle 7b: Felder wie im Web (STWEG, Wartung fuer alle, VPN, Mailbox, WLAN-Reihenfolge, Adress-Vorschlag)', () {
    expect(Anschluss.aus({'id': 1, 'label': 'RW9-3.OG', 'stweg': 'RW9'}).stweg, 'RW9');
    final w = Wartung.aus({'id': 6, 'title': 'Update', 'status': 'active', 'auto_source': 'unifi_device_update'}, meinHaus: false);
    expect(w.marke, 'Störung/Wartung läuft (UniFi-Update erkannt)');
    expect(w.automatisch, isTrue);
    expect(Wartung.aus({'id': 7, 'title': 'Umbau', 'status': 'planned', 'auto_source': 'manual'}).automatisch, isFalse);
    expect(const Lage(wartungen: [Wartung(id: 1, titel: 'a'), Wartung(id: 2, titel: 'b', meinHaus: false)]).meine.map((x) => x.id), [1]);
    expect(const Lage(internet: true, mail: false, web: true).alleDiensteOk, isFalse);
    expect(const Lage().alleDiensteOk, isTrue); // nicht abgefragt zaehlt nicht als Stoerung
    final v = VpnKonto.aus({'id': 2, 'backend': 'wireguard', 'username': 'peer-2', 'schluessel': 'server', 'gesperrt': false});
    expect((v.backend, v.benutzer, v.vomServerAbrufbar), ('wireguard', 'peer-2', true));
    expect(VpnKonto.aus({'id': 1, 'schluessel': 'geraet'}).vomServerAbrufbar, isFalse);
    expect(VpnKonto.aus({'id': 3, 'schluessel': 'server', 'gesperrt': true}).vomServerAbrufbar, isFalse);
    final m = Mailbox.aus({'id': 1, 'local_part': 'erika', 'domain': 'beispiel.example', 'status': 'approved', 'auto_approved': true, 'full_name': 'Erika Muster', 'approval_reason': 'ok'});
    expect((m.auto, m.name, m.grund, m.imapHost, m.imapPort, m.smtpHost, m.smtpPort), (true, 'Erika Muster', 'ok', 'imap.beispiel.example', 993, 'smtp.beispiel.example', 465));
    expect(Mailbox.aus({'id': 2, 'local_part': 'a', 'domain': 'b.example', 'imap_sni_hostname': 'mx.b.example', 'imap_port': 1993}).imapHost, 'mx.b.example');
    expect(mailLokalVorschlag('Zoë Müller-Weiß'), 'zoe.muller-weiss');
    expect(mailLokalVorschlag(null), '');
    final wl = WlanDaten.aus({
      'ssid': 'Rosenweg',
      'wlans': [
        {'isUserVlan': true, 'vlan': 905, 'network': 'Werkstatt', 'password': 'x'},
        {'isRkClients': true, 'vlan': 30, 'network': 'RK-Clients', 'password': 'y'},
        {'hausNr': 9, 'vlan': 99, 'network': 'RW9-Clients', 'password': 'z'},
      ],
    });
    expect(wl.karten.map((k) => k.art), [WlanArt.haus, WlanArt.kooperation, WlanArt.eigenesNetz]);
    expect(wl.karten.first.vlanZeile, 'VLAN 99 · RW9-Clients');
  });

  test('Stoerungsmeldung: Kategorie netzwerk, Anschluss und Messung, ohne MAC', () {
    final a = Anschluss.aus({'id': 1, 'label': 'RW9-3.OG', 'vlan': 99, 'zustand': 'fehler', 'mac': '94:2a:6f:1c:3b:af', 'grund': 'fremde MAC auf 100.64.99.50'});
    final u = stoerungsUri(anschluss: a, messung: Messung(zeit: DateTime(2026, 11, 28, 14, 5), downMbps: 412.3, upMbps: 8.25, pingMs: 3.4, verbindung: 'WLAN'));
    expect(u.host, 'pwa.rosenweg4303.ch');
    expect(u.path, '/reparatur/');
    expect(u.queryParameters['kategorie'], 'netzwerk');
    final t = u.queryParameters['text']!;
    expect(t, contains('RW9-3.OG (VLAN 99)'));
    expect(t, contains('Zustand: Fehler'));
    expect(t, contains('28.11. 14:05 (WLAN): 412 Mbit/s runter, 8,3 rauf, Ping 3,4 ms'));
    expect(t, isNot(contains('94:2a')));
    expect(t, isNot(contains('fremde MAC')));
    expect(u.toString().length, lessThan(1000));
    expect(stoerungsUri().queryParameters['text'], startsWith('Internet-Störung.'));
  });

  group('Speedtest gegen einen LibreSpeed-Nachbau auf dem eigenen Rechner', () {
    late HttpServer server;
    final pfade = <String>[];
    final block = Uint8List(64 * 1024)..fillRange(0, 64 * 1024, 7);

    setUp(() async {
      pfade.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        pfade.add('${r.method} ${r.uri.path}');
        if (r.uri.path.endsWith('garbage.php')) {
          r.response.headers.contentType = ContentType.binary;
          // Ein fertiger Block, in Portionen gesendet: Server und Messung teilen sich im Test
          // einen Isolate. 200 frisch gebaute Listen am Stueck haben auf einem langsamen oder
          // belasteten Rechner das kurze Messfenster blockiert (Download unter 1 Mbit/s).
          for (var i = 0; i < 200; i++) {
            r.response.add(block);
            if (i % 8 == 7) await r.response.flush().catchError((_) {});
          }
          await r.response.close().catchError((_) {});
        } else {
          await r.drain<void>();
          r.response.statusCode = 200;
          await r.response.close();
        }
      });
    });
    tearDown(() => server.close(force: true));

    test('misst Ping, Download und Upload', () async {
      final st = Speedtest(
          adresse: 'http://127.0.0.1:${server.port}/backend', dauer: const Duration(milliseconds: 500), parallel: 2, verbindung: () async => 'Kabel');
      final phasen = <String>[];
      final m = await st.messen(stand: (p, w) => phasen.add(p));
      expect(m.pingMs, greaterThan(0));
      expect(m.downMbps, greaterThan(1));
      expect(m.upMbps, greaterThan(1));
      expect(m.verbindung, 'Kabel');
      expect(phasen.first, 'Ping');
      expect(pfade.where((p) => p == 'GET /backend/empty.php'), hasLength(8));
      expect(pfade.where((p) => p == 'POST /backend/empty.php'), isNotEmpty);
      expect(pfade.where((p) => p == 'GET /backend/garbage.php'), isNotEmpty);
    });

    test('Server weg: ein Satz, keine Ausnahme der Netzschicht', () async {
      final port = server.port;
      await server.close(force: true);
      final st = Speedtest(adresse: 'http://127.0.0.1:$port/backend/', dauer: const Duration(milliseconds: 200));
      await expectLater(st.messen(), throwsA(isA<SpeedtestFehler>().having((e) => e.text, 'text', contains('nicht erreichbar'))));
    });

    test('falsche Antwort des Servers wird gemeldet', () async {
      final client = http.Client();
      addTearDown(client.close);
      final s2 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => s2.close(force: true));
      s2.listen((r) async {
        r.response.statusCode = 404;
        await r.response.close();
      });
      final st = Speedtest(adresse: 'http://127.0.0.1:${s2.port}/', client: client);
      await expectLater(st.messen(), throwsA(isA<SpeedtestFehler>().having((e) => e.text, 'text', contains('404'))));
    });
  });
}
