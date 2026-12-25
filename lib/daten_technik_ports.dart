// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht (wie isp-admin.html), Teil 8c: Portweiterleitungen aller Anschluesse und
// eigenen Netze. Nur fuer Technik und Praesident; ob jemand darf, entscheidet allein der Server.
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

/// «23.12.2026 19:05» in der Zeit des Geraets; leer, wenn der Server nichts Lesbares schickt.
String tkZeit(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  String z(int n) => n.toString().padLeft(2, '0');
  return '${z(d.day)}.${z(d.month)}.${d.year} ${z(d.hour)}:${z(d.minute)}';
}

/// Haus in der Auswahl der Quell-Haeuser: 0 ist die Kooperation.
String tkHausName(int haus) => haus == 0 ? 'Kooperation (RK)' : 'Haus $haus';

/// Fehlertext einer Technik-Aktion: der Satz des Servers, sonst seine Liste `fehler` (Abgleich).
String tkFehlerText(Object e) {
  final j = e is ApiFehler ? e.json : null;
  if (j is Map && j['error'] is! String && j['fehler'] is List && (j['fehler'] as List).isNotEmpty) return (j['fehler'] as List).join('\n');
  return fehlerText(e);
}

/// Portweiterleitung, wie sie die Technik sieht (GET /api/isp/portfreigaben).
class TkPortfreigabe {
  const TkPortfreigabe({
    required this.basis,
    this.erstelltVon,
    this.erstellt,
    this.anschluss,
    this.antrag,
    this.wohnung,
    this.usernetzName,
    this.haus,
    this.quellHaeuser = const [],
    this.ausgang,
    this.bewilligtVon,
    this.bewilligtAm,
  });

  /// Was auch der Bewohner sieht (Ziel, Umfang, Status, Wege, Hinweise).
  final Portfreigabe basis;
  final String? erstelltVon;

  /// Zeitpunkt des Antrags (`created_at`, ISO).
  final String? erstellt;
  final int? anschluss;

  /// Netzwerk-Antrag des eigenen Netzes, in dem das Ziel steht.
  final int? antrag;
  final String? wohnung;
  final String? usernetzName;
  final String? haus;
  final List<int> quellHaeuser;

  /// Oeffentliche Adresse, ueber die ein eigenes Netz erreichbar ist.
  final String? ausgang;
  final String? bewilligtVon;
  final String? bewilligtAm;

  factory TkPortfreigabe.aus(Map<String, dynamic> j) => TkPortfreigabe(
        basis: Portfreigabe.aus(j),
        erstelltVon: _t(j['erstellt_von']),
        erstellt: _t(j['created_at']),
        anschluss: _z(j['subscriber_id']),
        antrag: _z(j['vlan_request_id']),
        wohnung: _t(j['wohnung_bezeichnung']),
        usernetzName: _t(j['usernetz_name']),
        haus: _t(j['haus']),
        quellHaeuser: [for (final h in (j['quell_haeuser'] as List? ?? const [])) if (_z(h) != null) _z(h)!],
        ausgang: _t(j['ausgang']),
        bewilligtVon: _t(j['bewilligt_von']),
        bewilligtAm: _t(j['bewilligt_am']),
      );

  int get id => basis.id;
  String get status => basis.status;

  /// Bewilligen (oder nach einem Fehler erneut einrichten) und ablehnen gehen nur in diesen Zustaenden.
  bool get offen => status == 'beantragt' || status == 'fehler';

  StatusArt get statusArt => switch (status) {
        'beantragt' => StatusArt.warn,
        'aktiv' => StatusArt.gut,
        _ => StatusArt.schlecht,
      };

  /// «Usernetz büro (Antrag #12) · RW9-3.OG · Haus 9» bzw. «Anschluss #1 · …»
  String get zielText => [
        basis.usernetz ? '${Wort.eigenesNetz} ${usernetzName ?? ''} (Antrag #${antrag ?? '?'})' : 'Anschluss #${anschluss ?? '?'}',
        ?wohnung,
        'Haus ${haus ?? '?'}',
      ].join(' · ');

