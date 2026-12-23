// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht auf die Usernetz-Router (isp-admin.html, Reiter «Router-LXCs»): je offiziellem
// Client-VLAN ein Router (Router-CT auf Proxmox oder MikroTik RouterOS) als Gateway und DHCP der
// eigenen Netze, dazu das IPv6-Verzeichnis (nur lesen). Die Rechte prueft allein der Server.
import 'daten.dart';
import 'daten_technik_netze.dart' show tkRouterGeraet;

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];

/// Datum des Servers als «1.12.2026» (Ortszeit); unlesbar = leer.
String tkDatum(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  return d == null ? '' : '${d.day}.${d.month}.${d.year}';
}

/// PVE-Hosts zur Auswahl im Formular (wie im Web).
const tkPveHosts = ['pve1', 'pve2', 'pve3'];

/// Usernetz-Router mit dem Stand, den der Server gerade im Cluster bzw. am Geraet sieht.
class TkRouterEintrag {
  const TkRouterEintrag({
    required this.id,
    this.clientVlan,
    this.bezeichnung,
    this.art = 'lxc',
    this.lxc,
    this.routerosSwitch,
    this.pveHost,
    this.mgmtIp,
    this.upstreamGateway,
    this.aktiv = true,
    this.notizen,
    this.antraege = 0,
    this.liveNode,
    this.liveStatus,
    this.liveUsernetze,
    this.liveFehler,
  });
  final int id;
  final int? clientVlan;
  final String? bezeichnung;

  /// 'lxc' (Router-CT mit router-api) oder 'routeros' (MikroTik ueber REST).
  final String art;
  final int? lxc;
  final String? routerosSwitch;
  final String? pveHost;
  final String? mgmtIp;
  final String? upstreamGateway;
  final bool aktiv;
  final String? notizen;

  /// `assigned_count`: genehmigte und ausgerollte Netzwerk-Antraege auf diesem Router.
  final int antraege;
  final String? liveNode;

  /// 'running' | 'stopped' | 'missing' | 'unreachable' | null (Cluster nicht abfragbar)
  final String? liveStatus;

  /// RouterOS: Anzahl eingerichteter Usernetze.
  final int? liveUsernetze;
  final String? liveFehler;

  factory TkRouterEintrag.aus(Map<String, dynamic> j) => TkRouterEintrag(
        id: _z(j['id']) ?? 0,
        clientVlan: _z(j['client_vlan_id']),
        bezeichnung: _t(j['bezeichnung']),
        art: j['art'] == 'routeros' ? 'routeros' : 'lxc',
        lxc: _z(j['lxc_id']),
        routerosSwitch: _t(j['routeros_switch']),
        pveHost: _t(j['pve_host']),
        mgmtIp: _t(j['mgmt_ip']),
        upstreamGateway: _t(j['upstream_gateway']),
        aktiv: j['active'] == true,
        notizen: _t(j['notizen']),
        antraege: _z(j['assigned_count']) ?? 0,
        liveNode: _t(j['live_node']),
        liveStatus: _t(j['live_status']),
        liveUsernetze: j['live_usernetze'] is List ? (j['live_usernetze'] as List).length : null,
        liveFehler: _t(j['live_fehler']),
      );

  bool get routeros => art == 'routeros';
  String get geraet => tkRouterGeraet(art, lxc, routerosSwitch);

  /// Wie im Web: der CT laesst sich anlegen, solange er fehlt oder der Stand unbekannt ist.
  bool get anlegbar => !routeros && (liveStatus == 'missing' || liveStatus == null);

  /// Beschriftung des Zustands wie im Web; null = kein Schild.
  String? get zustandText => switch (liveStatus) {
        'running' => 'running',
        'stopped' => 'stopped',
        'missing' => 'fehlt',
        'unreachable' => 'nicht erreichbar',
        _ => null,
      };
}

/// Zeile des IPv6-Verzeichnisses (GET /api/isp/ipv6-praefixe).
class TkV6Praefix {
  const TkV6Praefix({required this.praefix, this.zweck = '', this.rk = false, this.router, this.usernetze = 0, this.bemerkung, this.erstellt = ''});
  final String praefix;
  final String zweck;

  /// Bereich der Kooperation («(RK)» hinter dem Zweck).
  final bool rk;

  /// Router bzw. bei Client-Routern Wohnung und Next Hop; null = «—».
  final String? router;
  final int usernetze;
  final String? bemerkung;

  /// «1.12.2026 · technik@…»
  final String erstellt;

