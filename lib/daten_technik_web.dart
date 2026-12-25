// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht auf das Routing am Edge (isp-admin.html, Reiter «Routing»): Reverse-Proxy-Routen
// und Umleitungen ALLER – genehmigen, bearbeiten, loeschen, direkt anlegen. Die Rechte prueft
// allein der Server; er liefert die ganze Liste nur Technik/Praesident (`is_admin`).
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];

/// Stand der Freigabe, wie ihn das Web nennt; null = freigegeben (kein Schild).
String? tkFreigabeText(String? status) => switch (status) {
      null || '' || 'approved' => null,
      'pending_admin' => 'wartet auf die Technik',
      'pending_dns' => 'DNS wird geprüft',
      final s => s,
    };

/// Auswahl im Formular der Route (Wert › Beschriftung), wie im Web.
const tkRouteProtokolle = <String, String>{
  'http': 'HTTP (Layer 7, TLS-Termination am Edge)',
  'tcp_sni': 'TCP SNI-Passthrough (Mail/IMAPS)',
  'tcp_raw': 'Raw TCP (SMTP :25)',
};
const tkRouteEntryPoints = <String, String>{
  '': '(default)',
  'websecure': 'websecure :443',
  'smtps': 'smtps :465',
  'imaps': 'imaps :993',
  'submission': 'submission :587',
  'smtp': 'smtp :25',
};
const tkRouteResolver = <String, String>{'cf': 'cf (Cloudflare DNS-01)', '': '(keiner, Zertifikat von Hand)'};
const tkUmleitungCodes = <int, String>{301: 'dauerhaft (301)', 302: 'vorübergehend (302)', 307: 'vorübergehend (307)', 308: 'dauerhaft (308)'};

/// Reverse-Proxy-Route, wie sie die Technik sieht (GET /api/isp/reverse-proxy, Feld `routes`).
class TkRoute {
  const TkRoute({
    required this.id,
    required this.hostname,
    this.backendUrl = '',
    this.protokoll = 'http',
    this.entryPoint,
    this.ssl = true,
    this.anmeldung = false,
    this.aktiv = true,
    this.hostErhalten = true,
    this.resolver = 'cf',
    this.timeout = 0,
    this.stripPrefix,
    this.rate,
    this.notizen,
    this.besitzer,
    this.wohnung,
    this.status,
    this.grund,
    this.erstellt,
  });
  final int id;
  final String hostname;
  final String backendUrl;

  /// 'http' | 'tcp_sni' | 'tcp_raw'
  final String protokoll;
  final String? entryPoint;
  final bool ssl;

  /// `auth_required`: Anmeldung mit dem Rosenweg-Konto am Edge (nur HTTP).
  final bool anmeldung;
  final bool aktiv;

  /// `preserve_host`
  final bool hostErhalten;

  /// `cert_resolver`; leer = von Hand hinterlegtes Zertifikat.
  final String resolver;

  /// `read_timeout_s`; 0 = Stream.
  final int timeout;
  final String? stripPrefix;

  /// `rate_limit_per_min`
  final int? rate;
  final String? notizen;
  final String? besitzer;
  final String? wohnung;

  /// `approval_status`
  final String? status;
  final String? grund;

  /// Zeitpunkt, zu dem die Webadresse erfasst wurde (`created_at`, ISO).
  final String? erstellt;

  factory TkRoute.aus(Map<String, dynamic> j) => TkRoute(
        id: _z(j['id']) ?? 0,
        hostname: _t(j['hostname']) ?? '',
        backendUrl: _t(j['backend_url']) ?? '',
        protokoll: _t(j['protocol']) ?? 'http',
        entryPoint: _t(j['entry_point']),
        ssl: j['ssl'] != false,
        anmeldung: j['auth_required'] == true,
        aktiv: j['active'] != false,
        hostErhalten: j['preserve_host'] != false,
        // null = Vorgabe des Servers (cf); leerer Text gibt es in der Datenbank nicht
        resolver: j.containsKey('cert_resolver') && j['cert_resolver'] == null ? '' : (_t(j['cert_resolver']) ?? 'cf'),
        timeout: _z(j['read_timeout_s']) ?? 0,
        stripPrefix: _t(j['strip_prefix']),
        rate: _z(j['rate_limit_per_min']),
        notizen: _t(j['notizen']),
        besitzer: _t(j['owner_email']),
        wohnung: _t(j['wohnung_bezeichnung']),
        status: _t(j['approval_status']),
        grund: _t(j['approval_reason']),
        erstellt: _t(j['created_at']),
      );

