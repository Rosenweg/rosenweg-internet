// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht (wie isp-admin.html), Teil 8a: Antraege auf Erschliessung und allgemeine
// Ports. Nur fuer Technik und Praesident; ob jemand darf, entscheidet allein der Server
// (403 «Nur Technik/Präsident»). Die App haelt davon nichts fest: kein Zwischenspeicher,
// keine Benachrichtigung, nichts im Protokoll.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'texte.dart';

String? _t(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int? _z(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

List<Map<String, dynamic>> _objekte(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

/// Antrag auf Erschliessung in der Liste der Technik (GET /api/isp/erschliessung).
class TkErschlAntrag {
  const TkErschlAntrag({
    required this.id,
    required this.status,
    this.wohnungId,
    this.wohnung,
    this.stweg,
    this.email,
    this.rolle,
    this.erstellt,
    this.erstelltZeit,
    this.ausgeblendet = false,
    this.kontaktUngueltig = false,
    this.art,
    this.artText,
    this.bemerkung,
    this.grund,
    this.anschlussId,
    this.anschlussStatus,
    this.anschlussAktiv = false,
  });

  final int id;

  /// 'beantragt' | 'erledigt' | 'abgelehnt' | 'zurueckgezogen'
  final String status;
  final int? wohnungId;
  final String? wohnung;
  final String? stweg;
  final String? email;
  final String? rolle;

  /// Datum des Antrags (JJJJ-MM-TT).
  final String? erstellt;

  /// Zeitpunkt des Antrags, wie der Server ihn schickt (`created_at`, ISO) – fuer «seit» in den Aufgaben.
  final String? erstelltZeit;

  /// Der Antragsteller hat den erledigten/abgelehnten Antrag bei sich ausgeblendet.
  final bool ausgeblendet;

  /// Der Antragsteller hat heute keinen gueltigen Kontakt mehr zu diesem Objekt.
  final bool kontaktUngueltig;
  final String? art;
  final String? artText;
  final String? bemerkung;
  final String? grund;

  /// Fuer das Objekt besteht schon ein Anschluss, der noch nicht aktiv ist.
  final int? anschlussId;
  final String? anschlussStatus;
  final bool anschlussAktiv;

  factory TkErschlAntrag.aus(Map<String, dynamic> j) {
    final a = j['anschluss'];
    final am = _t(j['created_at']);
    return TkErschlAntrag(
      id: _z(j['id']) ?? 0,
      status: _t(j['status']) ?? 'beantragt',
      wohnungId: _z(j['wohnung_id']),
      wohnung: _t(j['wohnung_bezeichnung']),
      stweg: _t(j['stweg']),
      email: _t(j['antragsteller_email']),
      rolle: _t(j['rolle_text']),
      erstellt: am == null ? null : (am.length > 10 ? am.substring(0, 10) : am),
      erstelltZeit: am,
      ausgeblendet: j['ausgeblendet_am'] != null,
      kontaktUngueltig: j['kontakt_ungueltig'] == true,
      art: _t(j['art']),
      artText: _t(j['art_text']),
      bemerkung: _t(j['bemerkung']),
      grund: _t(j['ablehnung_grund']),
      anschlussId: a is Map ? _z(a['id']) : null,
      anschlussStatus: a is Map ? _t(a['status']) : null,
      anschlussAktiv: j['anschluss_aktiv'] == true,
    );
  }

  bool get offen => status == 'beantragt';

  String get statusText => switch (status) {
        'beantragt' => Stand.wartetKurz,
        'erledigt' => 'erledigt',
        'abgelehnt' => Stand.abgelehntKurz,
        'zurueckgezogen' => 'zurückgezogen',
        _ => status,
      };

  StatusArt get statusArt => switch (status) {
        'beantragt' => StatusArt.warn,
        'erledigt' => StatusArt.gut,
        'abgelehnt' => StatusArt.schlecht,
        _ => StatusArt.grau,
      };
}

/// Genehmigtes Geraet an einem allgemeinen Port.
class TkAllgGeraet {
  const TkAllgGeraet({required this.mac, required this.ip, required this.bezeichnung, this.wohnung});
  final String mac;
  final String ip;
  final String bezeichnung;
  final String? wohnung;
}

/// Allgemeiner Port, wie ihn die Technik sieht (mit Switch, Port, Notiz).
class TkAllgPort {
  const TkAllgPort({
    required this.id,
    required this.bezeichnung,
    this.haus,
    this.switchName,
    this.switchPort,
    this.aktiv = true,
    this.notiz,
    this.geraete = const [],
  });
  final int id;
  final String bezeichnung;
  final String? haus;
  final String? switchName;
  final String? switchPort;
  final bool aktiv;
  final String? notiz;
  final List<TkAllgGeraet> geraete;

  factory TkAllgPort.aus(Map<String, dynamic> j) => TkAllgPort(
        id: _z(j['id']) ?? 0,
        bezeichnung: _t(j['bezeichnung']) ?? 'Allgemeiner Anschluss ${j['id']}',
        haus: _t(j['haus']),
        switchName: _t(j['switch_name']),
        switchPort: _t(j['switch_port']),
        aktiv: j['aktiv'] != false,
        notiz: _t(j['notiz']),
        geraete: [
          for (final g in _objekte(j['geraete']))
            TkAllgGeraet(mac: _t(g['mac']) ?? '', ip: _t(g['ip']) ?? '', bezeichnung: _t(g['bezeichnung']) ?? '', wohnung: _t(g['wohnung'])),
        ],
      );

  /// «Haus 9 · sw-haus9 :12 · stillgelegt» wie in der Web-Liste.
  String get ort => [
        if (haus != null) 'Haus $haus',
        '${switchName ?? 'Switch —'}${switchPort != null ? ' :$switchPort' : ''}',
        if (!aktiv) 'stillgelegt',
      ].join(' · ');
}

/// Antrag eines Bewohners, ein Geraet an einem allgemeinen Port zu betreiben.
class TkAllgAntrag {
  const TkAllgAntrag({
    required this.id,
    required this.bezeichnung,
    required this.status,
    required this.ip,
    required this.mac,
    this.portId,
    this.portBezeichnung,
    this.ort,
    this.wohnung,
    this.anschluss,
    this.erstelltVon,
    this.erstellt,
    this.grund,
  });
  final int id;
  final String bezeichnung;

  /// 'beantragt' | 'aktiv' | 'abgelehnt' | 'entzogen'
  final String status;
  final String ip;
  final String mac;
  final int? portId;
  final String? portBezeichnung;

  /// Freitext des Bewohners, wenn die Dose nicht in der Liste stand.
  final String? ort;
  final String? wohnung;
  final int? anschluss;
  final String? erstelltVon;

  /// Zeitpunkt des Antrags (`created_at`, ISO).
  final String? erstellt;
  final String? grund;

  factory TkAllgAntrag.aus(Map<String, dynamic> j) => TkAllgAntrag(
        id: _z(j['id']) ?? 0,
        bezeichnung: _t(j['bezeichnung']) ?? 'Gerät',
        status: _t(j['status']) ?? 'beantragt',
        ip: _t(j['ip']) ?? '',
        mac: _t(j['mac']) ?? '',
        portId: _z(j['port_id']),
        portBezeichnung: _t(j['port_bezeichnung']),
        ort: _t(j['ort']),
        wohnung: _t(j['wohnung_bezeichnung']),
        anschluss: _z(j['subscriber_id']),
        erstelltVon: _t(j['erstellt_von']),
        erstellt: _t(j['created_at']),
        grund: _t(j['ablehnung_grund']),
      );

  String get fuer => wohnung ?? 'Anschluss ${anschluss ?? '?'}';

  String get statusText => switch (status) {
        'beantragt' => Stand.wartetKurz,
        'aktiv' => Stand.laeuftKurz,
        'abgelehnt' => Stand.abgelehntKurz,
        'entzogen' => 'entzogen',
        _ => status,
      };

  StatusArt get statusArt => switch (status) {
        'beantragt' => StatusArt.warn,
        'aktiv' => StatusArt.gut,
        'abgelehnt' => StatusArt.schlecht,
        _ => StatusArt.grau,
      };
}

class TkAllgDaten {
  const TkAllgDaten({this.ports = const [], this.antraege = const []});
  final List<TkAllgPort> ports;
  final List<TkAllgAntrag> antraege;

  factory TkAllgDaten.aus(Map<String, dynamic> j) => TkAllgDaten(
        ports: [for (final p in _objekte(j['ports'])) TkAllgPort.aus(p)],
        antraege: [for (final a in _objekte(j['antraege'])) TkAllgAntrag.aus(a)],
      );

  int get offen => antraege.where((a) => a.status == 'beantragt').length;
}

/// Auskunft «wo sieht UniFi das Geraet» vor dem Freigeben (nur Auskunft; der Server prueft
/// beim Freigeben selbst nochmals).
class TkGesehen {
  const TkGesehen({this.text = '', this.fremd = false, this.abweichung = false, this.passt = false, this.blockVlan});
  final String text;

  /// Das Geraet haengt an der Dose einer anderen Wohnung: Freigeben ist so nicht moeglich.
  final bool fremd;

  /// Nicht am gewaehlten Port gesehen: Freigeben nur mit ausdruecklicher Bestaetigung.
  final bool abweichung;
  final bool passt;
  final int? blockVlan;

  factory TkGesehen.aus(Map<String, dynamic> j) => TkGesehen(
        text: _t(j['text']) ?? '',
        fremd: j['fremd'] == true,
        abweichung: j['abweichung'] != null && j['abweichung'] != false,
        passt: j['passt'] == true,
        blockVlan: _z(j['block_vlan']),
      );
}

/// Verlangt der Server beim Freigeben eine Bestaetigung der Abweichung? (Feld `abweichung` der Fehlerantwort)
bool tkAbweichungVerlangt(Object fehler) {
  final j = fehler is ApiFehler ? fehler.json : null;
  return j is Map && j['abweichung'] != null && j['abweichung'] != false;
}

extension TechnikApi on IspApi {
  Future<List<TkErschlAntrag>> tkErschliessung() async {
    final j = await api.objekt('/api/isp/erschliessung');
    return [for (final a in _objekte(j['antraege'])) TkErschlAntrag.aus(a)];
  }

  /// Abschliessen: geht nur, wenn der Anschluss fuer das Objekt angelegt und aktiv ist (prueft der Server).
  Future<void> tkErschlErledigen(int id) => api.post('/api/isp/erschliessung/$id/erledigen', const <String, dynamic>{});

  /// Den Grund sieht die Person.
  Future<void> tkErschlAblehnen(int id, String grund) => api.post('/api/isp/erschliessung/$id/ablehnen', {'grund': grund});

  Future<TkAllgDaten> tkAllgemein() async => TkAllgDaten.aus(await api.objekt('/api/isp/allgemeine-ports'));

  /// Port erfassen ([id] null) oder aendern. Felder wie im Web: bezeichnung, haus, switch_name, switch_port, notiz, aktiv.
  Future<void> tkAllgPortSpeichern(int? id, Map<String, dynamic> felder) =>
      id == null ? api.post('/api/isp/allgemeine-ports', felder) : api.put('/api/isp/allgemeine-ports/$id', felder);

  /// Geht nur ohne Antraege; sonst legt man den Port still.
  Future<void> tkAllgPortLoeschen(int id) => api.delete('/api/isp/allgemeine-ports/$id');

  Future<TkGesehen> tkAllgGesehen(int antrag, {int? port}) async =>
      TkGesehen.aus(await api.objekt('/api/isp/allgemeine-ports/antraege/$antrag/gesehen${port == null ? '' : '?port_id=$port'}'));

  /// Reserviert die Adresse im Block der Wohnung (UniFi) und traegt die MAC in die Liste des Ports ein.
  Future<void> tkAllgFreigeben(int antrag, {required int port, required String ip, bool abweichungOk = false}) =>
      api.post('/api/isp/allgemeine-ports/antraege/$antrag/freigeben', {'port_id': port, 'ip': ip, 'abweichung_ok': abweichungOk});

  Future<void> tkAllgAblehnen(int antrag, String grund) => api.post('/api/isp/allgemeine-ports/antraege/$antrag/ablehnen', {'grund': grund});

  /// Loest die Reservierung; der Server verweigert es, solange eine Portweiterleitung oder ein IPv6-Praefix auf das Geraet zeigt.
  Future<void> tkAllgEntziehen(int antrag, String grund) => api.post('/api/isp/allgemeine-ports/antraege/$antrag/entziehen', {'grund': grund});
}
