// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

/// Datenklassen und API-Aufrufe fuer «Web-Routing» (Reverse-Proxy, Umleitungen, DNS-Pruefung)
/// und «Mail-Relays» (eigene Domain ueber den Mailfilter). Lesen tolerant: fehlende Felder
/// werden leer. Den geheimen DKIM-Schluessel, den die Liste der Relays mitliefern kann, liest
/// diese Datei bewusst nicht ein: Es werden nur die unten genannten Felder uebernommen.
String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

int? _zahl(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
List<String> _texte(Object? v) => [if (v is List) for (final x in v) ?_text(x)];
Map<String, dynamic>? _objekt(Object? v) => v is Map<String, dynamic> ? v : null;

// --- Regeln des Servers (ispHostGueltig, ispPfadGueltig, ispZielUrlGueltig, mailRelay…Gueltig) ---

final _hostRegel = RegExp(r'^(\*\.)?(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$');
final _pfadRegel = RegExp(r'^\/[A-Za-z0-9._~\-\/]*$');
final _v4Regel = RegExp(r'^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$');

/// Name im Internet, klein geschrieben; ein fuehrendes `*.` (alle Unternamen) ist erlaubt.
bool hostnameGueltig(String h) => _hostRegel.hasMatch(h);

/// Pfad einer Umleitung: beginnt mit `/`, nur Buchstaben, Ziffern und `. _ ~ - /`.
bool pfadGueltig(String p) => _pfadRegel.hasMatch(p);

/// Ziel einer Umleitung: eine http- oder https-Adresse.
bool zielUrlGueltig(String u) {
  final x = Uri.tryParse(u.trim());
  if (x == null || (x.scheme != 'http' && x.scheme != 'https')) return false;
  return x.host.isNotEmpty || x.path.replaceAll('/', '').isNotEmpty;
}

/// Name fuer Mail (Domain, SNI-Name): wie [hostnameGueltig], aber ohne `*.`.
bool mailNameGueltig(String h) => !h.startsWith('*.') && hostnameGueltig(h);

bool _ipGueltig(String s) {
  if (_v4Regel.hasMatch(s)) return true;
  if (!s.contains(':')) return false;
  final teile = s.split('%');
  if (teile.length > 2 || (teile.length == 2 && !RegExp(r'^[0-9a-zA-Z\-.:]+$').hasMatch(teile[1]))) return false;
  try {
    Uri.parseIPv6Address(teile[0]);
    return true;
  } on FormatException {
    return false;
  }
}

/// Ziel fuer Mail: ein Name (Gross-/Kleinschreibung egal) oder eine IP-Adresse.
bool mailZielGueltig(String h) => mailNameGueltig(h.toLowerCase()) || _ipGueltig(h);

bool portGueltig(int? p) => p != null && p > 0 && p < 65536;

/// Stand der Freigabe, gleich fuer Routen, Umleitungen und Relays
/// (`approval_status`: approved | pending_dns | pending_admin | rejected).
String freigabeText(String status, {bool mail = false}) => switch (status) {
      'approved' => 'aktiv',
      'pending_dns' => mail ? 'MX prüft' : 'DNS prüft',
      'pending_admin' => 'wartet auf die Technik',
      'rejected' => 'abgelehnt',
      _ => status.isEmpty ? 'unbekannt' : status,
    };

/// Was man im DNS eintragen muss (GET /api/isp/dns-info).
class DnsInfo {
  const DnsInfo({this.publicIpv4, this.publicIpv6, this.cnameTarget, this.pmgHostname, this.aufgeloest = const {}, this.ohneAaaa = const []});
  final String? publicIpv4;
  final String? publicIpv6;

  /// Der Name, auf den ein CNAME zeigen soll.
  final String? cnameTarget;

  /// Der Mailfilter: Ziel des MX-Eintrags.
  final String? pmgHostname;

  /// Name -> aktuell aufgeloeste Adressen.
  final Map<String, ({List<String> ipv4, List<String> ipv6})> aufgeloest;
  final List<String> ohneAaaa;

  factory DnsInfo.aus(Map<String, dynamic> j) => DnsInfo(
        publicIpv4: _text(j['public_ipv4']),
        publicIpv6: _text(j['public_ipv6']),
        cnameTarget: _text(j['cname_target']),
        pmgHostname: _text(j['pmg_hostname']),
        aufgeloest: {
          if (j['aufgeloest'] is Map)
            for (final e in (j['aufgeloest'] as Map).entries)
              if (e.value is Map) '${e.key}': (ipv4: _texte((e.value as Map)['ipv4']), ipv6: _texte((e.value as Map)['ipv6'])),
        },
        ohneAaaa: _texte(j['ohne_aaaa']),
      );

  /// Feste Adressen fuer den Fall, dass kein CNAME moeglich ist (wie im Web: die fest
  /// eingestellte, sonst die erste aufgeloeste des CNAME-Ziels).
  String? get a => publicIpv4 ?? aufgeloest[cnameTarget]?.ipv4.firstOrNull;
  String? get aaaa => publicIpv6 ?? aufgeloest[cnameTarget]?.ipv6.firstOrNull;

  /// MX-Ziel; der Server kennt immer eines, die Vorgabe ist dieselbe wie im Web.
  String get mx => pmgHostname ?? 'pmg.rosenweg4303.ch';
}

/// Eine eigene Reverse-Proxy-Route (GET /api/isp/reverse-proxy, Feld `routes`).
class WebRoute {
  const WebRoute({
    required this.id,
    required this.hostname,
    this.backendUrl = '',
    this.oeffentlich = false,
    this.anmeldung = false,
    this.ssl = false,
    this.aktiv = false,
    this.notizen,
    this.status = '',
    this.grund,
    this.dnsGeprueft = false,
    this.fremd = false,
  });
  final int id;
  final String hostname;
  final String backendUrl;

  /// `public`: aus dem Internet erreichbar (sonst nur intern ueber VPN).
  final bool oeffentlich;

  /// `auth_required`: Anmeldung mit dem Rosenweg-Konto verlangt.
  final bool anmeldung;
  final bool ssl;
  final bool aktiv;
  final String? notizen;
  final String status;

  /// `approval_reason`
  final String? grund;

  /// `dns_verified_at` gesetzt
  final bool dnsGeprueft;

  /// Oeffentliche Route von jemand anderem (gekuerzt geliefert) – die App zeigt sie nicht.
  final bool fremd;

  factory WebRoute.aus(Map<String, dynamic> j) => WebRoute(
        id: _zahl(j['id']) ?? 0,
        hostname: _text(j['hostname']) ?? '',
        backendUrl: _text(j['backend_url']) ?? '',
        oeffentlich: j['public'] == true,
        anmeldung: j['auth_required'] == true,
        ssl: j['ssl'] == true,
        aktiv: j['active'] == true,
        notizen: _text(j['notizen']),
        status: _text(j['approval_status']) ?? '',
        grund: _text(j['approval_reason']),
        dnsGeprueft: j['dns_verified_at'] != null,
        fremd: j['fremd'] == true,
      );

  String get statusText => freigabeText(status);

  /// Wie im Web: solange das DNS noch nie gestimmt hat.
  bool get dnsPruefbar => status == 'pending_dns' || (status == 'approved' && !dnsGeprueft);
}

/// Eine Umleitung (GET /api/isp/redirects).
class Umleitung {
  const Umleitung({
    required this.id,
    required this.host,
    this.pfad = '/',
    this.ziel = '',
    this.code = 301,
    this.pfadErhalten = false,
    this.aktiv = false,
    this.status = '',
    this.grund,
    this.notizen,
  });
  final int id;
  final String host;
  final String pfad;
  final String ziel;
  final int code;
  final bool pfadErhalten;
  final bool aktiv;
  final String status;
  final String? grund;
  final String? notizen;

  factory Umleitung.aus(Map<String, dynamic> j) => Umleitung(
        id: _zahl(j['id']) ?? 0,
        host: _text(j['source_host']) ?? '',
        pfad: _text(j['source_path']) ?? '/',
        ziel: _text(j['target_url']) ?? '',
        code: _zahl(j['http_code']) ?? 301,
        pfadErhalten: j['preserve_path'] == true,
        aktiv: j['active'] == true,
        status: _text(j['approval_status']) ?? '',
        grund: _text(j['approval_reason']),
        notizen: _text(j['notizen']),
      );

  String get statusText => freigabeText(status);

  /// "alt.beispiel.ch" oder "alt.beispiel.ch/alte-seite"
  String get quelle => '$host${pfad == '/' ? '' : pfad}';
  String get codeText => umleitungsCodes[code] ?? '$code';
}

/// Die Auswahl der HTTP-Codes einer Umleitung.
const umleitungsCodes = <int, String>{
  301: '301 dauerhaft',
  302: '302 vorübergehend',
  307: '307 vorübergehend (Methode bleibt)',
  308: '308 dauerhaft (Methode bleibt)',
};

/// Ergebnis von «DNS prüfen» (POST …/recheck-dns bei Routen und Umleitungen).
class DnsPruefung {
  const DnsPruefung({
    this.hostname = '',
    this.trifft = false,
    this.trifftUeber,
    this.apex = false,
    this.empfehlung,
    this.fehler,
    this.cname = const [],
    this.a = const [],
    this.aaaa = const [],
    this.cnameZiel,
    this.erwartetA = const [],
    this.erwartetAaaa = const [],
    this.eigeneZone,
    this.zonenEintraege = const [],
  });
  final String hostname;

  /// `matches`: der Name zeigt auf uns.
  final bool trifft;

  /// cname | cname_indirekt | a | aaaa | cloudflare
  final String? trifftUeber;

  /// Zonenwurzel (dort ist kein CNAME erlaubt).
  final bool apex;

  /// Fertiger Satz vom Server.
  final String? empfehlung;
  final String? fehler;

  /// Was im DNS steht.
  final List<String> cname;
  final List<String> a;
  final List<String> aaaa;

  /// Was wir erwarten.
  final String? cnameZiel;
  final List<String> erwartetA;
  final List<String> erwartetAaaa;

  /// Gesetzt, wenn der Name in einer Zone liegt, die Rosenweg selbst verwaltet.
  final String? eigeneZone;

  /// Eintraege in dieser Zone, als "CNAME ziel" (mit "(proxied)").
  final List<String> zonenEintraege;

  factory DnsPruefung.aus(Map<String, dynamic> j) {
    final ziel = _objekt(j['target']) ?? const <String, dynamic>{};
    return DnsPruefung(
      hostname: _text(j['hostname']) ?? '',
      trifft: j['matches'] == true,
      trifftUeber: _text(j['trifft_ueber']),
      apex: j['apex'] == true,
      empfehlung: _text(j['empfehlung']),
      fehler: _text(j['error']),
      cname: _texte(j['cname']),
      a: _texte(j['a']),
      aaaa: _texte(j['aaaa']),
      cnameZiel: _text(ziel['cname_target']),
      erwartetA: _texte(ziel['aufgeloest_ipv4']),
      erwartetAaaa: _texte(ziel['aufgeloest_ipv6']),
      eigeneZone: _text(j['eigene_zone']),
      zonenEintraege: [
        if (j['cf_records'] is List)
          for (final r in j['cf_records'] as List)
            if (r is Map) '${r['type'] ?? ''} ${r['content'] ?? ''}${r['proxied'] == true ? ' (proxied)' : ''}'.trim(),
      ],
    );
  }

  String get zustand => !trifft
      ? 'Zeigt noch nicht auf uns'
      : (trifftUeber == 'a' || trifftUeber == 'aaaa' ? 'Zeigt auf uns – über einen festen Eintrag' : 'Zeigt auf uns');

  /// Rosenweg kann den CNAME selbst setzen (wie im Web: nur in der eigenen Zone, nicht an der Wurzel).
  bool get einrichtbar => !trifft && eigeneZone != null && !apex;
}

/// Antwort von «DNS jetzt einrichten» (POST …/dns-einrichten).
class DnsEinrichtung {
  const DnsEinrichtung({this.ok = false, this.grund, this.pruefung});
  final bool ok;

  /// Was geschehen ist oder warum nicht (Satz vom Server).
  final String? grund;

  /// Die Pruefung gleich danach, falls der Server sie liefert.
  final DnsPruefung? pruefung;

  factory DnsEinrichtung.aus(Map<String, dynamic> j) => DnsEinrichtung(
        ok: j['ok'] == true,
        grund: _text(j['grund']) ?? _text(j['error']),
        pruefung: _objekt(j['check']) == null ? null : DnsPruefung.aus(_objekt(j['check'])!),
      );
}

/// Ein DNS-Eintrag, den der Versanddienst verlangt (Feld `smtp2go_dns_records`).
class SmarthostEintrag {
  const SmarthostEintrag({this.zweck = '', this.typ = '', this.name = '', this.wert = ''});
  final String zweck;
  final String typ;
  final String name;
  final String wert;

  factory SmarthostEintrag.aus(Map<String, dynamic> j) =>
      SmarthostEintrag(zweck: _text(j['purpose']) ?? '', typ: _text(j['type']) ?? '', name: _text(j['name']) ?? '', wert: _text(j['value']) ?? '');
}

/// Ein Mail-Relay (GET /api/isp/mail-relays): Mails fuer [domain] nimmt der Mailfilter an
/// und reicht sie an [zielHost] weiter.
class MailRelay {
  const MailRelay({
    required this.id,
    required this.domain,
    this.zielHost = '',
    this.zielPort = 25,
    this.zielMx = false,
    this.dkimSelector,
    this.status = '',
    this.grund,
    this.aktiv = false,
    this.notizen,
    this.smarthost = false,
    this.versendet,
    this.dkimGeprueft = false,
    this.rueckwegGeprueft = false,
    this.eintraege = const [],
  });
  final int id;
  final String domain;
  final String zielHost;
  final int zielPort;

  /// `target_use_mx`: der Mailfilter schlaegt den MX-Eintrag des Ziels nach.
  final bool zielMx;
  final String? dkimSelector;
  final String status;
  final String? grund;
  final bool aktiv;
  final String? notizen;

  /// `outbound_via_smarthost`: ausgehende Mails gehen ueber den Versanddienst.
  final bool smarthost;

  /// `outbound_this_month`
  final int? versendet;
  final bool dkimGeprueft;

  /// `smtp2go_rpath_verified` (Return-Path)
  final bool rueckwegGeprueft;
  final List<SmarthostEintrag> eintraege;

  factory MailRelay.aus(Map<String, dynamic> j) => MailRelay(
        id: _zahl(j['id']) ?? 0,
        domain: _text(j['domain']) ?? '',
        zielHost: _text(j['target_host']) ?? '',
        zielPort: _zahl(j['target_port']) ?? 25,
        zielMx: j['target_use_mx'] == true,
        dkimSelector: _text(j['dkim_selector']),
        status: _text(j['approval_status']) ?? '',
        grund: _text(j['approval_reason']),
        aktiv: j['active'] == true,
        notizen: _text(j['notizen']),
        smarthost: j['outbound_via_smarthost'] == true,
        versendet: _zahl(j['outbound_this_month']),
        dkimGeprueft: j['smtp2go_dkim_verified'] == true,
        rueckwegGeprueft: j['smtp2go_rpath_verified'] == true,
        eintraege: [
          if (j['smtp2go_dns_records'] is List)
            for (final r in j['smtp2go_dns_records'] as List)
              if (r is Map<String, dynamic>) SmarthostEintrag.aus(r),
        ],
      );

  String get statusText => freigabeText(status, mail: true);
  bool get smarthostFertig => dkimGeprueft && rueckwegGeprueft;
}

/// Ergebnis von «MX prüfen» (POST /api/isp/mail-relays/:id/recheck-dns).
class MxPruefung {
  const MxPruefung({this.trifft = false, this.erwartet = '', this.mx = const [], this.jetztAktiv = false});
  final bool trifft;
  final String erwartet;

  /// Gefundene MX-Eintraege, als "10 mx.beispiel.ch".
  final List<String> mx;

  /// Der Server hat das Relay mit dieser Pruefung eingeschaltet.
  final bool jetztAktiv;

  factory MxPruefung.aus(Map<String, dynamic> j) => MxPruefung(
        trifft: j['matches'] == true,
        erwartet: _text(j['erwartet']) ?? 'pmg.rosenweg4303.ch',
        mx: [
          if (j['mx'] is List)
            for (final m in j['mx'] as List)
              if (m is Map && _text(m['exchange']) != null) '${m['priority'] ?? ''} ${m['exchange']}'.trim(),
        ],
        jetztAktiv: _objekt(j['updated'])?['active'] == true,
      );

  String get meldung => trifft
      ? (jetztAktiv ? 'MX stimmt – das Relay ist jetzt aktiv.' : 'MX stimmt – wartet auf die Freigabe durch die Technik.')
      : 'MX zeigt noch nicht auf $erwartet.';
}

Map<String, dynamic> _alsObjekt(Object? j) {
  if (j is Map<String, dynamic>) return j;
  throw ApiFehler(200, 'Unerwartete Antwort vom Server.', j);
}

/// Web-Routing und Mail-Relays. Bearbeiten gibt es wie im Web nicht: anlegen, pruefen, loeschen.
extension WebApi on IspApi {
  /// Schlaegt nie fehl: Ohne Auskunft fehlt nur die Anleitung (wie im Web).
  Future<DnsInfo> dnsInfo() async {
    try {
      return DnsInfo.aus(await api.objekt('/api/isp/dns-info'));
    } catch (_) {
      return const DnsInfo();
    }
  }

  /// Eigene Routen und, wie im Web, fremde oeffentliche als Anzeige (gekuerzt, ohne Ziel: [WebRoute.fremd]).
  Future<List<WebRoute>> webRouten() async {
    final j = await api.objekt('/api/isp/reverse-proxy');
    return [
      for (final r in (j['routes'] as List? ?? const []))
        if (r is Map<String, dynamic>) WebRoute.aus(r),
    ];
  }

  /// Der Hostname geht klein geschrieben an den Server. Fuer Bewohner wird die Route nie sofort aktiv.
  /// [gruppe]: der Eintrag gehoert einer Gruppe statt der Person (nur eigene Gruppen, prueft der Server).
  Future<WebRoute> webRouteAnlegen(
          {required String hostname, required String backendUrl, bool oeffentlich = false, bool anmeldung = false, String? notizen, String? gruppe}) async =>
      WebRoute.aus(_alsObjekt(await api.post('/api/isp/reverse-proxy', {
        'hostname': hostname.trim().toLowerCase(),
        'backend_url': backendUrl.trim(),
        'public': oeffentlich,
        'auth_required': anmeldung,
        'notizen': _text(notizen),
        'owner_group': gruppe == null || gruppe.isEmpty ? null : gruppe.toLowerCase(),
      })));

  /// Gruppen, denen ein Betriebsname gehoeren kann (wie die Auswahl im Web).
  List<String> get webGruppen => [
        for (final g in gruppen?.call() ?? const <String>[])
          if (const {'technik', 'ausschuss', 'praesident', 'präsident'}.contains(g.toLowerCase())) g,
      ];

  Future<void> webRouteLoeschen(int id) => api.delete('/api/isp/reverse-proxy/$id');

  Future<DnsPruefung> webRouteDnsPruefen(int id) async => DnsPruefung.aus(_alsObjekt(await api.post('/api/isp/reverse-proxy/$id/recheck-dns')));

  /// Rosenweg setzt den CNAME selbst (nur in eigenen Zonen). Lehnt der Server mit einem
  /// Grund ab, kommt der als [DnsEinrichtung.grund] zurueck statt als Ausnahme.
  Future<DnsEinrichtung> webRouteDnsEinrichten(int id) async {
    try {
      return DnsEinrichtung.aus(_alsObjekt(await api.post('/api/isp/reverse-proxy/$id/dns-einrichten', <String, dynamic>{})));
    } on ApiFehler catch (e) {
      final grund = e.feld('grund');
      if (grund == null || grund.isEmpty) rethrow;
      return DnsEinrichtung(grund: grund);
    }
  }

  Future<List<Umleitung>> umleitungen() async {
    final j = await api.objekt('/api/isp/redirects');
    return [
      for (final r in (j['redirects'] as List? ?? const []))
        if (r is Map<String, dynamic>) Umleitung.aus(r),
    ];
  }

  /// Stimmt das DNS schon, ist die Umleitung sofort aktiv.
  Future<Umleitung> umleitungAnlegen({required String host, String pfad = '/', required String ziel, int code = 301, bool pfadErhalten = false, String? notizen}) async =>
      Umleitung.aus(_alsObjekt(await api.post('/api/isp/redirects', {
        'source_host': host.trim().toLowerCase(),
        'source_path': pfad.trim().isEmpty ? '/' : pfad.trim(),
        'target_url': ziel.trim(),
        'http_code': code,
        'preserve_path': pfadErhalten,
        'notizen': _text(notizen),
      })));

  Future<DnsPruefung> umleitungDnsPruefen(int id) async => DnsPruefung.aus(_alsObjekt(await api.post('/api/isp/redirects/$id/recheck-dns')));

  Future<void> umleitungLoeschen(int id) => api.delete('/api/isp/redirects/$id');

  Future<List<MailRelay>> mailRelays() async {
    final j = await api.objekt('/api/isp/mail-relays');
    return [
      for (final r in (j['mail_relays'] as List? ?? const []))
        if (r is Map<String, dynamic>) MailRelay.aus(r),
    ];
  }

  /// Dieselben Felder wie das Web. Fuer Bewohner wird das Relay nie sofort aktiv.
  Future<MailRelay> mailRelayAnlegen({
    required String domain,
    required String zielHost,
    int zielPort = 25,
    bool zielMx = false,
    String? dkimSelector,
    String? imapName,
    String? imapHost,
    int imapPort = 993,
    String? smtpsName,
    String? smtpsHost,
    int smtpsPort = 465,
    String? notizen,
  }) async =>
      MailRelay.aus(_alsObjekt(await api.post('/api/isp/mail-relays', {
        'domain': domain.trim().toLowerCase(),
        'target_host': zielHost.trim(),
        'target_port': zielPort,
        'target_use_mx': zielMx,
        'dkim_selector': _text(dkimSelector),
        'imap_sni_hostname': _text(imapName),
        'imap_host': _text(imapHost),
        'imap_port': imapPort,
        'smtps_sni_hostname': _text(smtpsName),
        'smtps_host': _text(smtpsHost),
        'smtps_port': smtpsPort,
        'notizen': _text(notizen),
      })));

  Future<MxPruefung> mailRelayMxPruefen(int id) async => MxPruefung.aus(_alsObjekt(await api.post('/api/isp/mail-relays/$id/recheck-dns')));

  /// Fragt den Versanddienst neu ab (nur bei Relays mit Smarthost); danach neu laden.
  Future<void> mailRelaySmarthostPruefen(int id) => api.post('/api/isp/mail-relays/$id/smarthost/recheck');

  Future<void> mailRelayLoeschen(int id) => api.delete('/api/isp/mail-relays/$id');
}
