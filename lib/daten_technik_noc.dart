// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: NOC-Lagebild (js/noc-cockpit.js – dasselbe Bild wie in isp-admin.html und auf dem
// Wandbildschirm). Die App ist angemeldet und nimmt die geschützten Endpunkte
// (/api/isp/noc/…, Technik oder Präsident), nie die öffentlichen mit Token.
// Teil 1: Kopf, Dienst-Lampen, Dienstwacht, Mail-Kacheln, UniFi.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

int _z(Object? w) => w is int ? w : (w is num ? w.round() : int.tryParse('${w ?? ''}') ?? 0);
num? _n(Object? w) => w is num ? w : num.tryParse('${w ?? ''}');
String _t(Object? w) => w?.toString().trim() ?? '';
List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Farbe einer Lampe im Lagebild.
enum NocLampe { gruen, gelb, rot, blau, grau }

/// Lampe aus «ok / Warnung / schlecht» (im Web: true, 'warn', false).
NocLampe nocLampe(bool? ok) => ok == null ? NocLampe.gelb : (ok ? NocLampe.gruen : NocLampe.rot);

/// Zahl mit Tausender-Trennung wie im Web (de-CH).
String nocZahl(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('’');
    b.write(s[i]);
  }
  return b.toString();
}

/// Durchsatz aus Bytes je Sekunde: «0 bps», «12.3 Mbps», «940 Mbps».
String nocRate(num? bytesProSek) {
  if (bytesProSek == null || bytesProSek < 1) return '0 bps';
  const u = ['', 'K', 'M', 'G', 'T'];
  var v = bytesProSek * 8.0;
  var i = 0;
  while (v >= 1000 && i < u.length - 1) {
    v /= 1000;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 ? 0 : (v >= 10 ? 1 : 2))} ${u[i]}bps';
}

