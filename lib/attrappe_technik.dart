// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Nachbau der Technik-Endpunkte fuer Tests (Welle 8a/8b): /api/isp/erschliessung,
/// /api/isp/allgemeine-ports, /api/isp/subscribers (Technik-Sicht), /api/isp/fixed-ips und die
/// Auswahllisten, mit erfundenen Daten. Regeln wie der Server, soweit es die App
/// betrifft; ohne die Rolle antwortet alles mit 403 «Nur Technik/Präsident».
class TechnikAttrappe {
  static ApiAntwort _nein(int status, String text, [Map<String, dynamic> mehr = const {}]) => (status: status, json: {'error': text, ...mehr});
  static const ApiAntwort _ok = (status: 200, json: {'ok': true});

  var _naechsterPort = 4;
  var _naechsterAnschluss = 10;
  var _naechsteReservierung = 22;
  var _naechsteFixIp = 7;

  var _naechstePf = 93;

  /// Naechstes Einrichten einer Portweiterleitung (bewilligen, direkt anlegen) geht nicht: Status «fehler», Antwort 502.
  bool einrichtenFehler = false;

  /// Naechster Abgleich der Portweiterleitungen meldet Fehler (502 mit Liste `fehler`).
  bool abgleichFehler = false;

  final pfHaeuser = <int>[9, 11, 13, 0];

  /// Portweiterleitungen aller, in der Reihenfolge des Servers: beantragt, Fehler, aktiv.
  final pf = <Map<String, dynamic>>[
    {
      'id': 91, 'art': 'geraet', 'subscriber_id': 5, 'vlan_request_id': null, 'wohnung_bezeichnung': '13.EG.2', 'usernetz_name': null, 'haus': 13,
      'ziel_ip': '100.64.139.21', 'ziel_ip6': null, 'ziel_port': 8080, 'protokoll': 'tcp', 'umfang': 'gbt', 'quell_haeuser': [13], 'quell_text': 'Haus 13',
      'oeffentlicher_port': null, 'ausgang': null, 'bezeichnung': 'Kamera Keller', 'status': 'beantragt', 'erstellt_von': 'nora.neu@example.org',
      'bewilligt_von': null, 'bewilligt_am': null, 'ablehnung_grund': null, 'fehler': null, 'hinweis': null,
      'erreichbar': [
        {'wo': 'GBT', 'adresse': '100.64.139.21:8080'},
      ],
    },
    {
      'id': 92, 'art': 'usernetz', 'subscriber_id': null, 'vlan_request_id': 12, 'wohnung_bezeichnung': 'RW9-3.OG', 'usernetz_name': 'büro', 'haus': 9,
      'ziel_ip': '10.99.12.5', 'ziel_ip6': null, 'ziel_port': 443, 'protokoll': 'beide', 'umfang': 'internet', 'quell_haeuser': <int>[], 'quell_text': 'keine Häuser',
      'oeffentlicher_port': 40001, 'ausgang': '203.0.113.7', 'bezeichnung': 'Webserver Büro', 'status': 'fehler', 'erstellt_von': 'erika.muster@example.org',
      'bewilligt_von': null, 'bewilligt_am': null, 'ablehnung_grund': null, 'fehler': 'Router nicht erreichbar', 'hinweis': null,
      'erreichbar': [
        {'wo': 'Internet', 'adresse': '203.0.113.7:40001'},
      ],
    },
    {
      'id': 90, 'art': 'geraet', 'subscriber_id': 1, 'vlan_request_id': null, 'wohnung_bezeichnung': 'RW9-3.OG', 'usernetz_name': null, 'haus': 9,
      'ziel_ip': '100.64.99.31', 'ziel_ip6': null, 'ziel_port': 631, 'protokoll': 'tcp', 'umfang': 'gbt', 'quell_haeuser': [9, 13], 'quell_text': 'Häuser 9, 13',
      'oeffentlicher_port': null, 'ausgang': null, 'bezeichnung': 'Drucker für Haus 13', 'status': 'aktiv', 'erstellt_von': 'erika.muster@example.org',
      'bewilligt_von': 'technik@example.org', 'bewilligt_am': '2026-12-20T10:00:00Z', 'ablehnung_grund': null, 'fehler': null, 'hinweis': null,
      'erreichbar': [
        {'wo': 'GBT', 'adresse': '100.64.99.31:631'},
      ],
    },
  ];

  /// Netzwerk-Antraege aller (hier nur, was «Direkt anlegen» braucht: eingerichtete eigene Netze).
  final netzAntraege = <Map<String, dynamic>>[
    {'id': 12, 'kind': 'subnet', 'status': 'deployed', 'gewuenschter_name': 'büro', 'subnet_v4': '10.99.12.0/24', 'antragsteller_email': 'erika.muster@example.org'},
    {'id': 13, 'kind': 'subnet', 'status': 'pending', 'gewuenschter_name': 'labor', 'subnet_v4': null, 'antragsteller_email': 'nora.neu@example.org'},
  ];

