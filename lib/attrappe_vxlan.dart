// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Nachbau von VXLAN und VRF der Haupt-API fuer Tests und Vorfuehrung, mit erfundenen Daten.
/// Die Person wohnt in Einheit 3 (RW9-3.OG). Regeln wie der Server, soweit es die App betrifft.
class VxAttrappe {
  static const schleife = 'Eine Gegenstelle darf das Netz nie zurück auf ein Rosenweg-VLAN legen, das ohnehin beim Router ankommt — sonst entsteht eine Schleife durch das GBT.';
  static const _schluessel = 'Qm1hZ2ljLWV4YW1wbGUta2V5LW5vdC1yZWFsLTAwMDA=';

  var _naechstes = 7;
  var _naechstesVrf = 3;

  final vrfs = <Map<String, dynamic>>[
    {'id': 2, 'name': 'Heimnetz', 'created_at': '2026-12-01T10:00:00Z', 'netze': [{'fremd': true}]},
  ];

  final vxlans = <Map<String, dynamic>>[
    {
      'id': 5, 'name': 'Juro', 'vni': 1000, 'port': 51820, 'quelle': '100.64.99.30', 'mtu': 1370, 'lernen': false, 'besitz': 'wohnung',
      'besitzer_wohnung_id': 3, 'besitzer_bezeichnung': 'RW9-3.OG', 'unterlage': 'wireguard', 'transfernetz': '10.255.5.0/24',
      'wg_schluessel': 'Um91dGVyLWV4YW1wbGUta2V5LW5vdC1yZWFsLTAwMDA=', 'tunnel_port': 4789,
      'router': {'id': 1, 'bezeichnung': 'Usernetz-Router Haus 9', 'art': 'routeros', 'client_vlan_id': 99},
      'gegenstellen': [
        {'adresse': '100.64.139.101', 'bezeichnung': 'Router Hobbyraum', 'schluessel': _schluessel, 'transfer_ip': '10.255.5.2', 'freigabe': 'wartet', 'wartet_auf': 'wohnung'},
      ],
      'wohnungen': [
        {'wohnung_id': 3, 'eingeladen_am': null, 'angenommen_am': '2026-12-01T10:00:00Z', 'bezeichnung': 'RW9-3.OG'},
        {'wohnung_id': 12, 'eingeladen_am': '2026-12-02T10:00:00Z', 'angenommen_am': '2026-12-03T10:00:00Z', 'bezeichnung': '13.Hobbyraum'},
      ],
      'ist_besitzer': true, 'meine_wohnungen': [3], 'uebergabe': null, 'verwaist': false, 'angehalten': null,
      'aenderungen': [
        {'id': 31, 'wohnung_id': 12, 'bezeichnung': '13.Hobbyraum', 'daten': {'mtu': 1400}, 'am': '2026-12-20T10:00:00Z'},
      ],
      'vermerke': <Map<String, dynamic>>[],
      'netze': [
        {'innen': '20', 'wohnung_bezeichnung': '13.Hobbyraum', 'eigen': false},
      ],
    },
    {
      'id': 6, 'name': 'Atelier-Link', 'vni': 1001, 'port': 4790, 'quelle': '100.64.119.40', 'mtu': 1500, 'lernen': false, 'besitz': 'wohnung',
      'besitzer_wohnung_id': 20, 'besitzer_bezeichnung': '11.EG.1', 'unterlage': 'klar', 'transfernetz': null, 'wg_schluessel': null, 'tunnel_port': 4790,
      'router': {'id': 1, 'bezeichnung': 'Usernetz-Router Haus 9', 'art': 'routeros', 'client_vlan_id': 99},
      'gegenstellen': <Map<String, dynamic>>[],
      'wohnungen': [
        {'wohnung_id': 20, 'eingeladen_am': null, 'angenommen_am': '2026-12-05T10:00:00Z', 'bezeichnung': '11.EG.1'},
        {'wohnung_id': 3, 'eingeladen_am': '2026-12-21T10:00:00Z', 'angenommen_am': null, 'bezeichnung': 'RW9-3.OG'},
      ],
      'ist_besitzer': false, 'meine_wohnungen': [3], 'uebergabe': null, 'verwaist': false, 'angehalten': null,
      'aenderungen': <Map<String, dynamic>>[], 'vermerke': <Map<String, dynamic>>[], 'netze': <Map<String, dynamic>>[],
    },
  ];

