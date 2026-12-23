// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Nachbau der Technik-Endpunkte fuer Tests (Welle 8a): /api/isp/erschliessung und
/// /api/isp/allgemeine-ports, mit erfundenen Daten. Regeln wie der Server, soweit es die App
/// betrifft; ohne die Rolle antwortet alles mit 403 «Nur Technik/Präsident».
class TechnikAttrappe {
  static ApiAntwort _nein(int status, String text, [Map<String, dynamic> mehr = const {}]) => (status: status, json: {'error': text, ...mehr});
  static const ApiAntwort _ok = (status: 200, json: {'ok': true});

  var _naechsterPort = 4;

  /// Wo «UniFi» das Geraet eines Antrags sieht: Port-ID, 'fremd' (Dose einer anderen Wohnung) oder null (nicht gesehen).
  final gesehenAn = <int, Object?>{81: 2};

  /// Naechste Antwort auf heikle Aktionen: 202 «Bestätigung per E-Mail» (Anmeldung mit der Karte).
  bool perEmail = false;

  final erschl = <Map<String, dynamic>>[
    {
      'id': 71, 'wohnung_id': 40, 'wohnung_bezeichnung': '13.2.1', 'stweg': 'RW13', 'antragsteller_email': 'hans.beispiel@example.org',
      'rolle_text': 'Eigentümer', 'created_at': '2026-12-20T09:15:00Z', 'ausgeblendet_am': null, 'status': 'beantragt', 'art': 'ftth',
      'art_text': 'Glasfaser bis in die Wohnung', 'bemerkung': 'Dose im Wohnzimmer gewünscht', 'ablehnung_grund': null,
      'kontakt_ungueltig': false, 'anschluss': null, 'anschluss_aktiv': false,
    },
    {
      'id': 72, 'wohnung_id': 41, 'wohnung_bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9', 'antragsteller_email': 'vera.vorlage@example.org',
      'rolle_text': 'Mieterin', 'created_at': '2026-12-21T17:40:00Z', 'ausgeblendet_am': null, 'status': 'beantragt', 'art': 'kupfer',
      'art_text': 'Netzwerkdose (Kupfer)', 'bemerkung': null, 'ablehnung_grund': null,
      'kontakt_ungueltig': true, 'anschluss': {'id': 9, 'status': 'geplant'}, 'anschluss_aktiv': false,
    },
    {
      'id': 70, 'wohnung_id': 42, 'wohnung_bezeichnung': '11.1.2', 'stweg': 'RW11', 'antragsteller_email': 'karl.kopie@example.org',
      'rolle_text': 'Eigentümer', 'created_at': '2026-12-01T08:00:00Z', 'ausgeblendet_am': '2026-12-05T08:00:00Z', 'status': 'abgelehnt', 'art': 'ftth',
      'art_text': 'Glasfaser bis in die Wohnung', 'bemerkung': null, 'ablehnung_grund': 'Leerrohr fehlt',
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

  /// null: geht mich nichts an. [darf]: die Person ist Technik oder Praesident.
  ApiAntwort? anfrage(String methode, String pfad, Map<dynamic, dynamic> k, {required bool darf}) {
    final uri = Uri.parse(pfad);
    final p = uri.path;
    final meins = p == '/api/isp/erschliessung' ||
        RegExp(r'^/api/isp/erschliessung/\d+/').hasMatch(p) ||
        p == '/api/isp/allgemeine-ports' ||
        RegExp(r'^/api/isp/allgemeine-ports/(\d+$|antraege/)').hasMatch(p);
    if (!meins) return null;
    if (!darf) return _nein(403, 'Nur Technik/Präsident');
    if (methode != 'GET' && perEmail) {
      perEmail = false;
      return (status: 202, json: {'bestaetigung': 'email', 'id': 'kb_beispiel', 'email': 'e…@example.org', 'hinweis': 'Bitte den Link in der E-Mail bestätigen.', 'ablauf': '2026-12-24T12:00:00Z'});
    }
    if (p == '/api/isp/erschliessung') return (status: 200, json: {'antraege': erschl});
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
