// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht auf die VPN-Konten aller (isp-admin.html, Reiter «VPN-Konten»): Liste, anlegen (auch
// fuer andere), umbenennen, sperren, loeschen, Konfiguration abrufen, «Zugaenge ohne Wohnsitz» und das
// ISP-Protokoll. Die Rechte prueft allein der Server; der Abruf fremder Konfigurationen wird dort protokolliert.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];

/// Heim-VLAN steht beim Server in den Notizen («vlan=99 name=…»).
int? tkVpnVlan(Object? notizen) {
  final m = RegExp(r'vlan=(\d+)').firstMatch('${notizen ?? ''}');
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// Was der Server als Namen des Peers annimmt (landet als Kommentar in der WireGuard-Konfiguration).
final tkVpnNameErlaubt = RegExp(r'^[A-Za-z0-9_ .@-]{1,80}$');

/// Dateiname der Konfiguration, wie im Web.
String tkVpnDateiName({String? bezeichnung, String? ip, int? id}) {
  final roh = bezeichnung ?? ip ?? (id != null ? '$id' : 'konto');
  final s = roh.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '').toLowerCase();
  return 'rosenweg-vpn-$s.conf';
}

/// VPN-Konto, wie es die Technik sieht (GET /api/isp/vpn-accounts ohne «nur=meine»).
class TkVpnKonto {
  const TkVpnKonto({required this.id, this.email, this.bezeichnung, this.vlan, this.ip, this.aktiv = true, this.gesperrt = false, this.gesperrtGrund, this.schluessel, this.letzterKontakt});
  final int id;
  final String? email;
  final String? bezeichnung;
  final int? vlan;
  final String? ip;
  final bool aktiv;
  final bool gesperrt;
  final String? gesperrtGrund;

  /// 'geraet' (privater Schluessel nur auf dem Geraet), 'server' (Rueckfall) oder null.
  final String? schluessel;
  final String? letzterKontakt;

  factory TkVpnKonto.aus(Map<String, dynamic> j) => TkVpnKonto(
        id: _z(j['id']) ?? 0,
        email: _t(j['user_email']),
        bezeichnung: _t(j['bezeichnung']),
        vlan: _z(j['vlan']) ?? tkVpnVlan(j['notizen']),
        ip: _t(j['assigned_ip']),
        aktiv: j['active'] == true,
        gesperrt: j['gesperrt'] == true,
        gesperrtGrund: _t(j['gesperrt_grund']),
        schluessel: _t(j['schluessel']),
        letzterKontakt: _t(j['last_connect_at']),
      );

  String get zustand => gesperrt ? 'gesperrt' : (aktiv ? 'aktiv' : 'inaktiv');

  /// Wie im Web: Konfiguration und QR-Code gibt es nur, wenn der Server den privaten Schluessel hat
  /// und das Konto nicht gesperrt ist.
  bool get abrufbar => !gesperrt && schluessel != 'geraet';
}

/// Eben angelegtes Konto mit der Konfiguration (enthaelt den privaten Schluessel – nie speichern).
typedef TkVpnNeu = ({TkVpnKonto konto, String konfig});

/// Eine Zeile der Wohnsitz-Pruefung.
class TkVpnWohnsitzZeile {
  const TkVpnWohnsitzZeile({required this.id, this.email, this.artText = '', this.vlan, this.station = false, this.bezeichnung});
  final int id;
  final String? email;
  final String artText;
  final int? vlan;
  final bool station;
  final String? bezeichnung;

  factory TkVpnWohnsitzZeile.aus(Map<String, dynamic> j) => TkVpnWohnsitzZeile(
        id: _z(j['id']) ?? 0,
        email: _t(j['user_email']),
        artText: _t(j['art_text']) ?? _t(j['art']) ?? '',
        vlan: _z(j['vlan']),
        station: j['station'] == true,
        bezeichnung: _t(j['bezeichnung']),
      );

  /// Wie im Web: «#7 person@… · ausgezogen · VLAN 99 · Station · Handy».
  String get text => ['#$id ${email ?? '?'}', artText, if (vlan != null) 'VLAN $vlan', if (station) 'Station', ?bezeichnung].join(' · ');
}

