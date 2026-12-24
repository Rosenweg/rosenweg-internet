// SPDX-License-Identifier: GPL-3.0-or-later
//
// Geraet an einem allgemeinen Anschluss: eine Netzwerkdose, die zu keiner Wohnung gehoert
// (z. B. Zivilschutzraum). Bewohner melden ein eigenes Geraet daran an und waehlen eine
// freie Adresse aus dem Block ihrer Wohnung; die Technik gibt frei. Gehoert zum ANSCHLUSS,
// nicht zu den Netzwerk-Antraegen. Kern-API: /api/isp/allgemeine-ports/me (Website
// api/lib/allgemeine-ports.js); die Regeln prueft der Server.
import 'daten.dart';

String? _text(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int? _zahl(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

List<Map<String, dynamic>> _objekte(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

/// MAC in Kleinbuchstaben mit Doppelpunkten, oder null (nimmt auch «AA-BB-…»).
String? allgMacLesen(String roh) {
  final hex = roh.toLowerCase().replaceAll(RegExp('[^0-9a-f]'), '');
  if (hex.length != 12) return null;
  return [for (var i = 0; i < 12; i += 2) hex.substring(i, i + 2)].join(':');
}

/// Fehlertext wie der Server, oder null.
String? allgMacFehler(String roh) {
  final mac = allgMacLesen(roh);
  if (mac == null) return 'Keine gültige MAC-Adresse';
  final hex = mac.replaceAll(':', '');
  if (hex == '000000000000' || hex == 'ffffffffffff' || (int.parse(hex.substring(0, 2), radix: 16) & 1) == 1) return 'Das ist keine Geräte-MAC';
  return null;
}

/// Name des Geraets: Pflicht, hoechstens 80 Zeichen, keine spitzen Klammern (wie der Server).
String? allgNameFehler(String roh) {
  final s = roh.trim();
  if (s.isEmpty) return 'Bitte einen Namen für das Gerät angeben';
  if (s.length > 80 || RegExp('[<>\u0000-\u001F\u007F]').hasMatch(s)) return 'Name ist ungültig (höchstens 80 Zeichen)';
  return null;
}

/// Ort der Dose als Freitext, wenn sie nicht in der Liste steht.
String? allgOrtFehler(String roh) {
  final s = roh.trim();
  if (s.isEmpty) return 'Bitte beschreiben, wo die Dose ist';
  if (s.length > 200 || RegExp('[<>\u0000-\u001F\u007F]').hasMatch(s)) return 'Ort ist ungültig (höchstens 200 Zeichen)';
  return null;
}

/// Eine allgemeine Dose aus der Liste der Technik.
class AllgPort {
  const AllgPort({required this.id, required this.bezeichnung, this.haus});
  final int id;
  final String bezeichnung;
  final int? haus;

  String get titel => haus == null ? bezeichnung : 'Haus $haus – $bezeichnung';

  static AllgPort? aus(Map<String, dynamic> j) {
    final id = _zahl(j['id']), b = _text(j['bezeichnung']);
    return id == null || b == null ? null : AllgPort(id: id, bezeichnung: b, haus: _zahl(j['haus']));
  }
}

/// Ein angemeldetes Geraet (Antrag oder Freigabe).
class AllgAntrag {
  const AllgAntrag({
    required this.id,
    required this.anschluss,
    required this.bezeichnung,
    required this.mac,
    required this.ip,
    required this.status,
    this.portBezeichnung,
    this.ort,
    this.grund,
    this.angaben,
  });
  final int id;
  final int anschluss;
  final String bezeichnung;
  final String mac;
  final String ip;

  /// beantragt | aktiv | abgelehnt | entzogen
  final String status;
  final String? portBezeichnung;
  final String? ort;
  final String? grund;

  /// Maske, Gateway, DNS (IPv4 und IPv6) fuers Einrichten von Hand; nur bei aktiven Geraeten,
  /// null, wenn der Server nichts liefert.
  final Map<String, dynamic>? angaben;

  bool get offen => status == 'beantragt' || status == 'aktiv';

  String get wo => portBezeichnung ?? 'Ort: ${ort ?? '—'}';

  String get statusText => switch (status) {
        'beantragt' => 'Beantragt – wartet auf die Technik',
        'aktiv' => 'Aktiv',
        'abgelehnt' => 'Abgelehnt',
        'entzogen' => 'Beendet',
        _ => status,
      };

  static AllgAntrag? aus(Map<String, dynamic> j) {
    final id = _zahl(j['id']), sid = _zahl(j['subscriber_id']);
    if (id == null || sid == null) return null;
    return AllgAntrag(
      id: id,
      anschluss: sid,
      bezeichnung: _text(j['bezeichnung']) ?? 'Gerät',
      mac: _text(j['mac']) ?? '',
      ip: _text(j['ip']) ?? '',
      status: _text(j['status']) ?? '',
      portBezeichnung: _text(j['port_bezeichnung']),
      ort: _text(j['ort']),
      grund: _text(j['ablehnung_grund']),
      angaben: j['angaben'] is Map<String, dynamic> ? j['angaben'] as Map<String, dynamic> : null,
    );
  }
}

/// Eigener Anschluss, zu dessen Wohnung das Geraet gehoert.
class AllgAnschluss {
  const AllgAnschluss({required this.id, required this.name});
  final int id;
  final String name;
}

class AllgDaten {
  const AllgDaten({this.ports = const [], this.antraege = const [], this.anschluesse = const [], this.hoechstens = 5});
  final List<AllgPort> ports;
  final List<AllgAntrag> antraege;
  final List<AllgAnschluss> anschluesse;
  final int hoechstens;

  /// Nichts zu zeigen: kein eigener Anschluss und kein Eintrag.
  bool get leer => anschluesse.isEmpty && antraege.isEmpty;

  factory AllgDaten.aus(Map<String, dynamic> j) => AllgDaten(
        ports: [for (final p in _objekte(j['ports'])) ?AllgPort.aus(p)],
        antraege: [for (final a in _objekte(j['antraege'])) ?AllgAntrag.aus(a)],
        anschluesse: [
          for (final a in _objekte(j['anschluesse']))
            if (_zahl(a['id']) != null) AllgAnschluss(id: _zahl(a['id'])!, name: _text(a['label']) ?? 'Anschluss ${a['id']}'),
        ],
        hoechstens: _zahl(j['hoechstens']) ?? 5,
      );

  /// Freie Adressen im Block von [a], ohne die schon in eigenen Antraegen vorgesehenen.
  List<String> freieAdressen(Anschluss? a) {
    final vorgesehen = {for (final x in antraege) if (x.offen) x.ip};
    return [
      for (final x in a?.adressblock?.adressen ?? const <BlockAdresse>[])
        if (!x.technik && !x.belegt && !vorgesehen.contains(x.ip)) x.ip,
    ];
  }
}

extension AllgemeinApi on IspApi {
  Future<AllgDaten> allgemein() async => AllgDaten.aus(await api.objekt('/api/isp/allgemeine-ports/me'));

  /// Entweder [port] aus der Liste oder [ort] als Freitext.
  Future<void> allgBeantragen({required int anschluss, int? port, String? ort, required String name, required String mac, required String ip}) =>
      api.post('/api/isp/allgemeine-ports/me', {
        'subscriber_id': anschluss,
        'port_id': port,
        'ort': port == null ? ort?.trim() : '',
        'bezeichnung': name.trim(),
        'mac': allgMacLesen(mac) ?? mac.trim(),
        'ip': ip,
      });

  /// Offenen Antrag zurueckziehen, aktive Freigabe zurueckgeben, Erledigtes aus der Liste nehmen.
  Future<void> allgEntfernen(int id) => api.delete('/api/isp/allgemeine-ports/me/$id');
}