/// Laufzeit aus Sekunden: «3d 04:12», «00:07»; 0 oder unbekannt «—».
String nocLaufzeit(num? s) {
  if (s == null || s <= 0) return '—';
  final sek = s.floor();
  final d = sek ~/ 86400, h = (sek % 86400) ~/ 3600, m = (sek % 3600) ~/ 60;
  return '${d > 0 ? '${d}d ' : ''}${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// Alter eines Befunds: «12 min», «5 h», «3 T».
String nocSeit(DateTime seit, DateTime jetzt) {
  final h = jetzt.difference(seit).inSeconds / 3600;
  if (h < 1) return '${(h * 60).round().clamp(1, 59)} min';
  return h < 48 ? '${h.round()} h' : '${(h / 24).round()} T';
}

/// Ein offener Befund der Dienstwacht.
typedef NocBefund = ({String host, String knoten, String unit, String zustand, DateTime? seit});

/// Befunde eines Hosts, der jüngste bestimmt die Reihenfolge.
typedef NocBefundGruppe = ({String host, String knoten, DateTime? seit, List<NocBefund> dienste});

/// Befunde nach Host gruppiert, jüngste zuerst (wie malWacht im Web).
List<NocBefundGruppe> nocWachtGruppen(List<NocBefund> liste) {
  final g = <String, List<NocBefund>>{};
  for (final b in liste) {
    g.putIfAbsent(b.host, () => []).add(b);
  }
  DateTime? juengste(List<NocBefund> l) => l.map((b) => b.seit).whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
  final r = [for (final e in g.entries) (host: e.key, knoten: e.value.first.knoten, seit: juengste(e.value), dienste: e.value)];
  r.sort((a, b) => (b.seit ?? DateTime(0)).compareTo(a.seit ?? DateTime(0)));
  return r;
}

/// Zustand eines Dienstes oder Containers (Wert von systemd bzw. Proxmox) als deutsches Wort;
/// Unbekanntes bleibt stehen, damit nichts verschwindet.
String nocDienstZustand(String roh) => switch (roh) {
      'failed' => 'ausgefallen',
      'inactive' => 'steht',
      'activating' => 'startet',
      'deactivating' => 'stoppt',
      'active' || 'running' => 'läuft',
      'stopped' => 'gestoppt',
      'unknown' => 'unbekannt',
      _ => roh,
    };

/// Stand einer Mail-Warteschlange (Relay bzw. PMG).
typedef NocWarteschlange = ({NocLampe lampe, String wert, String titel});

/// Antwort von GET /api/isp/noc/dashboard.
class NocDashboard {
  NocDashboard(Map<String, dynamic> j)
      : monat = _t(j['year_month']),
        _out = _objekt(j['outbound']),
        _relays = _objekt(j['relays']),
        _counts = _objekt(j['counts']),
        _pending = _objekt(j['pending']),
        _nc = _objekt(j['nextcloud']),
        _relayStatus = _liste(j['relay_status']),
        wacht = [
          for (final b in _liste(j['dienst_wacht']))
            (host: _t(b['host']), knoten: _t(b['knoten']), unit: _t(b['unit']), zustand: _t(b['zustand']), seit: DateTime.tryParse(_t(b['seit'])))
        ];

  final String monat;
  final Map<String, dynamic> _out, _relays, _counts, _pending, _nc;
  final List<Map<String, dynamic>> _relayStatus;
  final List<NocBefund> wacht;

  // Outbound (SMTP2GO-Kontingent)
  int get outTotal => _z(_out['monthly_total']);
  int get outLimit => _out['quota_limit'] == null ? 1000 : _z(_out['quota_limit']);
  num get outProzent => _n(_out['quota_pct']) ?? 0;
  String get outZustand => outProzent >= 100 ? 'ÜBER LIMIT' : (outProzent >= 80 ? 'KNAPP' : 'OK');
  NocLampe get outLampe => outProzent >= 100 ? NocLampe.rot : (outProzent >= 80 ? NocLampe.gelb : NocLampe.gruen);
  String get outQuelle {
    final z = _objekt(_out['zyklus']);
    String tag(Object? w) => _t(w).length >= 10 ? _t(w).substring(0, 10) : _t(w);
    return '${_out['quelle'] == 'smtp2go' ? 'laut SMTP2GO' : 'SMTP2GO nicht erreichbar — eigene Zählung'}'
        '${_out['zyklus'] is Map ? ' · Zyklus ${tag(z['von'])} bis ${tag(z['bis'])}' : ''}';
  }

  List<({String domain, int anzahl})> get topSender => [for (final t in _liste(_out['top_senders'])) (domain: _t(t['sender_domain']), anzahl: _z(t['count']))];

  int get relaysAktiv => _z(_relays['active_count']);
  int get relaysManaged => _z(_relays['managed_count']);
  int get relaysSmarthost => _z(_relays['smarthost_count']);

  int get anschluesse => _z(_counts['subscribers_active']);
  int get vpnAktiv => _z(_counts['vpn_active']);
  int get vpnVerbunden => _z(_counts['vpn_connected']);
  int get vpnPending => _z(_counts['vpn_pending']);
  int get befunde => _z(_counts['dienst_befunde']);

  int get pendingMailbox => _z(_pending['mailbox_requests']);
  int get pendingNetz => _z(_pending['vlan_requests']);

  bool get nextcloudOk => _nc['ok'] == true;
  String get nextcloudWert => nextcloudOk ? (_t(_nc['version']).isEmpty ? 'ok' : _t(_nc['version'])) : 'weg';
  String get nextcloudTitel =>
      nextcloudOk ? 'erreichbar, Version ${_t(_nc['version']).isEmpty ? '?' : _t(_nc['version'])}' : (_t(_nc['grund']).isEmpty ? 'nicht erreichbar' : _t(_nc['grund']));

  /// Warteschlange eines Mail-Hosts ('smtp-relay' bzw. 'pmg'); stumm = seit über 15 Minuten keine Meldung.
  NocWarteschlange warteschlange(String host) {
    final st = _relayStatus.where((r) => r['host'] == host).firstOrNull;
    if (st == null) return (lampe: NocLampe.rot, wert: '—', titel: 'keine Meldung');
    final alter = _n(st['alter_s']) ?? 0;
    final q = _z(st['queue_total']);
    final stumm = alter > 900;
    final deferred = _z(st['deferred']);
    final aeltester = _n(st['oldest_s']) ?? 0;
    return (
      lampe: stumm ? NocLampe.rot : (q > 0 ? NocLampe.gelb : NocLampe.gruen),
      wert: stumm ? 'stumm' : '$q',
      titel: '${deferred > 0 ? '$deferred aufgeschoben · ' : ''}Meldung vor ${(alter / 60).round()} min${aeltester > 0 ? ' · ältester ${(aeltester / 3600).round()} h' : ''}',
    );
  }
}

/// Ein Punkt in «Anschlüsse» oder «Subsystems»: Lampe, Text, Erklärung.
typedef NocPunkt = ({NocLampe lampe, String text, String titel});

/// Antwort von GET /api/isp/noc/unifi.
class NocUnifi {
  NocUnifi(Map<String, dynamic> j)
      : erreichbar = j['reachable'] == true,
        fehler = _t(j['error']),
        _dev = _objekt(j['devices']),
        _cli = _objekt(j['clients']),
        _wan = _objekt(j['wan']),
        _wlans = _objekt(j['wlans']),
        _health = _liste(j['health']),
        _aps = _liste(j['top_aps']),
        _anschluesse = _liste(j['anschluesse']),
        _router = _liste(j['routers']),
        _frontends = _liste(j['frontends']),
        _lxcs = _liste(j['lxcs']);

  final bool erreichbar;
  final String fehler;
  final Map<String, dynamic> _dev, _cli, _wan, _wlans;
  final List<Map<String, dynamic>> _health, _aps, _anschluesse, _router, _frontends, _lxcs;

  String get fehlerText => erreichbar ? '' : 'UDM nicht erreichbar${fehler.isEmpty ? '' : ' · $fehler'}';

  int get geraeteOnline => _z(_dev['online']);
  int get geraeteGesamt => _z(_dev['total']);
  String _art(String k) {
    final a = _objekt(_objekt(_dev['by_type'])[k]);
    return '${_z(a['online'])}/${_z(a['total'])}';
  }

  String get aps => _art('ap');
  String get switches => _art('switch');
  String get gateways => _art('gateway');

  int get clients => _z(_cli['total']);
  int get clientsWlan => _z(_cli['wireless']);
  int get clientsKabel => _z(_cli['wired']);
  int get clientsGast => _z(_cli['guest']);

  bool get wanUp => _wan['up'] == true;
  String get wanGateway => _t(_wan['gw_name']).isEmpty ? '—' : _t(_wan['gw_name']);
  String get wanIp => _t(_wan['ip']);
  String get wanLaufzeit => (_n(_wan['uptime_s']) ?? 0) > 0 ? 'läuft seit ${nocLaufzeit(_n(_wan['uptime_s']))}' : '—';
  Map<String, dynamic>? get _wanRoh => _health.where((h) => h['subsystem'] == 'wan').firstOrNull;

  /// Durchsatz in Bytes je Sekunde; null = UniFi meldet das WAN-Subsystem nicht.
  num? get wanRx => _wanRoh == null ? null : (_n(_wanRoh!['rx_bytes-r']) ?? 0);
  num? get wanTx => _wanRoh == null ? null : (_n(_wanRoh!['tx_bytes-r']) ?? 0);

  int get wlansAktiv => _z(_wlans['enabled']);
  int get wlansGesamt => _z(_wlans['total']);

  List<({String name, String modell, int clients})> get topAps => [for (final a in _aps) (name: _t(a['name']), modell: _t(a['model']), clients: _z(a['num_sta']))];

  /// Client-Anschlüsse mit Zustand; leer = die Liste fehlt (dann gilt die Zahl aus dem Dashboard).
  List<NocPunkt> get anschluesse => [
        for (final a in _anschluesse)
          (
            lampe: a['zustand'] == 'aktiv' ? NocLampe.gruen : (a['zustand'] == 'fehler' ? NocLampe.rot : NocLampe.gelb),
            text: _t(a['label']),
            titel: [
              _t(a['typ']),
              if (_t(a['vlan']).isNotEmpty) 'VLAN ${_t(a['vlan'])}',
              _t(a['reserviert_ip']),
              _t(a['switch']),
              if (_t(a['port']).isNotEmpty) 'Port ${_t(a['port'])}',
              _t(a['grund']),
            ].where((s) => s.isNotEmpty).join(' · '),
          )
      ];

  /// «3 von 4 aktiv · 1 fehlerhaft · 2 ohne MAC-Bindung»; leer ohne Liste.
  String get anschluesseText {
    if (_anschluesse.isEmpty) return '';
    final aktiv = _anschluesse.where((a) => a['zustand'] == 'aktiv').length;
    final kaputt = _anschluesse.where((a) => a['zustand'] == 'fehler').length;
    final ohneMac = _anschluesse.where((a) => a['mac_hinterlegt'] != true).length;
    return '$aktiv von ${_anschluesse.length} aktiv${kaputt > 0 ? ' · $kaputt fehlerhaft' : ''}${ohneMac > 0 ? ' · $ohneMac ohne MAC-Bindung' : ''}';
  }

  /// UniFi-Subsysteme, Router-LXCs, Frontends und LXCs in einer Reihe.
  List<NocPunkt> get subsysteme => [
        for (final s in _health) (lampe: s['status'] == 'ok' ? NocLampe.gruen : (s['status'] == 'warning' ? NocLampe.gelb : NocLampe.rot), text: _t(s['subsystem']), titel: ''),
        for (final r in _router) (lampe: nocLampe(r['ok'] == true), text: _t(r['label']), titel: 'CT ${_t(r['lxc_id'])} · VLAN ${_t(r['client_vlan'])}'),
        for (final f in _frontends) (lampe: nocLampe(f['ok'] == true), text: _t(f['label']), titel: 'Frontend-Container ${_t(f['svc'])}'),
        for (final l in _lxcs) (lampe: nocLampe(l['ok'] == true), text: _t(l['label']), titel: 'LXC ${_t(l['vmid'])} · ${nocDienstZustand(_t(l['status']))}'),
      ];
}

/// Antwort von GET /api/isp/noc/wetter als Dienst-Lampe.
typedef NocWetter = ({NocLampe lampe, String wert, String titel});

extension TechnikNocApi on IspApi {
  Future<NocDashboard> tkNocDashboard() async => NocDashboard(await api.objekt('/api/isp/noc/dashboard'));

  Future<NocUnifi> tkNocUnifi() async => NocUnifi(await api.objekt('/api/isp/noc/unifi'));

  /// Wetterstation; ein Fehler ist selbst eine rote Lampe (wie im Web), kein Abbruch.
  Future<NocWetter> tkNocWetter() async {
    try {
      final w = await api.objekt('/api/isp/noc/wetter');
      final a = _t(w['ampel']), text = _t(w['text']);
      return (lampe: a == 'gruen' ? NocLampe.gruen : (a == 'gelb' ? NocLampe.gelb : NocLampe.rot), wert: a == 'gruen' ? 'ok' : text, titel: text);
    } on Object catch (e) {
      return (lampe: NocLampe.rot, wert: 'weg', titel: 'Wetterstation: ${fehlerText(e)}');
    }
  }
}