  /// Naechstes Speichern eines Anschlusses: der Abgleich mit UniFi geht nicht (Status faellt auf «geplant»).
  bool syncFehler = false;

  final wohnungen = <Map<String, dynamic>>[
    {'id': 40, 'bezeichnung': '13.2.1', 'stweg': 'RW13'},
    {'id': 44, 'bezeichnung': 'Gemeinschaftsraum 13', 'stweg': 'RW13'},
    {'id': 41, 'bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9'},
    {'id': 43, 'bezeichnung': 'RW9-3.OG', 'stweg': 'RW9'},
  ];

  final unifi = <String, dynamic>{
    'switches': [
      {
        'name': 'r9-wohnungen', 'model': 'CRS309', 'typ': 'routeros',
        'ports': [
          {'idx': 'sfp1-uplink', 'name': 'sfp1-uplink', 'uplink': true, 'running': true, 'speed': '10G', 'vlans': <Map<String, dynamic>>[]},
          {
            'idx': 'sfp6-9.EG.3', 'name': 'sfp6-9.EG.3', 'comment': 'Whg 9.EG.3', 'uplink': false, 'running': true, 'speed': '1G',
            'vlans': [
              {'vlan': 99, 'bridge': 'br-haus9', 'juro': false},
            ],
          },
        ],
      },
      {
        'name': 'sw-haus13', 'model': 'USW-48', 'typ': 'unifi', 'mac': '02:00:00:00:13:01',
        'ports': [
          {'idx': 7, 'name': 'Zivilschutz', 'media': 'GE'},
          {'idx': 8, 'name': 'Port 8', 'media': 'GE'},
        ],
      },
      {
        'name': 'sw-haus9', 'model': 'USW-24', 'typ': 'unifi', 'mac': '02:00:00:00:09:01',
        'ports': [
          {'idx': 12, 'name': 'Port 12', 'media': 'GE'},
          {'idx': 21, 'name': 'Veloraum', 'media': 'GE'},
        ],
      },
    ],
    'vlans': [
      {'vlan': 8, 'name': 'Gast', 'purpose': 'guest', 'networkconf_id': 'n8'},
      {'vlan': 99, 'name': 'Haus 9', 'purpose': 'corporate', 'networkconf_id': 'n99'},
      {'vlan': 139, 'name': 'Haus 13', 'purpose': 'corporate', 'networkconf_id': 'n139'},
    ],
    'port_profiles': [
      {'id': 'pp-haus9', 'name': 'Wohnung Haus 9', 'native_networkconf_id': 'n99'},
    ],
  };

  final anschluesse = <Map<String, dynamic>>[
    {
      'id': 6, 'wohnung_id': 44, 'wohnung_bezeichnung': 'Gemeinschaftsraum 13', 'stweg': 'RW13', 'status': 'aktiv', 'anschluss_typ': 'lan',
      'switch_name': 'sw-haus13', 'switch_port': '8', 'vlan': 139, 'port_profile_id': null, 'bandbreite_down_mbps': null, 'bandbreite_up_mbps': null,
      'eigenleistung_chf': null, 'eigenleistung_datum': null, 'mac_dot1x': '02:aa:00:00:00:06', 'fixed_ip': '100.64.139.200', 'gastnetz': false, 'notizen': 'Beamer',
      'live': {'checked': true, 'state': 'wrong_mac', 'port_up': true, 'connected_mac': '02:bb:00:00:00:01', 'mac_ok': false, 'ip_actual': null, 'ip_ok': null, 'mac_filter': true, 'dot1x_ctrl': 'force_authorized'},
    },
    {
      'id': 9, 'wohnung_id': 41, 'wohnung_bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9', 'status': 'geplant', 'anschluss_typ': 'lan',
      'switch_name': null, 'switch_port': null, 'vlan': null, 'port_profile_id': null, 'bandbreite_down_mbps': null, 'bandbreite_up_mbps': null,
      'eigenleistung_chf': null, 'eigenleistung_datum': null, 'mac_dot1x': null, 'fixed_ip': null, 'gastnetz': false, 'notizen': null,
    },
    {
      'id': 1, 'wohnung_id': 43, 'wohnung_bezeichnung': 'RW9-3.OG', 'stweg': 'RW9', 'status': 'aktiv', 'anschluss_typ': 'glasfaser',
      'switch_name': 'sw-haus9', 'switch_port': '12', 'vlan': 99, 'port_profile_id': null, 'bandbreite_down_mbps': 1000, 'bandbreite_up_mbps': 1000,
      'eigenleistung_chf': '450.00', 'eigenleistung_datum': '2026-03-01T00:00:00.000Z', 'mac_dot1x': null, 'fixed_ip': null, 'gastnetz': false, 'notizen': null,
      'live': {'checked': true, 'state': 'ok', 'port_up': true, 'connected_mac': '94:2a:6f:1c:3b:af', 'mac_ok': true, 'ip_actual': '100.64.99.50', 'ip_ok': true, 'mac_filter': true, 'dot1x_ctrl': 'force_authorized'},
    },
  ];