  /// Gegenstelle eines fremden VXLANs im eigenen Adressblock: wartet auf meine Zustimmung.
  final _fremdeGegenstellen = <Map<String, dynamic>>[
    {
      'vxlan_id': 9, 'adresse': '100.64.99.33', 'bezeichnung': 'Mein Router', 'freigabe': 'wartet', 'zustimmung_wohnung_id': 3, 'vxlan_name': 'Werkhof',
      'vni': 1005, 'besitz': 'wohnung', 'besitzer_bezeichnung': '13.EG.2', 'fuer_bezeichnung': 'RW9-3.OG', 'fuer': 'wohnung',
    },
  ];

  String? vrfName(Object? id) => vrfs.where((v) => v['id'] == id).firstOrNull?['name'] as String?;

  Map<String, dynamic>? _vx(String id) => vxlans.where((v) => '${v['id']}' == id).firstOrNull;
  static ApiAntwort _ok([Map<String, dynamic> mehr = const {}]) => (status: 200, json: {'ok': true, ...mehr});
  static ApiAntwort _f(int status, String text, [Map<String, dynamic> mehr = const {}]) => (status: status, json: {'error': text, ...mehr});

  String? _pruefen(Map k) {
    final vni = k['vni'];
    if (vni is! int || vni < 1 || vni > 16777215) return 'VNI muss eine Zahl von 1 bis 16777215 sein';
    final wg = (k['unterlage'] ?? 'wireguard') == 'wireguard';
    for (final g in (k['gegenstellen'] as List? ?? const [])) {
      if (g is! Map || !RegExp(r'^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-6])\.\d{1,3}\.\d{1,3}$').hasMatch('${g['adresse']}')) return 'Gegenstelle: nur Adressen aus 100.64.0.0/10';
      if (wg && !RegExp(r'^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$').hasMatch('${g['schluessel'] ?? ''}')) return 'Gegenstelle ${g['adresse']}: WireGuard-Schlüssel fehlt oder ist ungültig';
    }
    return null;
  }

