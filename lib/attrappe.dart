// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'dienste.dart';
import 'speedtest.dart';
import 'wireguard.dart';

/// Antwortet wie die Haupt-API, mit erfundenen Daten (keine echten Personen, Passwoerter
/// oder Schluessel). Fuer Tests, Bildschirmfotos und Entwicklung ohne Server
/// (--dart-define=RW_ATTRAPPE=1).
class Attrappe implements Transport {
  /// Alle Anfragen in der Reihenfolge (fuer Tests).
  final anfragen = <({String methode, String pfad, Object? koerper})>[];

  /// Naechste Antwort fuer einen Pfad erzwingen (Tests), z. B. einen Fehler:
  /// `erzwungen['GET /api/wifi'] = (status: 503, json: null);`
  final erzwungen = <String, ApiAntwort>{};

  /// Ohne Wohnung: kein Anschluss, kein Haus-WLAN, kein VPN (Test fuer "nicht bewohnt").
  bool ohneWohnung = false;

  final _ich = <String, dynamic>{
    'id': 7,
    'username': 'erika.muster',
    'name': 'Erika Muster',
    'email': 'erika.muster@example.org',
    'role': 'user',
    'groups': ['r9-bewohner', 'bewohner'],
    'permissions': {'dashboard': 'read'},
  };