  /// Adressblock von Anschluss 1 (die anderen haben keinen).
  final block = <Map<String, dynamic>>[
    {'ip': '100.64.99.49', 'technik': true, 'zweck': 'Router der Technik', 'belegt': true, 'quelle': 'technik'},
    {'ip': '100.64.99.50', 'belegt': true, 'quelle': 'client', 'mac': '94:2a:6f:1c:3b:af', 'name': 'Router am Anschluss', 'reserviert': false},
    {'ip': '100.64.99.51', 'belegt': true, 'quelle': 'reservierung', 'mac': 'd8:3a:dd:10:20:31', 'name': 'Drucker Büro', 'reserviert': true, 'eigene_reservierung_id': 21},
    {'ip': '100.64.99.52', 'belegt': false},
  ];

  final fixIps = <Map<String, dynamic>>[
    {'id': 5, 'ip_address': '100.64.2.50', 'ip_typ': 'lan', 'wohnung_id': null, 'wohnung_bezeichnung': null, 'stweg': null, 'service_name': 'pmg', 'hostname': 'pmg.beispiel.example', 'zweck': 'Mailfilter'},
    {'id': 6, 'ip_address': '203.0.113.9', 'ip_typ': 'public_v4', 'wohnung_id': 43, 'wohnung_bezeichnung': 'RW9-3.OG', 'stweg': 'RW9', 'service_name': null, 'hostname': null, 'zweck': 'Server im Büro'},
  ];

  /// Wo «UniFi» das Geraet eines Antrags sieht: Port-ID, 'fremd' (Dose einer anderen Wohnung) oder null (nicht gesehen).
  final gesehenAn = <int, Object?>{81: 2};

  /// Naechste Antwort auf heikle Aktionen: 202 «Bestätigung per E-Mail» (Anmeldung mit der Karte).
  bool perEmail = false;

  final erschl = <Map<String, dynamic>>[
    {
      'id': 71, 'wohnung_id': 40, 'wohnung_bezeichnung': '13.2.1', 'stweg': 'RW13', 'antragsteller_email': 'hans.beispiel@example.org',
      'rolle_text': 'Eigentümer', 'created_at': '2026-12-20T09:15:00Z', 'ausgeblendet_am': null, 'status': 'beantragt', 'art': 'glasfaser',
      'art_text': 'Glasfaser', 'bemerkung': 'Dose im Wohnzimmer gewünscht', 'ablehnung_grund': null,
      'kontakt_ungueltig': false, 'anschluss': null, 'anschluss_aktiv': false,
    },
    {
      'id': 72, 'wohnung_id': 41, 'wohnung_bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9', 'antragsteller_email': 'vera.vorlage@example.org',
      'rolle_text': 'Mieterin', 'created_at': '2026-12-21T17:40:00Z', 'ausgeblendet_am': null, 'status': 'beantragt', 'art': 'lan',
      'art_text': 'LAN (Netzwerkkabel)', 'bemerkung': null, 'ablehnung_grund': null,
      'kontakt_ungueltig': true, 'anschluss': {'id': 9, 'status': 'geplant'}, 'anschluss_aktiv': false,
    },
    {
      'id': 70, 'wohnung_id': 42, 'wohnung_bezeichnung': '11.1.2', 'stweg': 'RW11', 'antragsteller_email': 'karl.kopie@example.org',
      'rolle_text': 'Eigentümer', 'created_at': '2026-12-01T08:00:00Z', 'ausgeblendet_am': '2026-12-05T08:00:00Z', 'status': 'abgelehnt', 'art': 'glasfaser',
      'art_text': 'Glasfaser', 'bemerkung': null, 'ablehnung_grund': 'Leerrohr fehlt',
      'kontakt_ungueltig': false, 'anschluss': null, 'anschluss_aktiv': false,
    },
  ];

  final ports = <Map<String, dynamic>>[
    {'id': 2, 'bezeichnung': 'Zivilschutz Nord, Dose 3', 'haus': 13, 'switch_name': 'sw-haus13', 'switch_port': '7', 'aktiv': true, 'notiz': 'Schlüssel beim Hauswart'},
    {'id': 3, 'bezeichnung': 'Veloraum, Dose links', 'haus': 9, 'switch_name': 'sw-haus9', 'switch_port': '21', 'aktiv': false, 'notiz': null},
  ];