/// «Zugaenge ohne Wohnsitz pruefen» (GET /api/isp/vpn-accounts/wohnsitz): nur Meldung, gesperrt wird hier nichts.
class TkVpnWohnsitz {
  const TkVpnWohnsitz({this.wohnen = 0, this.automatisch = false, this.faellig = const [], this.melden = const []});
  final int wohnen;

  /// Sperrt der taegliche Abgleich beim Auszug selbst?
  final bool automatisch;
  final List<TkVpnWohnsitzZeile> faellig;
  final List<TkVpnWohnsitzZeile> melden;

  factory TkVpnWohnsitz.aus(Map<String, dynamic> j) => TkVpnWohnsitz(
        wohnen: _z(j['wohnen']) ?? 0,
        automatisch: j['automatisch_sperren'] == true,
        faellig: [for (final z in _liste(j['sperren_faellig'])) TkVpnWohnsitzZeile.aus(z)],
        melden: [for (final z in _liste(j['melden'])) TkVpnWohnsitzZeile.aus(z)],
      );
}

/// Eintrag des ISP-Protokolls (Aenderungen, angesehene Passwoerter und Konfigurationen).
class TkProtokollZeile {
  const TkProtokollZeile({this.zeit, this.wer = '?', this.art = '', this.aktion = '', this.ziel, this.detail});
  final String? zeit;
  final String wer;
  final String art;
  final String aktion;
  final String? ziel;
  final String? detail;

  factory TkProtokollZeile.aus(Map<String, dynamic> j) => TkProtokollZeile(
        zeit: _t(j['zeit']),
        wer: _t(j['name']) ?? _t(j['email']) ?? '?',
        art: _t(j['art']) ?? '',
        aktion: _t(j['aktion']) ?? '',
        ziel: _t(j['ziel']),
        detail: _t(j['detail']),
      );
}

extension TechnikVpnApi on IspApi {
  /// Alle VPN-Konten. Wer nicht Technik oder Praesident ist, bekaeme vom Server nur die eigenen
  /// (kein 403) – das gehoert nicht in die Technik-Sicht.
  Future<List<TkVpnKonto>> tkVpnKonten() async {
    final j = await api.objekt('/api/isp/vpn-accounts');
    if (j['is_admin'] != true) throw KeineBerechtigung('Nur Technik/Präsident', j);
    return [for (final v in _liste(j['vpn_accounts'])) TkVpnKonto.aus(v)];
  }

  /// Legt ein Konto an, dessen Schluessel der Server erzeugt (wie im Web). Ohne [email] fuer sich selbst;
  /// das Heim-VLAN ermittelt der Server aus der Objektverwaltung.
  Future<TkVpnNeu> tkVpnAnlegen({required String name, String? bezeichnung, String? email}) async {
    final j = await api.post('/api/isp/vpn-accounts', {'name': name, 'user_email': ?email, 'bezeichnung': ?bezeichnung});
    final konfig = j is Map<String, dynamic> ? j['config'] : null;
    if (j is Map<String, dynamic> && konfig is String && konfig.isNotEmpty) return (konto: TkVpnKonto.aus(j), konfig: konfig);
    throw ApiFehler(200, 'Der Server hat keine Konfiguration geschickt. Das VPN-Konto wurde evtl. trotzdem angelegt – bitte in der Liste nachsehen.', j);
  }

  Future<void> tkVpnUmbenennen(int id, String bezeichnung) => api.put('/api/isp/vpn-accounts/$id', {'bezeichnung': bezeichnung});

  /// Entfernt den Peer vom VPN-Server; der Eintrag bleibt als Nachweis stehen.
  Future<void> tkVpnSperren(int id, String grund) => api.post('/api/isp/vpn-accounts/$id/sperren', {'grund': grund});

  Future<void> tkVpnLoeschen(int id) => api.delete('/api/isp/vpn-accounts/$id');

  /// Konfiguration mit privatem Schluessel; bei fremden Konten protokolliert der Server den Abruf.
  Future<String> tkVpnKonfiguration(int id) => vpnKonfiguration(id);

  Future<TkVpnWohnsitz> tkVpnWohnsitz() async => TkVpnWohnsitz.aus(await api.objekt('/api/isp/vpn-accounts/wohnsitz'));

  Future<List<TkProtokollZeile>> tkIspProtokoll() async => [for (final e in _liste((await api.objekt('/api/isp/protokoll?limit=100'))['eintraege'])) TkProtokollZeile.aus(e)];
}
