// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: Access Points (accesspoints.html, /api/accesspoints – nur Gruppe Technik) und alle
// WLAN-Passwörter (wlan.html, GET /api/wifi?alle=1 – Technik/Präsident, jedes Ansehen steht im Protokoll).
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Betriebsart zur Auswahl beim Anlegen (Wert › Anzeige).
const tkApModusWahl = {'tunnel': 'Ausserhalb der Siedlung (Tunnel)', 'siedlung': 'In der Siedlung (VLANs am Anschluss)'};
const _modusKurz = {'tunnel': 'Ausserhalb (Tunnel)', 'siedlung': 'In der Siedlung'};
const _stand = {'wartet': 'wartet auf Anmeldung', 'aktiv': 'angemeldet', 'gesperrt': 'gesperrt'};
const tkApUpdateWahl = {'auto': 'Automatisch', 'halten': 'Halten'};

/// Wie der Server (lib/accesspoints.js nameOk): 3 bis 60 Zeichen. Den Zeichensatz prüft der Server.
bool tkApNameOk(String s) => s.trim().length >= 3 && s.trim().length <= 60;
bool tkApAnschlussOk(String s) => RegExp(r'^[a-zA-Z0-9]{2,15}$').hasMatch(s.trim());

/// «testrouter-20261220-abc1234…» › «20.12.2026 · abc1234»; sonst die Kennung selbst.
String tkAbbildKurz(String? kennung) {
  final m = RegExp(r'^testrouter-(\d{4})(\d{2})(\d{2})-([0-9a-f]{7})').firstMatch(kennung ?? '');
  return m != null ? '${m.group(3)}.${m.group(2)}.${m.group(1)} · ${m.group(4)}' : (_t(kennung) ?? '–');
}

/// Access Point, wie die Technik ihn sieht.
class TkAccessPoint {
  const TkAccessPoint({
    required this.id,
    this.name = '',
    this.dnsName,
    this.adresse,
    this.reserviert = false,
    this.erstellt,
    this.erstelltVon,
    this.modus = '',
    this.anschluss,
    this.status = '',
    this.codeOffenBis,
    this.netze = 0,
    this.letzterAbgleich,
    this.letzteIp,
    this.abbild,
    this.updateJetzt = false,
    this.updateModus = 'auto',
    this.vorkoster = false,
  });
  factory TkAccessPoint.aus(Map<String, dynamic> j) => TkAccessPoint(
        id: _z(j['id']) ?? 0,
        name: _t(j['name']) ?? '',
        dnsName: _t(j['dns_name']),
        adresse: _t(j['adresse']),
        reserviert: j['reserviert'] == true,
        erstellt: _t(j['erstellt_am']),
        erstelltVon: _t(j['erstellt_von']),
        modus: _t(j['modus']) ?? '',
        anschluss: _t(j['anschluss']),
        status: _t(j['status']) ?? '',
        codeOffenBis: _t(j['code_offen_bis']),
        netze: (j['netze'] as List? ?? const []).length,
        letzterAbgleich: _t(j['letzter_abgleich_am']),
        letzteIp: _t(j['letzte_ip']),
        abbild: _t(j['abbild']),
        updateJetzt: j['update_jetzt'] == true,
        updateModus: j['update_modus'] == 'halten' ? 'halten' : 'auto',
        vorkoster: j['vorkoster'] == true,
      );
  final int id;
  final String name;
  final String? dnsName;

  /// Adresse im Verwaltungsnetz (VLAN 9).
  final String? adresse;
  final bool reserviert;
  final String? erstellt;
  final String? erstelltVon;
  final String modus;
  final String? anschluss;
  final String status;
  final String? codeOffenBis;
  final int netze;
  final String? letzterAbgleich;
  final String? letzteIp;
  final String? abbild;
  final bool updateJetzt;
  final String updateModus;
  final bool vorkoster;

  bool get aktiv => status == 'aktiv';
  bool get gesperrt => status == 'gesperrt';
  String get modusText => _modusKurz[modus] ?? modus;
  String get standText => _stand[status] ?? status;

  /// «3 VLANs» / «alle mit Passwort» (Siedlung, angemeldet) / «–».
  String get netzeText => netze > 0 ? '$netze VLANs' : (modus == 'siedlung' && aktiv ? 'alle mit Passwort' : '–');
}

/// Lauf eines Abbilds beim Vorkoster.
typedef TkAbbildLauf = ({String kennung, String? freigegeben, String? ersteMeldung, String? letzteMeldung});

