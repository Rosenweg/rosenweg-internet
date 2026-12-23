// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: NOC-Lagebild, Teil 2 – Stationen, Fernwartung der geteilten Telefone und
// Android-Dauertest der Apps (js/noc-cockpit.js: malStationen, malFernwartung, malApps).
import 'dart:convert';
import 'dart:typed_data';

import 'daten.dart';
import 'daten_technik_noc.dart';

int _z(Object? w) => w is int ? w : (w is num ? w.round() : int.tryParse('${w ?? ''}') ?? 0);
int? _zn(Object? w) => w == null ? null : (w is num ? w.round() : int.tryParse('$w'));
String _t(Object? w) => w?.toString().trim() ?? '';
List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Ampel-Wort des Servers als Lampe; Unbekanntes ist grau.
NocLampe nocAmpel(Object? w) => switch (_t(w)) {
      'rot' => NocLampe.rot,
      'gelb' => NocLampe.gelb,
      'gruen' => NocLampe.gruen,
      'blau' => NocLampe.blau,
      _ => NocLampe.grau,
    };

/// Alter eines Lebenszeichens, kurz: «nie», «jetzt», «3 min», «2 h», «4 T».
String nocAlter(int? min) {
  if (min == null) return 'nie';
  if (min < 2) return 'jetzt';
  if (min < 60) return '$min min';
  if (min < 48 * 60) return '${(min / 60).round()} h';
  return '${(min / 1440).round()} T';
}

/// Etikett an einer Karte; [stufe] ist 'rot', 'gelb' oder 'info'.
typedef NocEtikett = ({String text, String stufe});

/// Eine Karte im Lagebild (Station, Telefon, App): Lampe, Name, rechts die Zeit, Zeilen, Etiketten.
typedef NocKartenDaten = ({NocLampe lampe, String name, String zeit, List<String> zeilen, List<NocEtikett> etiketten, String titel});

const _zustandText = {'online': '', 'aus': 'aus', 'still': 'still', 'nie': 'nie gemeldet', 'ohne-agent': 'ohne Agent'};
final _schonInDerZeit = RegExp(r'^(aus|Anzeige aus|seit Tagen still|nie gemeldet)$');

/// Antwort von GET /api/isp/noc/stationen.
class NocStationen {
  NocStationen(Map<String, dynamic> j)
      : _s = _objekt(j['zusammenfassung']),
        karten = [for (final s in _liste(j['stationen'])) _karte(s)];

  final Map<String, dynamic> _s;
  final List<NocKartenDaten> karten;

  NocLampe get lampe => nocAmpel(_s['ampel']);
  int get online => _z(_s['online']);
  int get gesamt => _z(_s['gesamt']);
  int get offline => _z(_s['offline']);
  int get stoerungen => _z(_s['stoerungen']);
  int get warnungen => _z(_s['warnungen']);
  int get arbeiten => _z(_s['arbeiten']);
  String get onlineLeise => _z(_s['ohne_agent']) > 0 ? '${_z(_s['ohne_agent'])} ohne Agent' : '';
  String get offlineLeise => _z(_s['aus_erlaubt']) > 0 ? '${_z(_s['aus_erlaubt'])} davon dürfen aus sein' : '';

  /// Offline ist nur rot, wenn es Störungen gibt und mehr aus ist, als aus sein darf.
  bool get offlineRot => stoerungen > 0 && offline - _z(_s['aus_erlaubt']) > 0;
  String get warnLeise => stoerungen + warnungen > 0 ? '$stoerungen rot · $warnungen gelb' : 'keine';

  static NocKartenDaten _karte(Map<String, dynamic> s) {
    final ort = [_t(s['rolle_text']), _t(s['haus']).isEmpty || s['haus'] == 0 ? 'Kooperation' : 'R${_t(s['haus'])}', _t(s['standort'])].where((x) => x.isNotEmpty).join(' · ');
    final was = [_t(s['os']), _t(s['agent'])].where((x) => x.isNotEmpty).join(' · ');
    final zustand = _t(s['zustand']);
    final alter = _zn(s['alter_min']);
    final zeit = zustand == 'ohne-agent'
        ? '—'
        : zustand == 'online'
            ? nocAlter(alter)
            : '${_zustandText[zustand] ?? zustand}${alter != null ? ' ${nocAlter(alter)}' : ''}';
    final hinweise = [for (final h in _liste(s['hinweise'])) (text: _t(h['text']), stufe: _t(h['stufe']))];
    return (
      lampe: nocAmpel(s['ampel']),
      name: _t(s['id']),
      zeit: zeit,
      zeilen: [ort, if (was.isNotEmpty) was],
      // «aus»/«still» stehen schon rechts in der Zeit – nicht noch einmal als Etikett
      etiketten: [for (final h in hinweise) if (!_schonInDerZeit.hasMatch(h.text)) h],
      titel: [ort, was, for (final h in hinweise) h.text].where((x) => x.isNotEmpty).join('\n'),
    );
  }
}