  final antraege = <Map<String, dynamic>>[
    {
      'id': 81, 'subscriber_id': 5, 'wohnung_bezeichnung': '13.EG.2', 'erstellt_von': 'nora.neu@example.org', 'port_id': 2,
      'port_bezeichnung': 'Zivilschutz Nord, Dose 3', 'ort': null, 'mac': '02:aa:00:00:00:81', 'bezeichnung': 'Kühltruhe Keller', 'ip': '100.64.139.21',
      'status': 'beantragt', 'ablehnung_grund': null,
    },
    {
      'id': 82, 'subscriber_id': 1, 'wohnung_bezeichnung': 'RW9-3.OG', 'erstellt_von': 'erika.muster@example.org', 'port_id': null,
      'port_bezeichnung': null, 'ort': 'Waschküche Haus 9, neben dem Fenster', 'mac': '02:aa:00:00:00:82', 'bezeichnung': 'Sensor Waschküche', 'ip': '100.64.99.62',
      'status': 'beantragt', 'ablehnung_grund': null,
    },
    {
      'id': 80, 'subscriber_id': 6, 'wohnung_bezeichnung': '13.1.1', 'erstellt_von': 'otto.ordner@example.org', 'port_id': 2,
      'port_bezeichnung': 'Zivilschutz Nord, Dose 3', 'ort': null, 'mac': '02:aa:00:00:00:80', 'bezeichnung': 'Wetterstation', 'ip': '100.64.139.11',
      'status': 'aktiv', 'ablehnung_grund': null,
    },
  ];

  List<Map<String, dynamic>> _portsMitGeraeten() => [
        for (final p in ports)
          {
            ...p,
            'geraete': [
              for (final a in antraege)
                if (a['status'] == 'aktiv' && a['port_id'] == p['id'])
                  {'mac': a['mac'], 'ip': a['ip'], 'bezeichnung': a['bezeichnung'], 'wohnung': a['wohnung_bezeichnung']},
            ],
          },
      ];

  Map<String, dynamic>? _antrag(int id) => antraege.where((a) => a['id'] == id).firstOrNull;

  /// Abweichung zwischen gewaehltem Port und dem, was UniFi sieht (wie allgemeinePorts.abweichung).
  ({bool fremd, bool abweichung, bool passt, String text}) _vergleich(int antrag, int? port) {
    if (!gesehenAn.containsKey(antrag)) return (fremd: false, abweichung: true, passt: false, text: 'UniFi sieht das Gerät gerade nirgends.');
    final wo = gesehenAn[antrag];
    if (wo == 'fremd') return (fremd: true, abweichung: false, passt: false, text: 'Das Gerät hängt an der Dose einer anderen Wohnung.');
    if (wo == port) return (fremd: false, abweichung: false, passt: true, text: 'UniFi sieht das Gerät an diesem Port.');
    return (fremd: false, abweichung: true, passt: false, text: 'UniFi sieht das Gerät an einem anderen Port.');
  }

  /// Wie der Server: zu einem offenen Antrag den Anschluss des Objekts nennen (noch nicht aktiv) oder «ist aktiv».
  void _erschlAbgleichen() {
    for (final e in erschl) {
      final s = anschluesse.where((x) => x['wohnung_id'] == e['wohnung_id']).firstOrNull;
      if (s == null) continue;
      e['anschluss_aktiv'] = s['status'] == 'aktiv';
      e['anschluss'] = s['status'] == 'aktiv' ? null : {'id': s['id'], 'status': s['status']};
    }
  }

  /// Abgleich mit UniFi nach dem Speichern; bei Fehler faellt «aktiv» auf «geplant».
  Map<String, dynamic> _sync(Map<String, dynamic> zeile) {
    if (!syncFehler) return {'ok': true, 'steps': ['port_config'], 'errors': <Object>[]};
    syncFehler = false;
    if (zeile['status'] == 'aktiv') zeile['status'] = 'geplant';
    return {
      'ok': false,
      'steps': <Object>[],
      'errors': [
        {'step': 'port_config', 'error': 'Switch nicht erreichbar'},
      ],
    };
  }

  static const _anschlussFelder = [
    'status', 'anschluss_typ', 'switch_name', 'switch_port', 'vlan', 'bandbreite_down_mbps', 'bandbreite_up_mbps', 'mac_dot1x', //
    'eigenleistung_chf', 'eigenleistung_datum', 'notizen', 'port_profile_id', 'fixed_ip', 'gastnetz',
  ];

