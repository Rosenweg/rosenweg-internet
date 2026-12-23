// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht (wie isp-admin.html), Teil 8c: IPv6-/60 fuer Client-Router aller Anschluesse.
// Nur fuer Technik und Praesident; ob jemand darf, entscheidet allein der Server.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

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

/// Vorschlag des Servers fuer den Next Hop (globale WAN-Adresse des Routers), aus der Sicht von UniFi.
class TkV6Vorschlag {
  const TkV6Vorschlag({this.nextHop, this.quelle, this.hinweis, this.gesehen = const [], this.hausnetz});
  final String? nextHop;

  /// 'gesehen-eui64' | 'gesehen' | 'gesehen-mehrdeutig' | 'berechnet-eui64' | null (kein Vorschlag)
  final String? quelle;
  final String? hinweis;

  /// Adressen, die UniFi von diesem Geraet gesehen hat.
  final List<String> gesehen;

  /// /64 des Hauses.
  final String? hausnetz;

  factory TkV6Vorschlag.aus(Object? v) {
    final j = v is Map<String, dynamic> ? v : const <String, dynamic>{};
    return TkV6Vorschlag(
      nextHop: _t(j['nexthop']),
      quelle: _t(j['quelle']),
      hinweis: _t(j['hinweis']),
      gesehen: [for (final x in (j['gesehen'] as List? ?? const [])) if (_t(x) != null) _t(x)!],
      hausnetz: _t(j['hausnetz64']),
    );
  }

  /// Wie verlaesslich der Vorschlag ist, in den Worten des Webs.
  String get quelleText => switch (quelle) {
        'gesehen-eui64' => 'von UniFi gesehen (EUI-64)',
        'gesehen' => 'von UniFi gesehen, nicht EUI-64',
        'gesehen-mehrdeutig' => 'mehrdeutig — mehrere Adressen gesehen',
        'berechnet-eui64' => '⚠ NICHT gesehen — aus MAC berechnet (EUI-64)',
        _ => '⚠ kein Vorschlag',
      };

  StatusArt get quelleArt => switch (quelle) {
        'gesehen-eui64' => StatusArt.gut,
        'gesehen' => StatusArt.warn,
        _ => StatusArt.schlecht,
      };

  /// «von UniFi gesehen (EUI-64) — Hinweis»
  String get zeile => hinweis == null ? quelleText : '$quelleText — $hinweis';
}

/// Antrag auf ein IPv6-/60 fuer einen Client-Router, wie ihn die Technik sieht (GET /api/isp/ipv6-client).
class TkV6Antrag {
  const TkV6Antrag({
    required this.id,
    required this.status,
    required this.mac,
    this.anschluss,
    this.bezeichnung,
    this.ip,
    this.wohnung,
    this.haus,
    this.anschlussStatus,
    this.praefix,
    this.nextHop,
    this.erstelltVon,
    this.erstellt,
    this.bearbeitetVon,
    this.bearbeitetAm,
    this.grund,
    this.vorschlag,
    this.naechstesPraefix,
  });
  final int id;

  /// 'beantragt' | 'aktiv' | 'abgelehnt' | 'entzogen'
  final String status;
  final String mac;
  final int? anschluss;
  final String? bezeichnung;

  /// Reservierte Adresse des Geraets; null: die Reservierung gibt es nicht mehr.
  final String? ip;
  final String? wohnung;
  final String? haus;
  final String? anschlussStatus;

  /// Das vergebene /60 – bleibt nach dem Entziehen zur Nachvollziehbarkeit stehen.
  final String? praefix;
  final String? nextHop;
  final String? erstelltVon;
  final String? erstellt;
  final String? bearbeitetVon;
  final String? bearbeitetAm;
  final String? grund;

  /// Nur bei offenen: Vorschlag fuer den Next Hop und das /60, das beim Bestaetigen vergeben wuerde.
  final TkV6Vorschlag? vorschlag;
  final String? naechstesPraefix;

  factory TkV6Antrag.aus(Map<String, dynamic> j) => TkV6Antrag(
        id: _z(j['id']) ?? 0,
        status: _t(j['status']) ?? 'beantragt',
        mac: (_t(j['geraet_mac']) ?? '').toLowerCase(),
        anschluss: _z(j['subscriber_id']),
        bezeichnung: _t(j['geraet_bezeichnung']),
        ip: _t(j['geraet_ip']),
        wohnung: _t(j['wohnung_bezeichnung']),
        haus: _t(j['haus']),
        anschlussStatus: _t(j['anschluss_status']),
        praefix: _t(j['praefix_historie']) ?? _t(j['praefix']),
        nextHop: _t(j['next_hop']),
        erstelltVon: _t(j['erstellt_von']),
        erstellt: _t(j['created_at']),
        bearbeitetVon: _t(j['bearbeitet_von']),
        bearbeitetAm: _t(j['bearbeitet_am']),
        grund: _t(j['ablehnung_grund']),
        vorschlag: j['status'] == 'beantragt' ? TkV6Vorschlag.aus(j['vorschlag']) : null,
        naechstesPraefix: _t(j['naechstes_praefix']),
      );

  String get titel => bezeichnung ?? mac;
  bool get offen => status == 'beantragt';
  bool get aktiv => status == 'aktiv';

