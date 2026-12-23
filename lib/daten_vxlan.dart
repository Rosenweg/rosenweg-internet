// SPDX-License-Identifier: GPL-3.0-or-later
//
// VXLAN und VRF fuer eigene Netze (Expertenfunktionen). Ein VXLAN verbindet eigene Netze ueber
// den Usernetz-Router mit Gegenstellen (anderen Routern); ein VRF legt fest, welche eigenen Netze
// sich gegenseitig sehen. Die Regeln prueft der Server (api/lib/usernetz-vxlan.js); die App
// prueft dasselbe vorab und zeigt sonst die Meldung des Servers.
import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];

/// Grenzen wie der Server (usernetz-vxlan.js).
const vxlanGesperrtePorts = {53, 67, 68, 69, 123, 161, 162, 500, 514, 546, 547, 1194, 1701, 1900, 2000, 3799, 4500, 5353, 5678, 20561};
const vxlanTunnelPort = 4789;
final _wgSchluessel = RegExp(r'^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$');

String? vxlanVniFehler(String text) {
  final n = int.tryParse(text.trim());
  return n != null && n >= 1 && n <= 16777215 ? null : 'Eine Zahl von 1 bis 16777215.';
}

String? vxlanPortFehler(String text, {required bool wireguard}) {
  final n = int.tryParse(text.trim());
  if (n == null || n < 1 || n > 65535) return 'Eine Zahl von 1 bis 65535.';
  if (vxlanGesperrtePorts.contains(n) || (wireguard && n == vxlanTunnelPort)) return 'Dieser Port ist für andere Dienste gesperrt.';
  return null;
}

String? vxlanMtuFehler(String text) {
  final n = int.tryParse(text.trim());
  return n != null && n >= 1280 && n <= 1500 ? null : 'Eine Zahl von 1280 bis 1500.';
}

/// 'untagged' oder 1–4094; null bei ungueltiger Eingabe.
String? vxlanInnenWert(String text) {
  final s = text.trim().toLowerCase();
  if (s.isEmpty || s == 'untagged' || s == 'ungetaggt') return 'untagged';
  final n = int.tryParse(s);
  return n != null && n >= 1 && n <= 4094 ? '$n' : null;
}

String vxlanInnenText(Object? innen) => '$innen' == 'untagged' ? 'ungetaggt' : 'Tag $innen';

String? wgSchluesselFehler(String text) => _wgSchluessel.hasMatch(text.trim()) ? null : 'Das ist kein öffentlicher WireGuard-Schlüssel (44 Zeichen, endet auf =).';

/// Wie der Server grob prueft: IPv4 aus 100.64.0.0/10, nicht 100.127.x.x, letzte Stelle nicht 0/127/255.
String? gegenstelleFehler(String text) {
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(text.trim());
  if (m == null) return 'Eine IPv4-Adresse aus dem Rosenweg-Netz (100.64.x.x).';
  final t = [for (var i = 1; i <= 4; i++) int.parse(m.group(i)!)];
  if (t.any((x) => x > 255) || t[0] != 100 || t[1] < 64 || t[1] > 126) return 'Eine IPv4-Adresse aus dem Rosenweg-Netz (100.64.x.x).';
  if (const [0, 127, 255].contains(t[3])) return 'Diese Adresse ist für Router und Netz reserviert.';
  return null;
}

class VxGegenstelle {
  const VxGegenstelle({required this.adresse, this.bezeichnung, this.schluessel, this.transferIp, this.freigabe = 'frei', this.wartetAuf});
  final String adresse;
  final String? bezeichnung;
  final String? schluessel;
  final String? transferIp;

  /// 'frei' | 'wartet' | 'abgelehnt'
  final String freigabe;

  /// 'wohnung' | 'technik' | null
  final String? wartetAuf;