  factory TkV6Praefix.aus(Map<String, dynamic> j) {
    final zweck = _t(j['zweck']) ?? '';
    String? router;
    if (j['router_lxc_id'] != null || _t(j['router_routeros_switch']) != null) {
      router = [tkRouterGeraet(_t(j['router_art']), j['router_lxc_id'], _t(j['router_routeros_switch'])), ?_t(j['router_bezeichnung'])].join(' · ');
    } else if (zweck == 'client-router') {
      router = [_t(j['wohnung_bezeichnung']) ?? 'Anschluss #${j['subscriber_id'] ?? '?'}', if (_t(j['next_hop']) != null) 'via ${_t(j['next_hop'])}'].join(' · ');
    }
    return TkV6Praefix(
      praefix: _t(j['praefix']) ?? '',
      zweck: zweck,
      rk: j['bereich'] == 'rk',
      router: router,
      usernetze: _z(j['usernetze']) ?? 0,
      bemerkung: _t(j['bemerkung']),
      erstellt: [if (j['erstellt_am'] != null) tkDatum(j['erstellt_am']), ?_t(j['erstellt_von'])].join(' · '),
    );
  }
}

/// Ergebnis von «Anlegen» (ein Router-CT) bzw. «Fehlende anlegen» (alle).
class TkBootstrap {
  const TkBootstrap({this.zeilen = const [], this.script});
  final List<({bool ok, String lxc, String? node, String? hostname, String? uebersprungen, String? fehler})> zeilen;

  /// Init-Script fuer das Innere der CTs: von Hand auf den PVE-Hosts auszufuehren (nichts Geheimes).
  final String? script;

  int get neu => zeilen.where((z) => z.ok && z.uebersprungen == null).length;
  int get vorhanden => zeilen.where((z) => z.uebersprungen != null).length;
  int get fehlgeschlagen => zeilen.where((z) => !z.ok).length;

  static ({bool ok, String lxc, String? node, String? hostname, String? uebersprungen, String? fehler}) _zeile(Map<String, dynamic> j, {Object? lxc}) =>
      (ok: j['ok'] == true, lxc: '${lxc ?? j['lxc_id'] ?? '?'}', node: _t(j['node']), hostname: _t(j['hostname']), uebersprungen: _t(j['skipped']), fehler: _t(j['error']));

  /// Antwort fuer einen einzelnen Router: `{ok, vmid, node, hostname, skipped?, init_script}`.
  factory TkBootstrap.einzeln(Map<String, dynamic> j) => TkBootstrap(zeilen: [_zeile({...j, 'ok': true}, lxc: j['vmid'])], script: _t(j['init_script']));

  /// Antwort fuer alle: `{results: [...], init_script}`.
  factory TkBootstrap.alle(Map<String, dynamic> j) => TkBootstrap(zeilen: [for (final r in _liste(j['results'])) _zeile(r)], script: _t(j['init_script']));
}

extension TechnikRouterApi on IspApi {
  /// [pveFehler]: der Cluster liess sich nicht abfragen – Ort und Zustand der CTs fehlen dann.
  Future<({List<TkRouterEintrag> liste, String? pveFehler})> tkRouterListe() async {
    final j = await api.objekt('/api/isp/client-vlan-routers');
    return (liste: [for (final r in _liste(j['client_vlan_routers'])) TkRouterEintrag.aus(r)], pveFehler: _t(j['pve_error']));
  }

  Future<List<TkV6Praefix>> tkV6Verzeichnis() async => [for (final p in _liste((await api.objekt('/api/isp/ipv6-praefixe'))['praefixe'])) TkV6Praefix.aus(p)];

  Future<void> tkRouterSpeichern(int? id, Map<String, dynamic> felder) =>
      id == null ? api.post('/api/isp/client-vlan-routers', felder) : api.put('/api/isp/client-vlan-routers/$id', felder);

  /// Loescht nur den Eintrag; den CT selbst fasst der Server nicht an.
  Future<void> tkRouterLoeschen(int id) => api.delete('/api/isp/client-vlan-routers/$id');

  /// Legt den Router-CT ueber die PVE-API an und startet ihn (dauert je CT etwa eine halbe bis ganze Minute).
  Future<TkBootstrap> tkRouterBootstrap(int id) async {
    final j = await api.post('/api/isp/client-vlan-routers/$id/bootstrap');
    return TkBootstrap.einzeln(j is Map<String, dynamic> ? j : const {});
  }

  /// Legt alle aktiven Router-CTs an, die im Cluster noch fehlen.
  Future<TkBootstrap> tkRouterBootstrapAlle() async {
    final j = await api.post('/api/isp/client-vlan-routers/bootstrap-all');
    return TkBootstrap.alle(j is Map<String, dynamic> ? j : const {});
  }
}