  ApiAntwort? anfrage(String methode, String pfad, Map k, {required List<Map<String, dynamic>> netze}) {
    final uri = Uri.parse(pfad);
    final p = uri.path, q = uri.queryParameters;
    if (p == '/api/isp/usernetz-vrfs') {
      if (methode == 'GET') return q['wohnung_id'] == '3' ? (status: 200, json: {'vrfs': vrfs}) : _f(403, 'Nicht deine Wohnung');
      if (methode == 'POST') {
        final name = '${k['name'] ?? ''}';
        if (k['wohnung_id'] != 3) return _f(403, 'Nicht deine Wohnung');
        if (!RegExp(r'^[A-Za-z0-9 ._-]{1,32}$').hasMatch(name)) return _f(400, 'Name: 1–32 Zeichen, nur Buchstaben, Ziffern, Leerzeichen und . _ -');
        if (vrfs.any((v) => v['name'] == name)) return _f(409, 'Diesen Namen gibt es in der Wohnung schon');
        final v = {'id': _naechstesVrf++, 'name': name, 'created_at': '2026-12-23T10:00:00Z', 'netze': <Map<String, dynamic>>[]};
        vrfs.add(v);
        return (status: 200, json: v);
      }
    }
    if (!p.startsWith('/api/isp/vxlans')) return null;
    final rest = p.substring('/api/isp/vxlans'.length);
    if (rest.isEmpty && methode == 'GET') {
      if (q['wohnung_id'] != null && q['wohnung_id'] != '3') return _f(403, 'Nicht deine Wohnung');
      return (
        status: 200,
        json: {'vxlans': vxlans, 'vorgaben': {'unterlage': 'wireguard', 'port': 4789, 'mtu': 1500, 'lernen': false, 'port_wireguard': 51820, 'mtu_wireguard': 1370}, 'schleife_hinweis': schleife, 'is_admin': false}
      );
    }
    if (rest == '/zustimmungen' && methode == 'GET') {
      return (
        status: 200,
        json: {
          'gegenstellen': _fremdeGegenstellen,
          'uebergaben': <Map<String, dynamic>>[],
          'aenderungen': [
            for (final v in vxlans)
              if (v['ist_besitzer'] == true)
                for (final a in (v['aenderungen'] as List)) {...(a as Map<String, dynamic>), 'vxlan_id': v['id'], 'vxlan_name': v['name'], 'vni': v['vni'], 'beantragt_am': a['am']},
          ],
        }
      );
    }
    if (rest == '/formular' && methode == 'GET') {
      if (q['wohnung_id'] != '3') return _f(403, 'Nicht deine Wohnung');
      final vx = q['vxlan_id'];
      return (
        status: 200,
        json: {
          'wohnung_id': 3,
          'netze': [
            for (final n in netze)
              if (n['wohnung_id'] == 3 && n['is_owner'] == true && n['status'] == 'deployed')
                {
                  'id': n['id'], 'name': n['gewuenschter_name'], 'vlan_id': n['vlan_id'], 'kind': n['kind'], 'with_wlan': n['with_wlan'], 'status': n['status'],
                  'vxlan_id': n['vxlan_id'], 'vxlan_innen': n['vxlan_innen'], 'art': n['art'], 'portfreigaben': 0, 'anderes_vxlan': null,
                },
          ],
          'belegte_innen': vx == '5' ? [{'innen': '20', 'wohnung_bezeichnung': '13.Hobbyraum'}] : <Map<String, dynamic>>[],
          'vni_vorschlag': vx == null ? 1002 : _vx(vx)?['vni'],
          'port_vorschlag': {'klar': 4791, 'wireguard': 51821},
          'quellen': [
            {'ip': '100.64.99.30', 'vorgabe': true, 'hinweis': 'Usernetz-Router der Einheit (.n0)'},
            {'ip': '100.64.99.34', 'vorgabe': false, 'hinweis': null},
          ],
          'vorschlaege': [{'adresse': '100.64.139.101', 'bezeichnung': 'ROUTERR13H1'}],
          'hinweis': null,
          'vorgaben': {'unterlage': 'wireguard', 'port': 4789, 'mtu': 1500, 'lernen': false, 'port_wireguard': 51820, 'mtu_wireguard': 1370},
          'schleife_hinweis': schleife,
        }
      );
    }
    if (rest.isEmpty && methode == 'POST') {
      if (k['wohnung_id'] != 3) return _f(403, 'Nicht deine Wohnung');
      if (k['schleife_bestaetigt'] != true) return _f(400, 'Bitte den Schleifen-Hinweis bestätigen', {'schleife_hinweis': schleife});
      final f = _pruefen(k);
      if (f != null) return _f(400, f);
      if (vxlans.any((v) => v['vni'] == k['vni'])) return _f(409, 'VNI auf diesem Router belegt', {'vni_vorschlag': 1002});
      final wg = (k['unterlage'] ?? 'wireguard') == 'wireguard';
      vxlans.add({
        'id': _naechstes++, 'name': k['name'], 'vni': k['vni'], 'port': k['port'], 'quelle': k['quelle'], 'mtu': k['mtu'], 'lernen': k['lernen'] == true,
        'besitz': 'wohnung', 'besitzer_wohnung_id': 3, 'besitzer_bezeichnung': 'RW9-3.OG', 'unterlage': wg ? 'wireguard' : 'klar',
        'transfernetz': null, 'wg_schluessel': null, 'tunnel_port': k['port'],
        'router': {'id': 1, 'bezeichnung': 'Usernetz-Router Haus 9', 'art': 'routeros', 'client_vlan_id': 99},
        'gegenstellen': [
          for (final g in (k['gegenstellen'] as List? ?? const [])) {...(g as Map).cast<String, dynamic>(), 'transfer_ip': null, 'freigabe': 'wartet', 'wartet_auf': 'wohnung'},
        ],
        'wohnungen': [{'wohnung_id': 3, 'eingeladen_am': null, 'angenommen_am': '2026-12-23T10:00:00Z', 'bezeichnung': 'RW9-3.OG'}],
        'ist_besitzer': true, 'meine_wohnungen': [3], 'uebergabe': null, 'verwaist': false, 'angehalten': null,
        'aenderungen': <Map<String, dynamic>>[], 'vermerke': <Map<String, dynamic>>[],
        'netze': [
          for (final n in (k['netze'] as List? ?? const []))
            {'id': (n as Map)['antrag_id'], 'name': netze.where((x) => x['id'] == n['antrag_id']).firstOrNull?['gewuenschter_name'], 'innen': '${n['innen']}', 'eigen': true, 'wohnung_bezeichnung': 'RW9-3.OG', 'status': 'deployed'},
        ],
      });
      return (status: 200, json: vxlans.last);
    }
    final m = RegExp(r'^/(\d+)(/.*)?$').firstMatch(rest);
    if (m == null) return _f(404, 'Nicht gefunden');
    final v = _vx(m.group(1)!);
    if (v == null) return _f(404, 'VXLAN nicht gefunden');
    final teil = m.group(2) ?? '';
    final besitzer = v['ist_besitzer'] == true;
    final wohnungen = v['wohnungen'] as List;
    bool dabei(Object? w) => v['besitzer_wohnung_id'] == w || wohnungen.any((x) => x['wohnung_id'] == w && x['angenommen_am'] != null);
    switch ('$methode $teil') {
      case 'PUT ':
        if (k.containsKey('gegenstellen') && k['schleife_bestaetigt'] != true) return _f(400, 'Bitte den Schleifen-Hinweis bestätigen', {'schleife_hinweis': schleife});
        if (!besitzer) {
          if (!dabei(k['wohnung_id'] ?? 3)) return _f(403, 'Nur Besitzerin und Teilnehmerinnen ändern das VXLAN');
          (v['aenderungen'] as List).add({'id': 40, 'wohnung_id': 3, 'bezeichnung': 'RW9-3.OG', 'daten': Map<String, dynamic>.from(k)..remove('schleife_bestaetigt'), 'am': '2026-12-23T10:00:00Z'});
          return (status: 202, json: {'ok': true, 'wartet': true, 'aenderung_id': 40});
        }
        final f = _pruefen({...v, ...k});
        if (f != null) return _f(400, f);
        for (final n in const ['name', 'vni', 'port', 'quelle', 'mtu', 'lernen', 'unterlage']) {
          if (k.containsKey(n)) v[n] = k[n];
        }
        if (k.containsKey('gegenstellen')) {
          final alt = {for (final g in (v['gegenstellen'] as List)) g['adresse']: g};
          v['gegenstellen'] = [
            for (final g in (k['gegenstellen'] as List))
              {...?alt[(g as Map)['adresse']] as Map<String, dynamic>?, ...g.cast<String, dynamic>(), if (!alt.containsKey(g['adresse'])) ...{'freigabe': 'wartet', 'wartet_auf': 'wohnung'}},
          ];
        }
        return (status: 200, json: v);
      case 'PUT /netze':
        if (!dabei(k['wohnung_id'])) return _f(400, 'Diese Wohnung ist nicht (oder noch nicht angenommen) im VXLAN');
        final neu = [for (final n in (k['netze'] as List? ?? const [])) n as Map];
        final fremd = [for (final n in (v['netze'] as List)) if (n['eigen'] != true) n];
        for (final n in neu) {
          if (fremd.any((x) => '${x['innen']}' == '${n['innen']}')) {
            return _f(400, n['innen'] == 'untagged' ? 'Ungetaggt ist im VXLAN schon vergeben' : 'Innere VLAN-ID ${n['innen']} ist im VXLAN schon vergeben');
          }
        }
        v['netze'] = [
          ...fremd,
          for (final n in neu)
            {'id': n['antrag_id'], 'name': netze.where((x) => x['id'] == n['antrag_id']).firstOrNull?['gewuenschter_name'], 'innen': '${n['innen']}', 'eigen': true, 'wohnung_bezeichnung': 'RW9-3.OG', 'status': 'deployed'},
        ];
        for (final x in netze) {
          final n = neu.where((n) => n['antrag_id'] == x['id']).firstOrNull;
          if (n != null) {
            x['vxlan_id'] = v['id'];
            x['vxlan_innen'] = '${n['innen']}';
          } else if (x['vxlan_id'] == v['id']) {
            x['vxlan_id'] = null;
            x['vxlan_innen'] = null;
          }
        }
        return (status: 200, json: v);
      case 'DELETE ':
        if (!besitzer) return _f(403, 'Nur die Besitzerin löscht das VXLAN');
        final andere = (v['netze'] as List).where((n) => n['eigen'] != true).length;
        if (andere > 0) return _f(409, 'Noch $andere Netz(e) anderer Wohnungen hängen am VXLAN');
        vxlans.remove(v);
        return _ok();
      case 'POST /einladungen':
        if (!besitzer) return _f(403, 'Nur die Besitzerin lädt ein');
        final name = '${k['wohnung'] ?? ''}';
        if (name != '9.EG.3') return _f(404, 'Wohnung nicht gefunden (Bezeichnung wie «9.EG.3»)');
        wohnungen.add({'wohnung_id': 30, 'eingeladen_am': '2026-12-23T10:00:00Z', 'angenommen_am': null, 'bezeichnung': name});
        return _ok();
      case 'POST /annehmen':
        final w = wohnungen.where((x) => x['wohnung_id'] == k['wohnung_id'] && x['angenommen_am'] == null).firstOrNull;
        if (w == null) return _f(404, 'Keine offene Einladung für diese Wohnung');
        w['angenommen_am'] = '2026-12-23T10:00:00Z';
        return _ok();
      case 'PUT /besitz':
        if (!besitzer) return _f(403, 'Nur die Besitzerin übergibt');
        final w = wohnungen.where((x) => x['wohnung_id'] == k['wohnung_id'] && x['angenommen_am'] != null).firstOrNull;
        if (w == null) return _f(400, 'Nur an eine Wohnung, die die Einladung angenommen hat');
        v['uebergabe'] = {'wohnung_id': w['wohnung_id'], 'bezeichnung': w['bezeichnung'], 'am': '2026-12-23T10:00:00Z'};
        return _ok({'wartet': true});
      case 'POST /besitz/ablehnen':
        if (v['uebergabe'] == null) return _f(404, 'Keine Übergabe offen');
        v['uebergabe'] = null;
        return _ok();
      case 'POST /gegenstellen/entscheid':
        if (k['entscheid'] == 'erneut') {
          if (!besitzer) return _f(403, 'Nur die Besitzerin fragt erneut an');
          return _ok();
        }
        return _f(403, 'Zustimmen kann nur, wer in der Wohnung dieses Adressblocks wohnt');
    }
    final w = RegExp(r'^DELETE /wohnungen/(\d+)$').firstMatch('$methode $teil');
    if (w != null) {
      final id = int.parse(w.group(1)!);
      if (id == v['besitzer_wohnung_id']) return _f(400, 'Die Besitzer-Wohnung übergibt zuerst den Besitz');
      if (!besitzer && id != 3) return _f(403, 'Nur die Besitzerin entfernt andere Wohnungen');
      wohnungen.removeWhere((x) => x['wohnung_id'] == id);
      if (id == 3 && !besitzer) vxlans.remove(v);
      return _ok({'entfernt': true});
    }
    final a = RegExp(r'^(POST|DELETE) /aenderungen/(\d+)$').firstMatch('$methode $teil');
    if (a != null) {
      final liste = v['aenderungen'] as List;
      final x = liste.where((x) => '${x['id']}' == a.group(2)).firstOrNull;
      if (x == null) return _f(404, 'Kein offener Antrag');
      if (methode == 'POST') {
        if (!besitzer) return _f(403, 'Nur die Besitzerin entscheidet');
        if (k['entscheid'] == 'ja') (x['daten'] as Map).forEach((n, w) => v['$n'] = w);
        liste.remove(x);
        return _ok({'bewilligt': k['entscheid'] == 'ja'});
      }
      liste.remove(x);
      return _ok();
    }
    return _f(404, 'Nicht gefunden: $methode $pfad');
  }

  /// Entscheid ueber eine Gegenstelle eines fremden VXLANs im eigenen Block (vxlan_id 9 gibt es nur hier).
  ApiAntwort? fremdEntscheid(String methode, String pfad, Map k) {
    if (methode != 'POST' || pfad != '/api/isp/vxlans/9/gegenstellen/entscheid') return null;
    final g = _fremdeGegenstellen.where((g) => g['adresse'] == k['adresse']).firstOrNull;
    if (g == null) return _f(404, 'Gegenstelle nicht gefunden');
    g['freigabe'] = k['entscheid'] == 'ja' ? 'frei' : 'abgelehnt';
    return _ok();
  }
}