  var _mac = '94:2a:6f:1c:3b:af';
  var _naechsteVpn = 3;
  var _naechsteMail = 12;
  final _vpn = <Map<String, dynamic>>[
    {
      'id': 1,
      'bezeichnung': 'Handy von Erika',
      'assigned_ip': '100.64.99.201',
      'active': true,
      'gesperrt': false,
      'schluessel': 'geraet',
      'last_connect_at': null,
      'notizen': 'vlan=99 name=Handy von Erika',
    },
    {
      'id': 2,
      'bezeichnung': 'Laptop',
      'assigned_ip': '100.64.99.202',
      'active': true,
      'gesperrt': false,
      'schluessel': 'server',
      'notizen': 'vlan=99 name=Laptop',
    },
  ];
  final _mail = <Map<String, dynamic>>[
    {'id': 11, 'local_part': 'erika', 'domain': 'beispiel.example', 'status': 'approved', 'has_initial_password': true, 'initial_password': 'Beispiel-Anfang-1234'},
  ];

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add((methode: methode, pfad: pfad, koerper: koerper));
    final z = erzwungen.remove('$methode $pfad');
    if (z != null) return z;
    final k = koerper is Map ? koerper : const {};
    switch ('$methode $pfad') {
      case 'GET /api/auth/me':
        return (status: 200, json: {'user': _ich});
      case 'GET /api/isp/subscribers/me':
        return (
          status: 200,
          json: {
            'subscribers': ohneWohnung
                ? []
                : [
                    {
                      'id': 1,
                      'label': 'RW9-3.OG',
                      'status': 'aktiv',
                      'vlan': 99,
                      'typ': 'FTTH',
                      'switch': 'sw-haus9',
                      'port': '12',
                      'down_mbps': 1000,
                      'up_mbps': 1000,
                      'reserviert_ip': '100.64.99.50',
                      'mac': _mac,
                      'mac_hinterlegt': true,
                      'netz_name': 'RW9-Clients',
                      'zustand': 'aktiv',
                      'grund': 'Gerät da unter 100.64.99.50 (router)',
                      'statisch': {'ip': '100.64.99.50', 'praefix': 24, 'maske': '255.255.255.0', 'gateway': '100.64.99.1', 'dns': ['100.64.99.1']},
                    }
                  ],
          }
        );
      case 'PUT /api/isp/subscribers/me/1/mac':
        _mac = '${k['mac']}';
        return (status: 200, json: {'ok': true, 'mac': _mac});
      case 'GET /api/wifi':
        return (
          status: 200,
          json: {
            'ssid': 'Rosenweg',
            'wlans': ohneWohnung
                ? []
                : [
                    {'hausNr': 9, 'password': 'Beispiel-Haus9-Passwort', 'network': 'RW9-Clients', 'vlan': 99, 'rolle': 'bewohner'},
                  ],
            'guest': {'ssid': 'Rosenweg-Guest', 'password': null, 'security': 'open'},
            'allPpsks': null,
            'kann_alle_sehen': false,
          }
        );
      case 'GET /api/isp/stoerungen/meine':
        return (
          status: 200,
          json: {
            'haeuser': ohneWohnung ? [] : [9],
            'wartungen': [
              {
                'id': 5,
                'title': 'Switch-Tausch im Keller',
                'description': 'Das Internet fällt für etwa 10 Minuten aus.',
                'severity': 'warning',
                'status': 'planned',
                'start_at': '2026-12-02T20:00:00Z',
                'end_at': '2026-12-02T21:00:00Z',
                'betrifft': 'haus',
              },
            ],
          }
        );
      case 'GET /api/isp/status-summary':
        return (status: 200, json: {'mail': true, 'web': true, 'internet': true});
      case 'GET /api/isp/vpn-accounts?nur=meine':
        return (status: 200, json: {'vpn_accounts': ohneWohnung ? [] : _vpn, 'is_admin': false, 'nur_meine': false});
      case 'GET /api/isp/vpn-accounts/options':
        return (
          status: 200,
          json: {
            'options': ohneWohnung
                ? []
                : [
                    {'kind': 'wohnung', 'vlan': 99, 'bezeichnung': 'RW9-3.OG'}
                  ],
          }
        );
      case 'POST /api/isp/vpn-accounts':
        // wie die Haupt-API: nur ein gueltiger oeffentlicher Schluessel, nie ein privater
        final pk = '${k['public_key'] ?? ''}';
        if (!wgOeffentlichGueltig(pk)) return (status: 400, json: {'error': 'Der öffentliche Schlüssel ist kein WireGuard-Schlüssel.'});
        final id = _naechsteVpn++;
        _vpn.add({
          'id': id,
          'bezeichnung': k['bezeichnung'],
          'assigned_ip': '100.64.99.${200 + id}',
          'active': true,
          'gesperrt': false,
          'schluessel': 'geraet',
          'public_key': pk,
          'notizen': 'vlan=99 name=${k['name']}',
        });
        return (
          status: 200,
          json: {
            'id': id,
            'vlan': 99,
            'schluessel': 'geraet',
            'config_vorlage': '[Interface]\nPrivateKey = %PRIVATKEY%\nAddress = 100.64.99.${200 + id}/32\nDNS = 100.64.99.1\n\n'
                '[Peer]\nPublicKey = SERVERSCHLUESSEL-NUR-ATTRAPPE=\nAllowedIPs = 0.0.0.0/0\nEndpoint = vpn.example.org:51820\nPersistentKeepalive = 25\n',
            'platzhalter': '%PRIVATKEY%',
          }
        );
      case 'GET /api/isp/mailbox-requests?nur=meine':
        return (status: 200, json: {'requests': ohneWohnung ? [] : _mail, 'is_admin': false, 'nur_meine': false});
      case 'GET /api/isp/mailbox-eligible-relays':
        return (
          status: 200,
          json: {
            'relays': [
              {'id': 1, 'domain': 'beispiel.example'},
              {'id': 2, 'domain': 'haus9.example'},
            ]
          }
        );
      case 'POST /api/isp/mailbox-requests':
        final lokal = '${k['local_part']}';
        if (_mail.any((m) => m['local_part'] == lokal)) return (status: 409, json: {'error': 'Diese Mailbox existiert bereits oder ist beantragt'});
        final id = _naechsteMail++;
        final domain = k['relay_id'] == 2 ? 'haus9.example' : 'beispiel.example';
        // wie der Server: Funktionsadressen richtet er nicht sofort ein, die Technik prueft zuerst
        if (const {'info', 'technik', 'verwaltung', 'postmaster'}.contains(lokal)) {
          _mail.add({'id': id, 'local_part': lokal, 'domain': domain, 'status': 'pending'});
          return (status: 200, json: {'id': id, 'status': 'pending', 'local_part': lokal});
        }
        _mail.add({'id': id, 'local_part': lokal, 'domain': domain, 'status': 'approved', 'has_initial_password': true, 'initial_password': 'Beispiel-Neu-5678'});
        return (status: 200, json: {'id': id, 'status': 'approved', 'auto_approved': true, 'initial_password': 'Beispiel-Neu-5678', 'username': '$lokal@$domain', 'local_part': lokal});
    }
    final m = RegExp(r'^(PUT|DELETE|POST) /api/isp/(vpn-accounts|mailbox-requests)/(\d+)(/[a-z-]+)?$').firstMatch('$methode $pfad');
    if (m != null) {
      final id = int.parse(m.group(3)!);
      if (m.group(2) == 'vpn-accounts') {
        if (methode == 'DELETE') {
          _vpn.removeWhere((v) => v['id'] == id);
          return (status: 200, json: {'ok': true});
        }
        if (methode == 'PUT') {
          _vpn.firstWhere((v) => v['id'] == id)['bezeichnung'] = k['bezeichnung'];
          return (status: 200, json: {'ok': true});
        }
      } else if (m.group(4) == '/reset-password') {
        _mail.firstWhere((x) => x['id'] == id)['initial_password'] = 'Beispiel-Zurueck-9012';
        return (status: 200, json: {'ok': true, 'new_password': 'Beispiel-Zurueck-9012'});
      } else if (m.group(4) == '/clear-password') {
        final x = _mail.firstWhere((x) => x['id'] == id);
        x['initial_password'] = null;
        x['has_initial_password'] = false;
        return (status: 200, json: {'ok': true});
      }
    }
    return (status: 404, json: {'error': 'Nicht gefunden: $methode $pfad'});
  }
}

/// Speedtest-Server aus der Attrappe: antwortet sofort mit Nutzlast, ohne Netz.
http.Client speedtestAttrappe() => MockClient.streaming((r, body) async {
      if (r.url.path.endsWith('garbage.php')) {
        return http.StreamedResponse(Stream.value(List.filled(1024 * 1024, 0)), 200);
      }
      await body.drain<void>();
      return http.StreamedResponse(const Stream.empty(), 200);
    });

/// Dienste fuer RW_ATTRAPPE: Schluessel nur im Speicher, Messung gegen die Attrappe, Links nur melden.
Dienste attrappeDienste() => Dienste(
      vpn: SpeicherVpnSpeicher(),
      speedtest: Speedtest(client: speedtestAttrappe(), dauer: const Duration(milliseconds: 900), verbindung: () async => 'WLAN'),
      oeffnen: (u) async {
        Protokoll.schreiben('Attrappe öffnet', u.toString().split('?').first);
        return true;
      },
    );