  StatusArt get statusArt => switch (status) {
        'beantragt' => StatusArt.warn,
        'aktiv' => StatusArt.gut,
        'abgelehnt' => StatusArt.schlecht,
        _ => StatusArt.grau,
      };

  /// «Anschluss #1 · RW9-3.OG · Haus 9 · Anschluss geplant»
  String get ortText => [
        'Anschluss #${anschluss ?? '?'}',
        ?wohnung,
        if (haus != null) 'Haus $haus',
        if (anschlussStatus != null && anschlussStatus != 'aktiv') 'Anschluss $anschlussStatus',
      ].join(' · ');

  /// «100.64.99.50 · 94:2a:6f:1c:3b:af»
  String get geraetText => '${ip ?? 'keine Reservierung mehr!'} · $mac';
}

class TkV6Daten {
  const TkV6Daten({this.antraege = const [], this.offen = 0});
  final List<TkV6Antrag> antraege;

  /// Zahl der beantragten (Zaehler am Reiter).
  final int offen;

  factory TkV6Daten.aus(Map<String, dynamic> j) =>
      TkV6Daten(antraege: [for (final a in _objekte(j['antraege'])) TkV6Antrag.aus(a)], offen: _z(j['offen']) ?? 0);
}

/// Geraet eines Anschlusses, das ein /60 bekommen kann (Reservierung oder Router am Anschluss).
class TkV6Geraet {
  const TkV6Geraet({required this.mac, required this.ip, this.bezeichnung, required this.vorschlag});
  final String mac;
  final String ip;
  final String? bezeichnung;
  final TkV6Vorschlag vorschlag;

  String get titel => '${bezeichnung ?? mac} · $ip · $mac';
}

/// Auswahl fuer «Direkt anlegen» (GET /api/isp/ipv6-client/geraete/:anschluss).
class TkV6Geraete {
  const TkV6Geraete({this.geraete = const [], this.naechstesPraefix});
  final List<TkV6Geraet> geraete;
  final String? naechstesPraefix;

  factory TkV6Geraete.aus(Map<String, dynamic> j) => TkV6Geraete(
        naechstesPraefix: _t(j['naechstes_praefix']),
        geraete: [
          for (final g in _objekte(j['geraete']))
            if (_t(g['mac']) != null) TkV6Geraet(mac: _t(g['mac'])!.toLowerCase(), ip: _t(g['ip']) ?? '', bezeichnung: _t(g['bezeichnung']), vorschlag: TkV6Vorschlag.aus(g['vorschlag'])),
        ],
      );
}

/// Was der Server nach dem Vergeben meldet.
class TkV6Vergabe {
  const TkV6Vergabe({this.praefix, this.nextHop, this.udm});
  final String? praefix;
  final String? nextHop;

  /// Was auf der UDM mit der Route geschah: 'anlegen' | 'aendern' | 'keine'.
  final String? udm;

  factory TkV6Vergabe.aus(Object? v) {
    final j = v is Map<String, dynamic> ? v : const <String, dynamic>{};
    final r = j['udm_route'];
    return TkV6Vergabe(praefix: _t(j['praefix']), nextHop: _t(j['next_hop']), udm: r is Map ? _t(r['aktion']) : null);
  }

  /// «Vergeben: 2a02:…/60 via 2a02:… (UDM: anlegen)»
  String get text => 'Vergeben: ${praefix ?? '?'} via ${nextHop ?? '?'} (UDM: ${udm ?? '?'})';
}

extension TechnikV6Api on IspApi {
  Future<TkV6Daten> tkV6Antraege() async => TkV6Daten.aus(await api.objekt('/api/isp/ipv6-client'));

  /// Bestaetigen: vergibt das naechste freie /60 im Block des Hauses und legt die Route auf der UDM an.
  Future<TkV6Vergabe> tkV6Bestaetigen(int id, String nextHop) async => TkV6Vergabe.aus(await api.post('/api/isp/ipv6-client/$id/bestaetigen', {'next_hop': nextHop}));

  Future<TkV6Geraete> tkV6Geraete(int anschluss) async => TkV6Geraete.aus(await api.objekt('/api/isp/ipv6-client/geraete/$anschluss'));

  /// Direkt anlegen (gleich bestaetigt), ohne Antrag des Bewohners.
  Future<TkV6Vergabe> tkV6Anlegen({required int anschluss, required String mac, required String nextHop}) async =>
      TkV6Vergabe.aus(await api.post('/api/isp/ipv6-client', {'subscriber_id': anschluss, 'mac': mac, 'next_hop': nextHop}));

  /// Next Hop eines aktiven Praefixes aendern: die Route auf der UDM zeigt sofort auf die neue Adresse.
  Future<void> tkV6NextHop(int id, String nextHop) => api.post('/api/isp/ipv6-client/$id/next-hop', {'next_hop': nextHop});

  Future<void> tkV6Ablehnen(int id, String grund) => api.post('/api/isp/ipv6-client/$id/ablehnen', {'grund': grund});

  /// Entziehen: loescht die Route auf der UDM und gibt das /60 frei.
  Future<void> tkV6Entziehen(int id) => api.post('/api/isp/ipv6-client/$id/entziehen');
}