  factory VxGegenstelle.aus(Map<String, dynamic> j) => VxGegenstelle(
        adresse: _t(j['adresse']) ?? '',
        bezeichnung: _t(j['bezeichnung']),
        schluessel: _t(j['schluessel']),
        transferIp: _t(j['transfer_ip']),
        freigabe: _t(j['freigabe']) ?? 'frei',
        wartetAuf: _t(j['wartet_auf']),
      );

  String? get statusText => switch (freigabe) {
        'wartet' => wartetAuf == 'technik' ? 'wartet auf die Technik' : 'wartet auf die Wohnung dieses Adressblocks',
        'abgelehnt' => 'nicht freigegeben',
        _ => null,
      };
}

class VxWohnung {
  const VxWohnung({required this.id, required this.bezeichnung, required this.angenommen});
  final int id;
  final String bezeichnung;
  final bool angenommen;
}

class VxNetz {
  const VxNetz({required this.innen, this.id, this.name, this.vlan, this.status, this.wohnung, this.eigen = false, this.vermerk});
  final String innen;
  final int? id;
  final String? name;
  final int? vlan;
  final String? status;
  final String? wohnung;
  final bool eigen;
  final String? vermerk;
}

class VxAenderung {
  const VxAenderung({required this.id, required this.vxlan, required this.wohnungId, required this.wohnung, required this.daten, this.vxlanName});
  final int id;
  final int vxlan;
  final int? wohnungId;
  final String wohnung;
  final Map<String, dynamic> daten;
  final String? vxlanName;

  factory VxAenderung.aus(Map<String, dynamic> j, {int? vxlan}) => VxAenderung(
        id: _z(j['id']) ?? 0,
        vxlan: vxlan ?? _z(j['vxlan_id']) ?? 0,
        wohnungId: _z(j['wohnung_id']),
        wohnung: _t(j['bezeichnung']) ?? 'Wohnung',
        daten: j['daten'] is Map<String, dynamic> ? j['daten'] as Map<String, dynamic> : const {},
        vxlanName: _t(j['vxlan_name']),
      );

  /// Kurz, was sich aendern soll: "port=4790 · mtu=1400".
  String get text => daten.entries.map((e) => '${e.key}=${e.value is List ? '${(e.value as List).length} Einträge' : e.value}').join(' · ');
}

class Vxlan {
  const Vxlan({
    required this.id,
    required this.vni,
    this.name,
    this.port,
    this.quelle,
    this.mtu,
    this.lernen = false,
    this.wireguard = true,
    this.besitzerin,
    this.besitzerWohnung,
    this.transfernetz,
    this.routerSchluessel,
    this.tunnelPort,
    this.router,
    this.gegenstellen = const [],
    this.wohnungen = const [],
    this.istBesitzer = false,
    this.meineWohnungen = const [],
    this.uebergabeAn,
    this.uebergabeWohnung,
    this.verwaist = false,
    this.angehalten,
    this.aenderungen = const [],
    this.netze = const [],
    this.vermerke = const [],
  });
  final int id;
  final int vni;
  final String? name;
  final int? port;
  final String? quelle;
  final int? mtu;
  final bool lernen;
  final bool wireguard;
  final String? besitzerin;
  final int? besitzerWohnung;
  final String? transfernetz;
  final String? routerSchluessel;
  final int? tunnelPort;
  final String? router;
  final List<VxGegenstelle> gegenstellen;
  final List<VxWohnung> wohnungen;
  final bool istBesitzer;
  final List<int> meineWohnungen;
  final String? uebergabeAn;
  final int? uebergabeWohnung;
  final bool verwaist;
  final String? angehalten;
  final List<VxAenderung> aenderungen;
  final List<VxNetz> netze;
  final List<String> vermerke;