  /// «› 100.64.99.31:631 TCP · [2a02:…]»
  String get wegText => '› ${basis.zielIp}:${basis.zielPort ?? '?'} ${basis.protokollText}${basis.zielIp6 != null ? ' · [${basis.zielIp6}]' : ''}';

  /// «nur im Rosenweg-Netz · aus Häuser 9, 13 · öffentlicher Port 40001 · über 203.0.113.7»
  String get umfangText => [
        basis.umfangText,
        'aus ${basis.quellText ?? 'alle Häuser'}',
        if (basis.oeffentlicherPort != null) 'öffentlicher Port ${basis.oeffentlicherPort}',
        if (ausgang != null) 'über $ausgang',
      ].join(' · ');
}

class TkPortDaten {
  const TkPortDaten({this.liste = const [], this.offen = 0, this.haeuser = const []});
  final List<TkPortfreigabe> liste;

  /// Zahl der beantragten (Zaehler am Reiter).
  final int offen;

  /// Haeuser, die als Quelle waehlbar sind (0 = Kooperation).
  final List<int> haeuser;

  factory TkPortDaten.aus(Map<String, dynamic> j) => TkPortDaten(
        liste: [for (final f in _objekte(j['portfreigaben'])) TkPortfreigabe.aus(f)],
        offen: _z(j['offen']) ?? 0,
        haeuser: [for (final h in (j['haeuser'] as List? ?? const [])) if (_z(h) != null) _z(h)!],
      );
}

/// Ziel fuer «Direkt anlegen»: ein Anschluss ('s:1') oder ein eingerichtetes eigenes Netz ('v:12').
class TkPortZiel {
  const TkPortZiel({required this.wert, required this.titel});
  final String wert;
  final String titel;
}

extension TechnikPortApi on IspApi {
  Future<TkPortDaten> tkPortfreigaben() async => TkPortDaten.aus(await api.objekt('/api/isp/portfreigaben'));

  /// Bewilligen und einrichten; die Technik kann die Quell-Haeuser des Bewohners anpassen.
  Future<void> tkPfBewilligen(int id, List<int> quellHaeuser) => api.post('/api/isp/portfreigaben/$id/bewilligen', {'quell_haeuser': quellHaeuser});

  Future<void> tkPfAblehnen(int id, String grund) => api.post('/api/isp/portfreigaben/$id/ablehnen', {'grund': grund});

  /// Eine aktive wird sofort geschlossen.
  Future<void> tkPfLoeschen(int id) => api.delete('/api/isp/portfreigaben/$id');

  /// Firewall (UDM) und Router der eigenen Netze auf den Stand der Liste bringen.
  Future<void> tkPfAbgleich() => api.post('/api/isp/portfreigaben/abgleich');

  /// Direkt anlegen (gleich bewilligt und eingerichtet). Felder wie im Web.
  Future<void> tkPfAnlegen(Map<String, dynamic> felder) => api.post('/api/isp/portfreigaben', felder);

  /// Auswahl fuer «Direkt anlegen»: alle Anschluesse und die eingerichteten eigenen Netze.
  Future<List<TkPortZiel>> tkPortZiele() async {
    final s = _objekte((await api.objekt('/api/isp/subscribers'))['subscribers']);
    final v = _objekte((await api.objekt('/api/isp/vlan-requests'))['vlan_requests']);
    return [
      for (final x in s) TkPortZiel(wert: 's:${x['id']}', titel: 'Anschluss #${x['id']} ${_t(x['wohnung_bezeichnung']) ?? ''}'.trim()),
      for (final x in v)
        if (x['kind'] == 'subnet' && x['status'] == 'deployed')
          TkPortZiel(wert: 'v:${x['id']}', titel: '${Wort.eigenesNetz} #${x['id']} ${_t(x['gewuenschter_name']) ?? ''} ${_t(x['subnet_v4']) ?? ''}'.trim()),
    ];
  }
}
