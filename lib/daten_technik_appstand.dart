// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: Reiter «App-Versionen» (isp-admin.html). Das Web fragt die Telefonanlage direkt; die App
// erreicht nur die Haupt-API, die die Liste unter GET /api/isp/apps-stand weiterreicht (Technik/Präsident).
import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String _t(Object? w) => w?.toString().trim() ?? '';
List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];

const tkPlattformTitel = {'android': 'Android', 'linux-deb': 'Linux', 'macos': 'macOS', 'windows': 'Windows'};
const tkGeraeteArtTitel = {'eigen': 'eigenes Gerät', 'geteilt': 'geteiltes Telefon', 'telefon': 'geteiltes Telefon', 'station': 'Station/verwaltet'};

/// Ein Gerät mit seiner Fassung einer App. Eigene Geräte nur mit gekürzter Kennung, geteilte Telefone mit Nebenstelle.
class TkAppGeraet {
  const TkAppGeraet({this.geraet = '', this.art = '', this.version = '', this.versionCode, this.veraltet, this.system = '', this.zuletzt});
  factory TkAppGeraet.aus(Map<String, dynamic> j) => TkAppGeraet(
        geraet: _t(j['geraet']),
        art: _t(j['art']),
        version: _t(j['version']),
        versionCode: _z(j['version_code']),
        veraltet: j['veraltet'] is bool ? j['veraltet'] as bool : null,
        system: _t(j['system']),
        zuletzt: _z(j['zuletzt']),
      );
  final String geraet;
  final String art;
  final String version;
  final int? versionCode;

  /// null = unbekannt (für diese Plattform ist nichts freigegeben).
  final bool? veraltet;
  final String system;

  /// Sekunden seit 1970 (so meldet es die Anlage).
  final int? zuletzt;

  String get artTitel => tkGeraeteArtTitel[art] ?? art;

  /// «1.2.0 (20)», dahinter ⚠ für veraltet und ? für unbekannt – wie im Web.
  String get fassung => '$version${versionCode != null ? ' ($versionCode)' : ''}${veraltet == true ? ' (veraltet)' : (veraltet == null ? ' ?' : '')}'.trim();

  String? get zuletztIso => zuletzt == null || zuletzt == 0 ? null : DateTime.fromMillisecondsSinceEpoch(zuletzt! * 1000, isUtc: true).toIso8601String();
}

/// Eine App auf einer Plattform: freigegebene Fassung und die Geräte.
class TkAppStand {
  const TkAppStand({this.paket = '', this.plattform = '', this.name = '', this.aktuell = '', this.aktuellCode, this.geraete = 0, this.veraltet = 0, this.anteil = 0, this.liste = const []});
  factory TkAppStand.aus(Map<String, dynamic> j) => TkAppStand(
        paket: _t(j['paket']),
        plattform: _t(j['plattform']),
        name: _t(j['name']).isEmpty ? _t(j['paket']) : _t(j['name']),
        aktuell: _t(j['aktuell']),
        aktuellCode: _z(j['aktuell_code']),
        geraete: _z(j['geraete']) ?? 0,
        veraltet: _z(j['veraltet']) ?? 0,
        anteil: j['anteil_veraltet'] is num ? (j['anteil_veraltet'] as num).toDouble() : 0,
        liste: [for (final x in _liste(j['liste'])) TkAppGeraet.aus(x)],
      );
  final String paket;
  final String plattform;
  final String name;
  final String aktuell;
  final int? aktuellCode;
  final int geraete;
  final int veraltet;

  /// Anteil veralteter Geräte, 0 bis 1.
  final double anteil;
  final List<TkAppGeraet> liste;

  String get plattformTitel => tkPlattformTitel[plattform] ?? plattform;
  int get prozent => (anteil * 100).round();
  String get aktuellText => 'aktuell ${aktuell.isEmpty ? '?' : aktuell}${aktuellCode != null && aktuellCode != 0 ? ' ($aktuellCode)' : ''}';
  String get standText => '$veraltet von $geraete veraltet ($prozent %)';
}

extension TechnikAppStandApi on IspApi {
  /// Stand der App-Versionen; [veraltet] zählt über alle Apps (Zähler am Reiter).
  Future<({List<TkAppStand> apps, int geraete, int alterTage, int veraltet})> tkAppsStand() async {
    final j = await api.objekt('/api/isp/apps-stand');
    final apps = [for (final a in _liste(j['apps'])) TkAppStand.aus(a)];
    return (apps: apps, geraete: _z(j['geraete']) ?? 0, alterTage: _z(j['alter_tage']) ?? 0, veraltet: apps.fold<int>(0, (n, a) => n + a.veraltet));
  }
}