  bool get wartet => tkFreigabeText(status) != null;
  String get protokollKurz => switch (protokoll) { 'tcp_sni' => 'TCP-SNI', 'tcp_raw' => 'TCP', _ => 'HTTP' };
}

/// Umleitung, wie sie die Technik sieht (GET /api/isp/redirects).
class TkUmleitung {
  const TkUmleitung({
    required this.id,
    required this.host,
    this.pfad = '/',
    this.ziel = '',
    this.code = 301,
    this.pfadErhalten = false,
    this.aktiv = true,
    this.status,
    this.grund,
    this.besitzer,
    this.wohnung,
    this.erstellt,
  });
  final int id;
  final String host;
  final String pfad;
  final String ziel;
  final int code;
  final bool pfadErhalten;
  final bool aktiv;
  final String? status;
  final String? grund;
  final String? besitzer;
  final String? wohnung;

  /// Zeitpunkt, zu dem die Weiterleitung erfasst wurde (`created_at`, ISO).
  final String? erstellt;

  factory TkUmleitung.aus(Map<String, dynamic> j) => TkUmleitung(
        id: _z(j['id']) ?? 0,
        host: _t(j['source_host']) ?? '',
        pfad: _t(j['source_path']) ?? '/',
        ziel: _t(j['target_url']) ?? '',
        code: _z(j['http_code']) ?? 301,
        pfadErhalten: j['preserve_path'] == true,
        aktiv: j['active'] != false,
        status: _t(j['approval_status']),
        grund: _t(j['approval_reason']),
        besitzer: _t(j['owner_email']),
        wohnung: _t(j['wohnung_bezeichnung']),
        erstellt: _t(j['created_at']),
      );

  bool get wartet => tkFreigabeText(status) != null;
  String get quelle => '$host${pfad == '/' ? '' : pfad}';
}

extension TechnikWebApi on IspApi {
  /// Alle Routen und Umleitungen. Der Server gibt Bewohnern auf denselben Pfaden nur die eigenen
  /// (`is_admin: false`, kein 403) – das gehoert nicht in die Technik-Sicht und wird als fehlende
  /// Berechtigung gezeigt.
  Future<({List<TkRoute> routen, List<TkUmleitung> umleitungen})> tkWeb() async {
    final r = await Future.wait([api.objekt('/api/isp/reverse-proxy'), api.objekt('/api/isp/redirects')]);
    if (r[0]['is_admin'] != true || r[1]['is_admin'] != true) throw KeineBerechtigung('Nur Technik/Präsident');
    return (routen: [for (final x in _liste(r[0]['routes'])) TkRoute.aus(x)], umleitungen: [for (final x in _liste(r[1]['redirects'])) TkUmleitung.aus(x)]);
  }

  /// Route anlegen ([id] null: als Technik sofort freigegeben und aktiv) oder aendern.
  Future<void> tkRouteSpeichern(int? id, Map<String, dynamic> felder) =>
      id == null ? api.post('/api/isp/reverse-proxy', felder) : api.put('/api/isp/reverse-proxy/$id', felder);

  /// Freigeben und aktiv schalten: Traefik nimmt die Route danach auf.
  Future<void> tkRouteGenehmigen(int id) => api.put('/api/isp/reverse-proxy/$id', {'approval_status': 'approved', 'active': true});
  Future<void> tkRouteLoeschen(int id) => api.delete('/api/isp/reverse-proxy/$id');

  /// Umleitung anlegen; auch fuer die Technik entscheidet die DNS-Pruefung des Servers ueber den Start.
  Future<void> tkUmleitungAnlegen(Map<String, dynamic> felder) => api.post('/api/isp/redirects', felder);

  /// Freigeben und aktiv schalten. Liefert den Stand, den der Server danach nennt – hat er die
  /// Freigabe nicht uebernommen, ist das nicht 'approved' (das Web meldet es dann ebenfalls).
  Future<String?> tkUmleitungGenehmigen(int id) async {
    final j = await api.put('/api/isp/redirects/$id', {'approval_status': 'approved', 'active': true});
    return j is Map ? _t(j['approval_status']) : null;
  }

  Future<void> tkUmleitungLoeschen(int id) => api.delete('/api/isp/redirects/$id');
}
