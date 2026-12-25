// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: Verbindungsnachweis (verbindungen.html, /api/connections), DMARC-Berichte (dmarc.html,
// /api/dmarc/reports) und Netzwerk-Übersicht (netzwerk.html, /api/connections/stats). Der Server
// verlangt für alle drei Admin-Rechte (403 «Admin-Rechte erforderlich») – wie im Web.
import 'daten.dart';

int _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}') ?? 0);
String _t(Object? w) => w?.toString().trim() ?? '';
List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Ein Netz der letzten 24 Stunden: Anzahl Geräte und Ereignisse.
typedef TkNetzStand = ({String netz, int clients, int events});

/// Stand des Verbindungsprotokolls: aktive Geräte und die Netze der letzten 24 Stunden.
typedef TkNetzUebersicht = ({int aktiv, List<TkNetzStand> netze});

/// Eine Zeile des Verbindungsnachweises (FPÜV).
class TkVerbindung {
  TkVerbindung(Map<String, dynamic> j)
      : zeit = _t(j['timestamp']),
        art = _t(j['event_type']),
        mac = _t(j['mac']),
        ip = _t(j['ip']),
        hostname = _t(j['hostname']),
        netz = _t(j['network_name']),
        vlan = _t(j['vlan']),
        ap = _t(j['ap_name']),
        kabel = j['is_wired'] == true;

  final String zeit, art, mac, ip, hostname, netz, vlan, ap;
  final bool kabel;

  /// Wie im Web: Name des Access Points, sonst «Kabel» oder leer.
  String get apText => ap.isNotEmpty ? ap : (kabel ? 'Kabel' : '');
}

/// Filter des Verbindungsnachweises; [von] und [bis] sind Tage (Ortszeit), beide einschliesslich.
class TkVerbindungFilter {
  const TkVerbindungFilter({this.von, this.bis, this.mac = '', this.netz = ''});
  final DateTime? von, bis;
  final String mac, netz;

  static String tag(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Abfrage wie verbindungen.html: ganze Tage, höchstens 5000 Zeilen.
  String get abfrage => Uri(queryParameters: {
        if (von != null) 'from': '${tag(von!)}T00:00:00',
        if (bis != null) 'to': '${tag(bis!)}T23:59:59',
        if (mac.trim().isNotEmpty) 'mac': mac.trim(),
        if (netz.isNotEmpty) 'network': netz,
        'limit': '5000',
      }).query;

  /// Dateiname des Exports wie im Web: `verbindungen_<von>_<bis>`.
  String get dateiname => 'verbindungen_${von == null ? '' : tag(von!)}_${bis == null ? '' : tag(bis!)}';
}

/// Eine Zeile eines DMARC-Berichts.
class TkDmarcZeile {
  TkDmarcZeile(Map<String, dynamic> j)
      : quellIp = _t(j['sourceIp']),
        anzahl = _z(j['count']),
        disposition = _t(j['disposition']),
        dkim = _t(j['dkim']),
        spf = _t(j['spf']),
        headerFrom = _t(j['headerFrom']),
        details = [
          for (final d in _liste(j['authDkim'])) 'DKIM: ${_t(d['domain'])} (${_t(d['selector'])}) › ${_t(d['result'])}',
          for (final s in _liste(j['authSpf'])) 'SPF: ${_t(s['domain'])} › ${_t(s['result'])}',
        ];

  final String quellIp, disposition, dkim, spf, headerFrom;
  final int anzahl;
  final List<String> details;

  /// Wie im Web: bestanden, wenn DKIM oder SPF «pass» ist.
  bool get bestanden => dkim == 'pass' || spf == 'pass';
}

/// Ein DMARC-Bericht eines Mail-Anbieters.
class TkDmarcBericht {
  TkDmarcBericht(Map<String, dynamic> j)
      : org = _t(j['org']),
        berichtId = _t(j['reportId']),
        beginn = _t(_objekt(j['dateRange'])['begin']),
        ende = _t(_objekt(j['dateRange'])['end']),
        domain = _t(j['domain']),
        richtlinie = _t(_objekt(j['policy'])['p']),
        dkim = _t(_objekt(j['policy'])['dkim']),
        spf = _t(_objekt(j['policy'])['spf']),
        zeilen = [for (final r in _liste(j['records'])) TkDmarcZeile(r)];

  final String org, berichtId, beginn, ende, domain, richtlinie, dkim, spf;
  final List<TkDmarcZeile> zeilen;

  bool get allesOk => zeilen.every((z) => z.bestanden);
}

typedef TkDmarc = ({int geprueft, int bestanden, int fehlgeschlagen, int berichte, List<TkDmarcBericht> liste});

/// Datum eines DMARC-Zeitraums wie im Web (nur der Tag, Ortszeit).
String tkDmarcTag(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso.isEmpty ? '?' : iso;
  return '${d.day}.${d.month}.${d.year}';
}

extension TechnikNetzApi on IspApi {
  /// Aktive Geräte und Netze der letzten 24 Stunden (Auswahl im Verbindungsnachweis, Netzwerk-Übersicht).
  Future<TkNetzUebersicht> tkNetzUebersicht() async {
    final j = await api.objekt('/api/connections/stats');
    return (
      aktiv: _z(j['activeClients']),
      netze: [for (final n in _liste(j['last24h'])) (netz: _t(n['network_name']), clients: _z(n['clients']), events: _z(n['events']))],
    );
  }

  /// Verbindungsnachweis; [gesamt] ist die Zahl, die der Server meldet.
  Future<({int gesamt, List<TkVerbindung> eintraege})> tkVerbindungen(TkVerbindungFilter filter) async {
    final j = await api.objekt('/api/connections?${filter.abfrage}');
    final l = [for (final e in _liste(j['entries'])) TkVerbindung(e)];
    return (gesamt: j['total'] == null ? l.length : _z(j['total']), eintraege: l);
  }

  Future<TkDmarc> tkDmarc() async {
    final j = await api.objekt('/api/dmarc/reports');
    final s = _objekt(j['summary']);
    return (
      geprueft: _z(s['totalMessages']),
      bestanden: _z(s['totalPass']),
      fehlgeschlagen: _z(s['totalFail']),
      berichte: _z(s['reportCount']),
      liste: [for (final r in _liste(j['reports'])) TkDmarcBericht(r)],
    );
  }
}