  factory Vxlan.aus(Map<String, dynamic> j) {
    final id = _z(j['id']) ?? 0;
    final u = j['uebergabe'] is Map<String, dynamic> ? j['uebergabe'] as Map<String, dynamic> : null;
    final r = j['router'] is Map<String, dynamic> ? j['router'] as Map<String, dynamic> : null;
    return Vxlan(
      id: id,
      vni: _z(j['vni']) ?? 0,
      name: _t(j['name']),
      port: _z(j['port']),
      quelle: _t(j['quelle']),
      mtu: _z(j['mtu']),
      lernen: j['lernen'] == true,
      wireguard: j['unterlage'] != 'klar',
      besitzerin: _t(j['besitzer_bezeichnung']),
      besitzerWohnung: _z(j['besitzer_wohnung_id']),
      transfernetz: _t(j['transfernetz']),
      routerSchluessel: _t(j['wg_schluessel']),
      tunnelPort: _z(j['tunnel_port']),
      router: _t(r?['bezeichnung']),
      gegenstellen: [for (final g in _liste(j['gegenstellen'])) VxGegenstelle.aus(g)],
      wohnungen: [
        for (final w in _liste(j['wohnungen']))
          VxWohnung(id: _z(w['wohnung_id']) ?? 0, bezeichnung: _t(w['bezeichnung']) ?? 'Wohnung', angenommen: w['angenommen_am'] != null),
      ],
      istBesitzer: j['ist_besitzer'] == true,
      meineWohnungen: [for (final w in (j['meine_wohnungen'] as List? ?? const [])) if (_z(w) != null) _z(w)!],
      uebergabeAn: _t(u?['bezeichnung']),
      uebergabeWohnung: _z(u?['wohnung_id']),
      verwaist: j['verwaist'] == true,
      angehalten: _t(j['angehalten']),
      aenderungen: [for (final a in _liste(j['aenderungen'])) VxAenderung.aus(a, vxlan: id)],
      netze: [
        for (final n in _liste(j['netze']))
          VxNetz(
            innen: '${n['innen'] ?? 'untagged'}',
            id: _z(n['id']),
            name: _t(n['name']),
            vlan: _z(n['vlan_id']),
            status: _t(n['status']),
            wohnung: _t(n['wohnung_bezeichnung']),
            eigen: n['eigen'] == true,
            vermerk: _t(n['vermerk']),
          ),
      ],
      vermerke: [for (final v in _liste(j['vermerke'])) if (_t(v['was']) != null) _t(v['was'])!],
    );
  }

  String get titel => name ?? 'VXLAN $vni';

  /// Meine Wohnungen, die mitmachen duerfen (Besitzerin oder Einladung angenommen).
  List<int> get meineDabei => [
        for (final w in meineWohnungen)
          if (w == besitzerWohnung || wohnungen.any((x) => x.id == w && x.angenommen)) w,
      ];

  /// Meine Wohnungen mit offener Einladung.
  List<VxWohnung> get meineEingeladen => [for (final w in wohnungen) if (!w.angenommen && meineWohnungen.contains(w.id) && w.id != besitzerWohnung) w];

  /// Meine Wohnungen, die austreten koennen (angenommen, nicht Besitzerin).
  List<VxWohnung> get meineAustritt => [for (final w in wohnungen) if (w.angenommen && meineWohnungen.contains(w.id) && w.id != besitzerWohnung) w];
}

/// Was auf meine Entscheidung wartet (GET /api/isp/vxlans/zustimmungen).
class VxZustimmungen {
  const VxZustimmungen({this.gegenstellen = const [], this.uebergaben = const [], this.aenderungen = const []});
  final List<Map<String, dynamic>> gegenstellen;
  final List<Map<String, dynamic>> uebergaben;
  final List<VxAenderung> aenderungen;
  bool get leer => gegenstellen.isEmpty && uebergaben.isEmpty && aenderungen.isEmpty;
}