/// Antwort von GET /api/isp/noc/fernwartung (adb-Tunnel der geteilten Telefone).
class NocFernwartung {
  NocFernwartung(Map<String, dynamic> j)
      : eingerichtet = j['eingerichtet'] == true,
        zentrale = j['zentrale'] == true,
        _s = _objekt(j['zusammenfassung']),
        karten = [
          for (final t in _liste(j['telefone']))
            (
              lampe: nocAmpel(t['ampel']),
              name: _t(t['ext']),
              zeit: _t(t['kontakt']),
              zeilen: [_t(t['name'])],
              etiketten: [
                for (final h in (t['hinweise'] as List? ?? const [])) (text: _t(h), stufe: t['ampel'] == 'rot' ? 'rot' : (t['ampel'] == 'blau' ? 'info' : 'gelb'))
              ],
              titel: [_t(t['name']), for (final h in (t['hinweise'] as List? ?? const [])) _t(h)].join('\n'),
            )
        ];

  final bool eingerichtet, zentrale;
  final Map<String, dynamic> _s;
  final List<NocKartenDaten> karten;

  NocLampe get lampe => nocAmpel(_s['ampel']);

  /// «· 3 bereit · 1 in Sitzung · 1 rot»; leer, solange die Zentrale nicht eingerichtet ist.
  String get kopf => !eingerichtet
      ? ''
      : '${zentrale ? '' : '· Zentrale nicht erreichbar · '}· ${_z(_s['gruen'])} bereit'
          '${_z(_s['blau']) > 0 ? ' · ${_z(_s['blau'])} in Sitzung' : ''}${_z(_s['rot']) > 0 ? ' · ${_z(_s['rot'])} rot' : ''}${_z(_s['gelb']) > 0 ? ' · ${_z(_s['gelb'])} gelb' : ''}';
}

/// Eine App im Android-Dauertest.
typedef NocApp = ({String kennung, bool schirmbild, NocKartenDaten karte});

/// Antwort von GET /api/isp/noc/android-dauertest.
class NocApps {
  NocApps(Map<String, dynamic> j)
      : lampe = nocAmpel(j['ampel']),
        _gruen = _z(j['gruen']),
        _rot = _z(j['rot']),
        _letzterLauf = DateTime.tryParse(_t(j['letzter_lauf']))?.toLocal(),
        apps = [for (final a in _liste(j['apps'])) _app(a)];

  final NocLampe lampe;
  final int _gruen, _rot;
  final DateTime? _letzterLauf;
  final List<NocApp> apps;

  /// «· 9 grün · 1 rot · letzter Lauf 03:12»; leer ohne Lauf.
  String get kopf {
    if (apps.isEmpty) return '';
    final l = _letzterLauf;
    final uhr = l == null ? '—' : '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
    return '· $_gruen grün${_rot > 0 ? ' · $_rot rot' : ''} · letzter Lauf $uhr';
  }

  static NocApp _app(Map<String, dynamic> a) {
    final ok = a['ok'] == true;
    final grund = _t(a['grund']);
    final was = [_t(a['version']), if (a['dauer_s'] != null) '${_z(a['dauer_s'])} s'].where((x) => x.isNotEmpty).join(' · ');
    return (
      kennung: _t(a['kennung']),
      schirmbild: a['schirmbild'] == true,
      karte: (
        // grau = letzter Lauf älter als 26 h (läuft einmal pro Nacht)
        lampe: a['veraltet'] == true ? NocLampe.grau : (ok ? NocLampe.gruen : NocLampe.rot),
        name: _t(a['name']),
        zeit: nocAlter(_zn(a['alter_min'])),
        zeilen: [was.isEmpty ? '—' : was, if (!ok && grund.isNotEmpty) grund],
        etiketten: const [],
        titel: [_t(a['name']), _t(a['paket']), grund].where((x) => x.isNotEmpty).join('\n'),
      ),
    );
  }
}

extension TechnikNocGeraeteApi on IspApi {
  Future<NocStationen> tkNocStationen() async => NocStationen(await api.objekt('/api/isp/noc/stationen'));

  Future<NocFernwartung> tkNocFernwartung() async => NocFernwartung(await api.objekt('/api/isp/noc/fernwartung'));

  Future<NocApps> tkNocApps() async => NocApps(await api.objekt('/api/isp/noc/android-dauertest'));

  /// Schirmbild einer App aus dem Dauertest. Die App liest nur JSON, darum `?als=json`
  /// ({kennung, typ, daten: base64}); nichts wird aufbewahrt.
  Future<Uint8List> tkNocSchirmbild(String kennung) async {
    final j = await api.objekt('/api/isp/noc/android-dauertest/${Uri.encodeComponent(kennung)}/schirmbild?als=json');
    final daten = j['daten'];
    if (j['typ'] != 'image/png' || daten is! String || daten.isEmpty) throw const FormatException('Der Server hat kein Schirmbild geliefert.');
    return base64Decode(daten);
  }
}