  ApiAntwort _anschluss(String methode, String p, Map<dynamic, dynamic> k) {
    if (p == '/api/isp/subscribers' && methode == 'GET') return (status: 200, json: {'subscribers': anschluesse});
    if (p == '/api/isp/subscribers' && methode == 'POST') {
      final w = wohnungen.where((x) => x['id'] == k['wohnung_id']).firstOrNull;
      if (w == null) return _nein(400, 'wohnung_id Pflicht');
      if (anschluesse.any((x) => x['wohnung_id'] == w['id'])) return _nein(409, 'Für dieses Objekt gibt es schon einen Anschluss — den bestehenden bearbeiten');
      final zeile = <String, dynamic>{
        'id': _naechsterAnschluss++, 'wohnung_id': w['id'], 'wohnung_bezeichnung': w['bezeichnung'], 'stweg': w['stweg'],
        // wie der Server: das Gastnetz nimmt erst das Aendern an
        for (final f in _anschlussFelder) f: f == 'gastnetz' ? false : (f == 'status' ? (k[f] ?? 'geplant') : k[f]),
      };
      anschluesse.add(zeile);
      final abgleich = _sync(zeile);
      return (status: 200, json: {...zeile, 'unifi_sync': abgleich});
    }
    final m = RegExp(r'^/api/isp/subscribers/(\d+)(/adressblock|/reservierungen(?:/(\d+))?)?$').firstMatch(p);
    if (m == null) return _nein(404, 'Nicht gefunden: $methode $p');
    final id = int.parse(m.group(1)!);
    final zeile = anschluesse.where((x) => x['id'] == id).firstOrNull;
    if (m.group(2) == null) {
      if (methode == 'PUT') {
        if (zeile == null) return _nein(404, 'Nicht gefunden');
        for (final f in _anschlussFelder) {
          if (k.containsKey(f)) zeile[f] = k[f] == '' ? null : k[f];
        }
        final abgleich = _sync(zeile);
        return (status: 200, json: {...zeile, 'unifi_sync': abgleich});
      }
      if (methode == 'DELETE') {
        if (antraege.any((a) => a['subscriber_id'] == id && a['status'] == 'aktiv')) {
          return _nein(409, 'Anschluss hat noch aktive Geräte an allgemeinen Anschlüssen — zuerst dort entziehen');
        }
        anschluesse.removeWhere((x) => x['id'] == id);
        return _ok;
      }
      return _nein(404, 'Nicht gefunden: $methode $p');
    }
    if (zeile == null) return _nein(404, 'Anschluss nicht gefunden');
    if (m.group(2) == '/adressblock') {
      return (
        status: 200,
        json: {
          'anschluss': {
            'id': id, 'label': zeile['wohnung_bezeichnung'], 'stweg': zeile['stweg'], 'status': zeile['status'], 'vlan': zeile['vlan'],
            'adressblock': id == 1 ? {'einheit_nr': 3, 'vlan': 99, 'netz': '100.64.99.48/28', 'adressen': block} : null,
            'adressblock_hinweis': id == 1 ? null : 'Kein Adressblock zugeteilt',
          },
        },
      );
    }
    if (id != 1) return _nein(409, 'Kein Adressblock zugeteilt');
    if (methode == 'POST') {
      final mac = '${k['mac'] ?? ''}';
      if (!RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(mac)) return _nein(400, 'Keine gültige MAC-Adresse');
      if ('${k['bezeichnung'] ?? ''}'.trim().isEmpty) return _nein(400, 'Bezeichnung fehlt');
      final a = block.where((x) => x['ip'] == k['ip']).firstOrNull;
      if (a == null || a['technik'] == true) return _nein(400, 'Die Adresse liegt nicht im Block des Anschlusses');
      if (a['reserviert'] == true || (a['belegt'] == true && a['mac'] != mac)) return _nein(409, 'Die Adresse ist schon vergeben');
      if (block.any((x) => x['reserviert'] == true && x['mac'] == mac)) return _nein(409, 'Dieses Gerät hat schon eine Reservierung');
      a.addAll({'belegt': true, 'quelle': 'reservierung', 'mac': mac, 'name': '${k['bezeichnung']}'.trim(), 'reserviert': true, 'eigene_reservierung_id': _naechsteReservierung++});
      return _ok;
    }
    if (methode == 'DELETE') {
      final a = block.where((x) => '${x['eigene_reservierung_id']}' == m.group(3)).firstOrNull;
      if (a == null) return _nein(404, 'Reservierung nicht gefunden');
      final ip = a['ip'];
      a
        ..clear()
        ..addAll({'ip': ip, 'belegt': false});
      return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  ApiAntwort _fixIp(String methode, String p, Map<dynamic, dynamic> k) {
    if (p == '/api/isp/fixed-ips' && methode == 'GET') return (status: 200, json: {'fixed_ips': fixIps, 'is_admin': true});
    if (p == '/api/isp/fixed-ips' && methode == 'POST') {
      bool leer(Object? v) => v == null || '$v'.isEmpty;
      if (leer(k['ip_address']) || leer(k['ip_typ'])) return _nein(400, 'ip_address + ip_typ Pflicht');
      if (leer(k['wohnung_id']) && leer(k['service_name'])) return _nein(400, 'wohnung_id ODER service_name Pflicht');
      final w = wohnungen.where((x) => x['id'] == k['wohnung_id']).firstOrNull;
      fixIps.add({
        'id': _naechsteFixIp++, 'ip_address': k['ip_address'], 'ip_typ': k['ip_typ'], 'wohnung_id': w?['id'], 'wohnung_bezeichnung': w?['bezeichnung'], 'stweg': w?['stweg'],
        'service_name': k['service_name'], 'hostname': k['hostname'], 'zweck': k['zweck'],
      });
      return (status: 200, json: fixIps.last);
    }
    final m = RegExp(r'^/api/isp/fixed-ips/(\d+)$').firstMatch(p);
    if (m != null && methode == 'DELETE') {
      fixIps.removeWhere((x) => '${x['id']}' == m.group(1));
      return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  static String _hausText(List<int> h, int alle) =>
      h.length == alle ? 'alle Häuser' : (h.isEmpty ? 'keine Häuser' : '${h.length == 1 ? 'Haus' : 'Häuser'} ${h.map((x) => x == 0 ? 'RK' : '$x').join(', ')}');

  /// Einrichten (Firewall/Router): geht es nicht, bleibt der Eintrag mit Status «fehler» stehen.
  ApiAntwort _pfEinrichten(Map<String, dynamic> z) {
    if (einrichtenFehler) {
      einrichtenFehler = false;
      z
        ..['status'] = 'fehler'
        ..['fehler'] = 'UDM nicht erreichbar';
      return _nein(502, 'Einrichten unvollständig: UDM nicht erreichbar', {'id': z['id']});
    }
    z
      ..['status'] = 'aktiv'
      ..['fehler'] = null
      ..['bewilligt_von'] = 'technik@example.org'
      ..['bewilligt_am'] = '2026-12-23T18:00:00Z';
    return (status: 200, json: {'ok': true, 'id': z['id']});
  }

  ApiAntwort _portfreigabe(String methode, String p, Map<dynamic, dynamic> k) {
    List<int> haeuser() => [for (final h in (k['quell_haeuser'] as List? ?? pfHaeuser)) if (h is int && pfHaeuser.contains(h)) h];
    if (p == '/api/isp/portfreigaben' && methode == 'GET') {
      return (status: 200, json: {'portfreigaben': pf, 'offen': pf.where((x) => x['status'] == 'beantragt').length, 'haeuser': pfHaeuser});
    }
    if (p == '/api/isp/portfreigaben' && methode == 'POST') {
      final s = anschluesse.where((x) => x['id'] == k['subscriber_id']).firstOrNull;
      final v = netzAntraege.where((x) => x['id'] == k['vlan_request_id'] && x['status'] == 'deployed').firstOrNull;
      if (s == null && v == null) return _nein(404, 'Ziel nicht gefunden');
      final port = int.tryParse('${k['ziel_port'] ?? ''}');
      if ('${k['ziel_ip'] ?? ''}'.isEmpty) return _nein(400, 'Die Adresse des Geräts fehlt');
      if (port == null || port < 1 || port > 65535) return _nein(400, 'Port muss zwischen 1 und 65535 liegen');
      if ('${k['bezeichnung'] ?? ''}'.trim().isEmpty) return _nein(400, 'Bezeichnung fehlt');
      final h = haeuser();
      if (k['umfang'] == 'gbt' && h.isEmpty) return _nein(400, 'Mindestens ein Haus wählen, aus dem zugegriffen werden darf');
      final z = <String, dynamic>{
        'id': _naechstePf++, 'art': s != null ? 'geraet' : 'usernetz', 'subscriber_id': s?['id'], 'vlan_request_id': v?['id'],
        'wohnung_bezeichnung': s?['wohnung_bezeichnung'], 'usernetz_name': v?['gewuenschter_name'], 'haus': 9, 'ziel_ip': k['ziel_ip'], 'ziel_ip6': k['ziel_ip6'],
        'ziel_port': port, 'protokoll': k['protokoll'], 'umfang': k['umfang'], 'quell_haeuser': h, 'quell_text': _hausText(h, pfHaeuser.length),
        'oeffentlicher_port': null, 'ausgang': null, 'bezeichnung': '${k['bezeichnung']}'.trim(), 'status': 'beantragt', 'erstellt_von': 'technik@example.org',
        'bewilligt_von': null, 'bewilligt_am': null, 'ablehnung_grund': null, 'fehler': null, 'hinweis': null,
        'erreichbar': [
          {'wo': 'GBT', 'adresse': '${k['ziel_ip']}:$port'},
        ],
      };
      pf.insert(0, z);
      return _pfEinrichten(z);
    }
    if (p == '/api/isp/portfreigaben/abgleich' && methode == 'POST') {
      if (!abgleichFehler) return (status: 200, json: {'ok': true, 'udm': 'ok', 'router': <Object>[], 'fehler': <Object>[]});
      abgleichFehler = false;
      return (status: 502, json: {'ok': false, 'udm': null, 'router': <Object>[], 'fehler': ['UDM: nicht erreichbar']});
    }
    final m = RegExp(r'^/api/isp/portfreigaben/(\d+)(/bewilligen|/ablehnen)?$').firstMatch(p);
    if (m == null) return _nein(404, 'Nicht gefunden: $methode $p');
    final z = pf.where((x) => '${x['id']}' == m.group(1)).firstOrNull;
    if (z == null) return _nein(404, 'Portweiterleitung nicht gefunden');
    final offen = z['status'] == 'beantragt' || z['status'] == 'fehler';
    if (m.group(2) == null && methode == 'DELETE') {
      pf.remove(z);
      return _ok;
    }
    if (m.group(2) == '/bewilligen' && methode == 'POST') {
      if (!offen) return _nein(409, 'Status «${z['status']}» — Häuser nur vor dem Einrichten änderbar');
      final h = haeuser();
      if (z['umfang'] == 'gbt' && h.isEmpty) return _nein(400, 'Mindestens ein Haus wählen, aus dem zugegriffen werden darf');
      z
        ..['quell_haeuser'] = h
        ..['quell_text'] = _hausText(h, pfHaeuser.length);
      return _pfEinrichten(z);
    }
    if (m.group(2) == '/ablehnen' && methode == 'POST') {
      final grund = '${k['grund'] ?? ''}'.trim();
      if (grund.isEmpty || grund.length > 500) return _nein(400, 'Grund fehlt oder ist ungültig (höchstens 500 Zeichen)');
      if (!offen) return _nein(409, 'Status «${z['status']}» — aktive bitte löschen');
      z
        ..['status'] = 'abgelehnt'
        ..['ablehnung_grund'] = grund
        ..['fehler'] = null;
      return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  /// null: geht mich nichts an. [darf]: die Person ist Technik oder Praesident.
  ApiAntwort? anfrage(String methode, String pfad, Map<dynamic, dynamic> k, {required bool darf}) {
    final uri = Uri.parse(pfad);
    final p = uri.path;
    final anschluss = p == '/api/isp/subscribers' || RegExp(r'^/api/isp/subscribers/\d+').hasMatch(p);
    final fixIp = p == '/api/isp/fixed-ips' || RegExp(r'^/api/isp/fixed-ips/\d+$').hasMatch(p);
    final listen = p == '/api/isp/wohnungen-options' || p == '/api/isp/unifi-options';
    final portfreigabe = p == '/api/isp/portfreigaben' || RegExp(r'^/api/isp/portfreigaben/(\d+|abgleich)(/|$)').hasMatch(p);
    // Die Liste aller Netzwerk-Antraege gibt es nur fuer die Technik und nur ohne «nur=meine»; alle andern
    // bekommen vom Server ihre eigenen (kein 403) – das und das Anlegen (POST) gehoert nicht hierher
    final netzListe = darf && p == '/api/isp/vlan-requests' && methode == 'GET' && uri.queryParameters['nur'] != 'meine';
    final meins = anschluss ||
        portfreigabe ||
        netzListe ||
        fixIp ||
        listen ||
        p == '/api/isp/erschliessung' ||
        RegExp(r'^/api/isp/erschliessung/\d+/').hasMatch(p) ||
        p == '/api/isp/allgemeine-ports' ||
        RegExp(r'^/api/isp/allgemeine-ports/(\d+$|antraege/)').hasMatch(p);
    if (!meins) return null;
    // Fix-IPs lesen duerfen alle: Bewohner sehen (hier: keine) eigenen
    if (!darf && fixIp && methode == 'GET') return (status: 200, json: {'fixed_ips': <Object>[], 'is_admin': false});
    if (!darf) return _nein(403, 'Nur Technik/Präsident');
    if (methode != 'GET' && perEmail) {
      perEmail = false;
      return (status: 202, json: {'bestaetigung': 'email', 'id': 'kb_beispiel', 'email': 'e…@example.org', 'hinweis': 'Bitte den Link in der E-Mail bestätigen.', 'ablauf': '2026-12-24T12:00:00Z'});
    }
    if (p == '/api/isp/wohnungen-options') return (status: 200, json: {'wohnungen': wohnungen});
    if (p == '/api/isp/unifi-options') return (status: 200, json: unifi);
    if (anschluss) return _anschluss(methode, p, k);
    if (portfreigabe) return _portfreigabe(methode, p, k);
    if (netzListe) return (status: 200, json: {'vlan_requests': netzAntraege});
    if (fixIp) return _fixIp(methode, p, k);
    if (p == '/api/isp/erschliessung') {
      _erschlAbgleichen();
      return (status: 200, json: {'antraege': erschl});
    }
    final e = RegExp(r'^/api/isp/erschliessung/(\d+)/(erledigen|ablehnen)$').firstMatch(p);
    if (e != null && methode == 'POST') {
      final z = erschl.where((a) => '${a['id']}' == e.group(1)).firstOrNull;
      if (z == null) return _nein(404, 'Antrag nicht gefunden');
      if (z['status'] != 'beantragt') return _nein(409, e.group(2) == 'ablehnen' ? 'Nur offene Anträge ablehnen' : 'Nur offene Anträge abschliessen');
      if (e.group(2) == 'ablehnen') {
        final grund = '${k['grund'] ?? ''}'.trim();
        if (grund.isEmpty || grund.length > 500) return _nein(400, 'Grund fehlt oder ist ungültig (höchstens 500 Zeichen)');
        z['status'] = 'abgelehnt';
        z['ablehnung_grund'] = grund;
        return _ok;
      }
      if (z['anschluss_aktiv'] != true) return _nein(409, 'Für dieses Objekt gibt es noch keinen aktiven Anschluss');
      z['status'] = 'erledigt';
      return _ok;
    }
    if (p == '/api/isp/allgemeine-ports' && methode == 'GET') return (status: 200, json: {'ports': _portsMitGeraeten(), 'antraege': antraege});
    final neu = p == '/api/isp/allgemeine-ports' && methode == 'POST';
    final port = RegExp(r'^/api/isp/allgemeine-ports/(\d+)$').firstMatch(p);
    if (neu || (port != null && methode == 'PUT')) {
      final bez = '${k['bezeichnung'] ?? ''}'.trim();
      if (bez.isEmpty || bez.length > 80) return _nein(400, 'Bezeichnung fehlt oder ist zu lang (höchstens 80 Zeichen)');
      final id = neu ? null : int.parse(port!.group(1)!);
      if (ports.any((x) => x['id'] != id && x['bezeichnung'] == bez)) return _nein(409, 'Diese Bezeichnung oder dieser Switch-Port ist schon erfasst');
      final felder = {
        'bezeichnung': bez,
        'haus': int.tryParse('${k['haus'] ?? ''}'),
        'switch_name': '${k['switch_name'] ?? ''}'.trim().isEmpty ? null : '${k['switch_name']}'.trim(),
        'switch_port': '${k['switch_port'] ?? ''}'.trim().isEmpty ? null : '${k['switch_port']}'.trim(),
        'notiz': '${k['notiz'] ?? ''}'.trim().isEmpty ? null : '${k['notiz']}'.trim(),
        'aktiv': k['aktiv'] != false,
      };
      if (neu) {
        ports.add({'id': _naechsterPort++, ...felder});
        return (status: 200, json: ports.last);
      }
      final z = ports.where((x) => x['id'] == id).firstOrNull;
      if (z == null) return _nein(404, 'Port nicht gefunden');
      z.addAll(felder);
      return (status: 200, json: z);
    }
    if (port != null && methode == 'DELETE') {
      final id = int.parse(port.group(1)!);
      if (antraege.any((a) => a['port_id'] == id)) return _nein(409, 'Zu diesem Port gibt es Anträge — bitte stilllegen statt löschen');
      final vorher = ports.length;
      ports.removeWhere((x) => x['id'] == id);
      return ports.length == vorher ? _nein(404, 'Port nicht gefunden') : _ok;
    }
    final a = RegExp(r'^/api/isp/allgemeine-ports/antraege/(\d+)/(gesehen|freigeben|ablehnen|entziehen)$').firstMatch(p);
    if (a == null) return _nein(404, 'Nicht gefunden: $methode $pfad');
    final id = int.parse(a.group(1)!);
    final z = _antrag(id);
    if (z == null) return _nein(404, 'Antrag nicht gefunden');
    switch (a.group(2)) {
      case 'gesehen':
        final pid = int.tryParse(uri.queryParameters['port_id'] ?? '') ?? z['port_id'] as int?;
        final v = _vergleich(id, pid);
        return (status: 200, json: {'text': v.text, 'fremd': v.fremd, 'abweichung': v.abweichung, 'passt': v.passt, 'block_vlan': 139});
      case 'freigeben':
        if (z['status'] != 'beantragt') return _nein(409, 'Nur offene Anträge freigeben');
        final pid = int.tryParse('${k['port_id'] ?? ''}');
        final ziel = ports.where((x) => x['id'] == pid && x['aktiv'] == true).firstOrNull;
        if (ziel == null) return _nein(400, 'Bitte einen aktiven allgemeinen Port wählen');
        final v = _vergleich(id, pid);
        if (v.fremd) return _nein(409, '${v.text} Freigeben ist so nicht möglich.');
        if (v.abweichung && k['abweichung_ok'] != true) return _nein(409, '${v.text} Bitte prüfen und die Abweichung bestätigen.', {'abweichung': true});
        z
          ..['status'] = 'aktiv'
          ..['port_id'] = pid
          ..['port_bezeichnung'] = ziel['bezeichnung']
          ..['ip'] = '${k['ip']}';
        return _ok;
      case 'ablehnen' || 'entziehen':
        final grund = '${k['grund'] ?? ''}'.trim();
        if (grund.isEmpty) return _nein(400, 'Grund fehlt');
        final soll = a.group(2) == 'ablehnen' ? 'beantragt' : 'aktiv';
        if (z['status'] != soll) return _nein(409, 'Der Antrag wurde inzwischen bearbeitet');
        z
          ..['status'] = a.group(2) == 'ablehnen' ? 'abgelehnt' : 'entzogen'
          ..['ablehnung_grund'] = grund;
        return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $pfad');
  }
}