/// Vorgaben und Auswahl fuer das Formular (GET /api/isp/vxlans/formular).
class VxFormular {
  const VxFormular({
    this.netze = const [],
    this.belegteInnen = const [],
    this.vniVorschlag,
    this.portKlar,
    this.portWireguard,
    this.quellen = const [],
    this.vorschlaege = const [],
    this.hinweis,
    this.schleifeHinweis = '',
    this.mtuKlar = 1500,
    this.mtuWireguard = 1370,
  });
  final List<Map<String, dynamic>> netze;
  final List<Map<String, dynamic>> belegteInnen;
  final int? vniVorschlag;
  final int? portKlar;
  final int? portWireguard;
  final List<Map<String, dynamic>> quellen;
  final List<Map<String, dynamic>> vorschlaege;
  final String? hinweis;
  final String schleifeHinweis;
  final int mtuKlar;
  final int mtuWireguard;

  factory VxFormular.aus(Map<String, dynamic> j) {
    final p = j['port_vorschlag'] is Map<String, dynamic> ? j['port_vorschlag'] as Map<String, dynamic> : const <String, dynamic>{};
    final v = j['vorgaben'] is Map<String, dynamic> ? j['vorgaben'] as Map<String, dynamic> : const <String, dynamic>{};
    return VxFormular(
      netze: _liste(j['netze']),
      belegteInnen: _liste(j['belegte_innen']),
      vniVorschlag: _z(j['vni_vorschlag']),
      portKlar: _z(p['klar']) ?? _z(v['port']),
      portWireguard: _z(p['wireguard']) ?? _z(v['port_wireguard']),
      quellen: _liste(j['quellen']),
      vorschlaege: _liste(j['vorschlaege']),
      hinweis: _t(j['hinweis']),
      schleifeHinweis: rosenwegNetz(_t(j['schleife_hinweis']) ?? ''),
      mtuKlar: _z(v['mtu']) ?? 1500,
      mtuWireguard: _z(v['mtu_wireguard']) ?? 1370,
    );
  }
}

/// Der Server nennt das Hausnetz zwischen den Haeusern "GBT"; in der App heisst es Rosenweg-Netz.
String rosenwegNetz(String text) => text.replaceAll('das GBT', 'das Rosenweg-Netz').replaceAll('GBT', 'Rosenweg-Netz');

class Vrf {
  const Vrf({required this.id, required this.name, this.netze = 0});
  final int id;
  final String name;

  /// Anzahl Netze im VRF (eigene und fremde).
  final int netze;

  factory Vrf.aus(Map<String, dynamic> j) => Vrf(id: _z(j['id']) ?? 0, name: _t(j['name']) ?? 'VRF', netze: (j['netze'] as List? ?? const []).length);
}

/// Dieselbe Regel wie der Server fuer VRF- und VXLAN-Namen.
String? fachNameFehler(String name) =>
    RegExp(r'^[A-Za-z0-9 ._-]{1,32}$').hasMatch(name) ? null : '1–32 Zeichen: Buchstaben ohne Umlaute, Ziffern, Leerzeichen und . _ -';

extension VxlanApi on IspApi {
  Future<({List<Vxlan> vxlans, String schleifeHinweis})> vxlans({int? wohnung}) async {
    final j = await api.objekt('/api/isp/vxlans?nur=meine${wohnung == null ? '' : '&wohnung_id=$wohnung'}');
    return (vxlans: [for (final v in _liste(j['vxlans'])) Vxlan.aus(v)], schleifeHinweis: rosenwegNetz(_t(j['schleife_hinweis']) ?? ''));
  }

  Future<VxZustimmungen> vxZustimmungen() async {
    final j = await api.objekt('/api/isp/vxlans/zustimmungen');
    return VxZustimmungen(
      gegenstellen: _liste(j['gegenstellen']),
      uebergaben: _liste(j['uebergaben']),
      aenderungen: [for (final a in _liste(j['aenderungen'])) VxAenderung.aus(a)],
    );
  }

  Future<VxFormular> vxFormular(int wohnung, {int? vxlan}) async =>
      VxFormular.aus(await api.objekt('/api/isp/vxlans/formular?wohnung_id=$wohnung${vxlan == null ? '' : '&vxlan_id=$vxlan'}'));