/// Stand der Abbilder (OpenWrt): neuestes und die Läufe beim Vorkoster.
class TkAbbilder {
  const TkAbbilder({this.neuestes, this.laeufe = const [], this.stabilH = 24});
  factory TkAbbilder.aus(Map<String, dynamic> j) => TkAbbilder(
        neuestes: _t(j['neuestes']),
        laeufe: [for (final l in _liste(j['laeufe'])) (kennung: _t(l['kennung']) ?? '', freigegeben: _t(l['freigegeben_am']), ersteMeldung: _t(l['erste_meldung']), letzteMeldung: _t(l['letzte_meldung']))],
        stabilH: j['stabil_h'] is num ? (j['stabil_h'] as num).toDouble() : 24,
      );
  final String? neuestes;
  final List<TkAbbildLauf> laeufe;

  /// So viele Stunden muss der Vorkoster ohne Unterbruch laufen, bis das Abbild freigegeben wird.
  final double stabilH;

  TkAbbildLauf? get laufNeuestes => laeufe.where((l) => l.kennung == neuestes).firstOrNull;
  TkAbbildLauf? get zuletztFreigegeben => laeufe.where((l) => l.freigegeben != null && l.kennung != neuestes).firstOrNull;

  /// Stunden bis zur Freigabe des neuesten Abbilds (aufgerundet); null = nicht beim Vorkoster.
  int? freigabeInStunden(DateTime jetzt) {
    final erste = DateTime.tryParse(laufNeuestes?.ersteMeldung ?? '');
    if (erste == null || laufNeuestes?.freigegeben != null) return null;
    final noch = stabilH - jetzt.difference(erste).inSeconds / 3600;
    return noch <= 0 ? 0 : noch.ceil();
  }
}

/// Einmal-Code eines Access Points. Der Server zeigt ihn nur dieses eine Mal.
typedef TkApCode = ({String name, String code, String? gueltigBis});

/// Zeile der Liste «Alle WLAN-Passwörter».
typedef TkWlanPasswort = ({String netz, String vlan, String passwort});

extension TechnikApApi on IspApi {
  Future<({List<TkAccessPoint> liste, TkAbbilder? abbilder})> tkAccessPoints() async {
    final j = await api.objekt('/api/accesspoints/');
    return (liste: [for (final a in _liste(j['accesspoints'])) TkAccessPoint.aus(a)], abbilder: j['abbilder'] is Map<String, dynamic> ? TkAbbilder.aus(j['abbilder'] as Map<String, dynamic>) : null);
  }

  TkApCode _code(Object? antwort) {
    final j = _objekt(antwort);
    return (name: _t(_objekt(j['accesspoint'])['name']) ?? '', code: _t(j['code']) ?? '', gueltigBis: _t(j['gueltig_bis']));
  }

  /// Legt den Access Point an und liefert seinen Einmal-Code. [anschluss] nur für die Siedlung.
  Future<TkApCode> tkApAnlegen({required String name, required String modus, String? anschluss}) async =>
      _code(await api.post('/api/accesspoints/', {'name': name.trim(), 'modus': modus, if (modus == 'siedlung') 'anschluss': (anschluss ?? '').trim()}));

  /// Neuer Einmal-Code: meldet sich das Gerät damit an, werden Tunnel und Token von vorher ungültig.
  Future<TkApCode> tkApCode(int id) async => _code(await api.post('/api/accesspoints/$id/code'));

  Future<void> tkApEinstellen(int id, {String? updateModus, bool? vorkoster}) =>
      api.anfrage('PATCH', '/api/accesspoints/$id', koerper: {'update_modus': ?updateModus, 'vorkoster': ?vorkoster});

  Future<void> tkApAktualisieren(int id) => api.post('/api/accesspoints/$id/aktualisieren');

  /// Sperrt den Access Point; [tunnelEntfernt] false = der Tunnel steht noch (später «Entfernen» versuchen).
  Future<({bool tunnelEntfernt, String hinweis})> tkApSperren(int id) async {
    final j = _objekt(await api.post('/api/accesspoints/$id/sperren'));
    return (tunnelEntfernt: j['tunnel_entfernt'] == true, hinweis: _t(j['hinweis']) ?? '');
  }

  Future<void> tkApEntfernen(int id) => api.delete('/api/accesspoints/$id');

  /// Alle Haus-Passwörter und die privaten Netze. Der Server hält jedes Ansehen im Protokoll fest –
  /// nur auf ausdrücklichen Wunsch rufen, nichts aufbewahren.
  Future<List<TkWlanPasswort>> tkWlanAlle() async {
    final j = await api.objekt('/api/wifi?alle=1');
    if (j['allPpsks'] is! List) throw KeineBerechtigung('Nur für Technik oder Präsident');
    return [for (final p in _liste(j['allPpsks'])) (netz: _t(p['network']) ?? '?', vlan: _t(p['vlan']) ?? '—', passwort: '${p['password'] ?? ''}')]..sort((a, b) => a.netz.toLowerCase().compareTo(b.netz.toLowerCase()));
  }
}