  Future<void> vxAnlegen(Map<String, dynamic> felder) => api.post('/api/isp/vxlans', felder);

  /// Besitzerin: gilt sofort. Teilnehmerin: es entsteht ein Antrag an die Besitzerin (true).
  Future<bool> vxAendern(int id, Map<String, dynamic> felder) async {
    final j = await api.put('/api/isp/vxlans/$id', felder);
    return j is Map && j['wartet'] == true;
  }

  Future<void> vxNetze(int id, int wohnung, List<Map<String, dynamic>> netze) => api.put('/api/isp/vxlans/$id/netze', {'wohnung_id': wohnung, 'netze': netze});
  Future<void> vxLoeschen(int id) => api.delete('/api/isp/vxlans/$id');
  Future<void> vxEinladen(int id, String wohnung) => api.post('/api/isp/vxlans/$id/einladungen', {'wohnung': wohnung});
  Future<void> vxAnnehmen(int id, int wohnung) => api.post('/api/isp/vxlans/$id/annehmen', {'wohnung_id': wohnung});
  Future<void> vxWohnungEntfernen(int id, int wohnung) => api.delete('/api/isp/vxlans/$id/wohnungen/$wohnung');
  Future<void> vxBesitzUebergeben(int id, int wohnung) => api.put('/api/isp/vxlans/$id/besitz', {'wohnung_id': wohnung});
  /// [quelle]: Adresse aus dem eigenen Hausblock; leer = die erste des Blocks (Regel des Servers).
  Future<void> vxBesitzAnnehmen(int id, int wohnung, {String? quelle}) =>
      api.post('/api/isp/vxlans/$id/besitz/annehmen', {'wohnung_id': wohnung, if (quelle != null && quelle.trim().isNotEmpty) 'quelle': quelle.trim()});
  Future<void> vxBesitzAblehnen(int id) => api.post('/api/isp/vxlans/$id/besitz/ablehnen', const <String, dynamic>{});
  Future<void> vxAenderungEntscheiden(int id, int aenderung, {required bool ja}) =>
      api.post('/api/isp/vxlans/$id/aenderungen/$aenderung', {'entscheid': ja ? 'ja' : 'nein'});
  Future<void> vxAenderungZurueck(int id, int aenderung) => api.delete('/api/isp/vxlans/$id/aenderungen/$aenderung');

  /// [entscheid]: 'ja' | 'nein' (Wohnung des Adressblocks) | 'erneut' (Besitzerin nach Ablehnung).
  Future<void> vxGegenstelleEntscheid(int id, String adresse, String entscheid) =>
      api.post('/api/isp/vxlans/$id/gegenstellen/entscheid', {'adresse': adresse, 'entscheid': entscheid});

  Future<List<Vrf>> vrfs(int wohnung) async {
    final j = await api.objekt('/api/isp/usernetz-vrfs?wohnung_id=$wohnung');
    return [for (final v in _liste(j['vrfs'])) Vrf.aus(v)];
  }

  Future<Vrf> vrfAnlegen(int wohnung, String name) async {
    final j = await api.post('/api/isp/usernetz-vrfs', {'wohnung_id': wohnung, 'name': name});
    return Vrf.aus(j is Map<String, dynamic> ? j : const {});
  }

  /// VRF eines Netzes wechseln: genau dieses eine Feld darf der Antragsteller auch nach der Genehmigung.
  /// Liefert die Meldung des Routers, falls er beim Umstellen einen Fehler meldet.
  Future<String?> netzVrfSetzen(int antrag, int? vrf) async {
    final j = await api.put('/api/isp/vlan-requests/$antrag', {'vrf_id': vrf});
    final p = j is Map ? j['provisioning'] : null;
    if (p is Map && p['ok'] == false) {
      final e = (p['errors'] as List?)?.firstOrNull;
      return _t(e is Map ? e['error'] : null) ?? 'Der Router meldet einen Fehler.';
    }
    return null;
  }
}
