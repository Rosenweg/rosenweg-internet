// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: NOC-Lagebild, Teil 3a – Server: Proxmox-Cluster und Backup-Server (PBS)
// (js/noc-cockpit.js: malServer, pveKacheln, pbsKacheln). Alles kommt aus den Daten –
// Knotenzahl, Platten und Jobs stehen nicht fest.
import 'daten.dart';
import 'daten_technik_noc.dart';
import 'daten_technik_noc_geraete.dart';

int _z(Object? w) => w is int ? w : (w is num ? w.round() : int.tryParse('${w ?? ''}') ?? 0);
num? _n(Object? w) => w is num ? w : num.tryParse('${w ?? ''}');
String _t(Object? w) => w?.toString().trim() ?? '';
String _oder(Object? w, String sonst) => w == null || _t(w).isEmpty ? sonst : _t(w);
List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
List<String> _texte(Object? w) => [for (final x in (w as List? ?? const [])) _t(x)];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Grösse wie im Web (Tausender-Schritte): «—», «512 B», «1.5 GB», «120 TB».
String nocBytes(num? b) {
  if (b == null) return '—';
  const u = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1000 && i < u.length - 1) {
    v /= 1000;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} ${u[i]}';
}

/// Stunden kurz: «—», «36 h», «3 T».
String nocStunden(num? h) => h == null ? '—' : (h < 48 ? '${h.round()} h' : '${(h / 24).round()} T');

/// Zeile mit Balken in Ampelfarbe; [prozent] null = ohne Balken.
typedef NocBalkenZeile = ({String name, String wert, num? prozent, NocLampe lampe, String titel});

/// Eine Kachel, ganz aus Daten: Kopf mit Lampe, grosse Zahl, Balken, leise Zeilen, Etiketten, Punkte.
class NocKachelDaten {
  const NocKachelDaten({
    required this.titel,
    this.lampe,
    this.rechts = '',
    this.gross = '',
    this.grossLampe,
    this.grossZusatz = '',
    this.balken = const [],
    this.leise = const [],
    this.etiketten = const [],
    this.punkte = const [],
    this.breit = false,
    this.hinweis = '',
  });

  final String titel, rechts, gross, grossZusatz, hinweis;
  final NocLampe? lampe, grossLampe;
  final List<NocBalkenZeile> balken;
  final List<String> leise;

  /// [NocEtikett.stufe] 'stumm' = blass, färbt die Ampel nicht.
  final List<NocEtikett> etiketten;
  final List<NocPunkt> punkte;
  final bool breit;
}

NocKachelDaten _nichtEingerichtet(Map<String, dynamic> teil) =>
    NocKachelDaten(titel: 'nicht eingerichtet', breit: true, leise: ['In /opt/rosenweg-core/.env fehlt: ${_texte(teil['fehlt']).join(', ')}']);

/// Ein Teil der Server-Antwort (Proxmox bzw. PBS): Lampe, Kopfzeile und Kacheln.
typedef NocServerTeil = ({NocLampe lampe, String kopf, List<NocKachelDaten> kacheln});

/// Proxmox-Cluster: je Knoten eine Kachel, dann Ceph, SSD-Abnutzung, HA und Gäste.
NocServerTeil nocPve(Map<String, dynamic> p) {
  if (p['eingerichtet'] == false) return (lampe: NocLampe.grau, kopf: '', kacheln: [_nichtEingerichtet(p)]);
  final lampe = nocAmpel(p['ampel']);
  if (_t(p['fehler']).isNotEmpty) return (lampe: lampe, kopf: '', kacheln: [NocKachelDaten(titel: 'Proxmox nicht lesbar', breit: true, leise: [_t(p['fehler'])])]);
  final q = _objekt(p['quorum']), h = _objekt(p['ha']);
  final kopf = '· Quorum ${q['quorate'] == true ? 'OK' : (q['quorate'] == false ? 'VERLOREN' : '?')} · ${_oder(q['online'], '?')}/${_oder(q['knoten'], '?')} Knoten'
      '${_t(h['master']).isEmpty ? '' : ' · HA-Master ${_t(h['master'])}'}';
  final k = <NocKachelDaten>[];
  for (final n in _liste(p['knoten'])) {
    final gruende = _texte(n['gruende']);
    final online = n['online'] == true;
    final cpu = _n(n['cpu']) ?? 0, ram = _n(n['ram']) ?? 0;
    k.add(NocKachelDaten(
      titel: _t(n['name']),
      lampe: nocAmpel(n['ampel']),
      rechts: online ? (gruende.isEmpty ? 'in Betrieb' : gruende.first) : 'NICHT ERREICHBAR',
      hinweis: gruende.join(' · '),
      gross: online ? '' : 'AUSFALL',
      grossLampe: online ? null : NocLampe.rot,
      balken: online
          ? [
              (name: 'CPU', wert: '$cpu %', prozent: cpu, lampe: cpu >= 90 ? NocLampe.gelb : NocLampe.gruen, titel: ''),
              (name: 'RAM', wert: '$ram % von ${nocBytes(_n(n['ram_gesamt']))}', prozent: ram, lampe: ram >= 90 ? NocLampe.gelb : NocLampe.gruen, titel: ''),
            ]
          : const [],
      leise: online
          ? [
              'Last ${_oder(n['last'], '—')} / ${_oder(n['kerne'], '?')} · läuft seit ${nocLaufzeit(_n(n['uptime_s']))}',
              'HA ${_oder(n['ha_lrm'], '—')} · ${_z(n['gaeste_laufend'])}/${_z(n['gaeste_gesamt'])} Gäste',
            ]
          : const [],
    ));
  }
  final c = _objekt(p['ceph']), osd = _objekt(c['osd']);
  k.add(NocKachelDaten(
    titel: 'Ceph',
    lampe: nocAmpel(c['ampel']),
    gross: _t(c['status']).isEmpty ? '—' : _t(c['status']).replaceFirst('HEALTH_', ''),
    grossLampe: nocAmpel(c['ampel']),
    leise: [
      if (c['osd'] is Map)
        'OSD ${_oder(osd['up'], '?')}/${_oder(osd['gesamt'], '?')} in Betrieb · ${_oder(c['belegt_prozent'], '—')} % belegt (${nocBytes(_n(c['belegt_bytes']))} / ${nocBytes(_n(c['gesamt_bytes']))})',
    ],
    etiketten: [
      for (final x in _liste(c['pruefungen']))
        (text: '${_oder(x['text'], _t(x['name']))}${x['stumm'] == true ? ' · stumm' : ''}', stufe: x['stumm'] == true ? 'stumm' : (x['stufe'] == 'rot' ? 'rot' : 'gelb'))
    ],
  ));
  final ssd = _liste(p['ssd']);
  k.add(NocKachelDaten(
    titel: 'SSD-Abnutzung (SMART „Percentage Used“)',
    lampe: nocAmpel(p['ssd_ampel']),
    breit: true,
    balken: [
      for (final d in ssd)
        (
          name: '${_t(d['knoten'])} · ${_t(d['geraet'])}${d['osd'] == true ? ' · osd.${_t(d['osd_id'])}' : ''}',
          wert: d['verbraucht'] == null ? (d['gesund'] == false ? 'SMART!' : '—') : '${_t(d['verbraucht'])} %',
          prozent: _n(d['verbraucht']) ?? 0,
          lampe: nocAmpel(d['ampel']),
          titel: [_t(d['modell']), ..._texte(d['gruende'])].where((x) => x.isNotEmpty).join(' · '),
        )
    ],
    leise: [if (ssd.isEmpty) 'keine Angaben'],
  ));
  final wandernd = _z(h['wandernd']), stopped = _z(h['stopped']);
  k.add(NocKachelDaten(
    titel: 'HA',
    lampe: nocAmpel(h['ampel']),
    hinweis: _texte(h['gruende']).join(' · '),
    gross: _oder(h['started'], '—'),
    grossZusatz: '/ ${_z(h['dienste'])} started',
    leise: ['Master ${_oder(h['master'], '—')}${wandernd > 0 ? ' · $wandernd wandern' : ''}${stopped > 0 ? ' · $stopped gestoppt' : ''}'],
    etiketten: [for (final f in _liste(h['fehler'])) (text: '${_oder(f['sid'], 'Gast')} ${_t(f['zustand'])}', stufe: 'rot')],
  ));
  final g = _objekt(p['gaeste']);
  final soll = _liste(g['soll_laufen']);
  k.add(NocKachelDaten(
    titel: 'Gäste',
    lampe: nocAmpel(g['ampel']),
    gross: _oder(g['laufend'], '—'),
    grossZusatz: '/ ${_z(g['gesamt'])} laufen',
    leise: [soll.isNotEmpty ? 'Autostart, aber aus:' : '${_z(g['gestoppt'])} gestoppt, keiner mit Autostart'],
    etiketten: [for (final x in soll) (text: [_t(x['vmid']), _t(x['name'])].where((s) => s.isNotEmpty).join(' '), stufe: 'gelb')],
  ));
  return (lampe: lampe, kopf: kopf, kacheln: k);
}

String _uhr(String iso, {bool mitTag = false}) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  String z(int n) => n.toString().padLeft(2, '0');
  return '${mitTag ? '${z(d.day)}.${z(d.month)}.${d.year} ' : ''}${z(d.hour)}:${z(d.minute)}';
}

/// Backup-Server: je Datastore eine Kachel, dann Sicherungen je Gast, Jobs und Fehlschläge der letzten 24 h.
/// [sicherungStunden] ist die Schwelle des Servers (ohne Angabe 36).
NocServerTeil nocPbs(Map<String, dynamic> b, {Object? sicherungStunden}) {
  if (b['eingerichtet'] == false) return (lampe: NocLampe.grau, kopf: '', kacheln: [_nichtEingerichtet(b)]);
  final lampe = nocAmpel(b['ampel']);
  if (_t(b['fehler']).isNotEmpty) return (lampe: lampe, kopf: '', kacheln: [NocKachelDaten(titel: 'PBS nicht lesbar', breit: true, leise: [_t(b['fehler'])])]);
  final grenze = _oder(sicherungStunden, '36');
  final k = <NocKachelDaten>[];
  for (final d in _liste(b['datastores'])) {
    final tage = _n(d['tage_bis_voll']);
    k.add(NocKachelDaten(
      titel: 'Datenspeicher ${_t(d['name'])}',
      lampe: nocAmpel(d['ampel']),
      hinweis: _texte(d['gruende']).join(' · '),
      gross: '${_oder(d['belegt_prozent'], '—')}%',
      grossLampe: nocAmpel(d['ampel']),
      balken: [(name: '${nocBytes(_n(d['belegt_bytes']))} von ${nocBytes(_n(d['gesamt_bytes']))}', wert: '', prozent: _n(d['belegt_prozent']) ?? 0, lampe: nocAmpel(d['ampel']), titel: '')],
      leise: [tage != null && tage >= 0 ? 'voll in ~$tage Tagen' : 'kein Ende absehbar'],
    ));
  }
  final s = _objekt(b['sicherungen']);
  final zuAlt = _liste(s['zu_alt']), ohne = _liste(s['ohne']);
  String gast(Map<String, dynamic> x) => [_t(x['gast']), _t(x['name'])].where((t) => t.isNotEmpty).join(' ');
  k.add(NocKachelDaten(
    titel: 'Sicherungen je Gast',
    lampe: nocAmpel(s['ampel']),
    gross: _oder(s['gaeste'], '—'),
    grossZusatz: 'Gäste · jüngste ${nocStunden(_n(s['juengste_stunden']))}',
    leise: [
      '${zuAlt.isNotEmpty ? '${zuAlt.length} älter als $grenze h' : 'alle jünger als $grenze h'}${ohne.isNotEmpty ? ' · ${ohne.length} ohne Sicherung' : ''}',
      if (ohne.isNotEmpty) 'ohne: ${ohne.take(6).map((x) => _oder(x['name'], _t(x['gast']))).join(', ')}${ohne.length > 6 ? ' …' : ''}',
    ],
    etiketten: [for (final x in zuAlt) (text: '${gast(x)} · ${_t(x['grund'])}', stufe: 'gelb')],
  ));
  final jobs = _liste(b['jobs']);
  final jobLampe = jobs.any((j) => j['ampel'] == 'rot') ? NocLampe.rot : (jobs.any((j) => j['ampel'] == 'gelb') ? NocLampe.gelb : (jobs.isNotEmpty ? NocLampe.gruen : NocLampe.grau));
  k.add(NocKachelDaten(
    titel: 'Jobs · GC · Prüfung · Aufräumen',
    lampe: jobLampe,
    punkte: [
      for (final j in jobs)
        (
          lampe: nocAmpel(j['ampel']),
          text: '${_t(j['art'])}${_t(j['ns']).isNotEmpty && j['ns'] != '(Wurzel)' ? ' ${_t(j['ns'])}' : ''}',
          titel: '${_t(j['zustand'])}${_t(j['zuletzt']).isEmpty ? '' : ' · zuletzt ${_uhr(_t(j['zuletzt']), mitTag: true)}'}',
        )
    ],
    leise: [if (jobs.isEmpty) 'keine Jobs'],
  ));
  final f = _liste(b['fehlgeschlagen']);
  String kurz(String s) => s.length > 40 ? s.substring(0, 40) : s;
  k.add(NocKachelDaten(
    titel: 'Fehlgeschlagen · 24 h',
    lampe: f.isEmpty ? NocLampe.gruen : NocLampe.gelb,
    gross: '${f.length}',
    grossLampe: f.isEmpty ? NocLampe.gruen : NocLampe.gelb,
    leise: [
      for (final x in f.take(5))
        '${_t(x['art'])}${_t(x['ziel']).isEmpty ? '' : ' ${_t(x['ziel'])}'}${_t(x['zeit']).isEmpty ? '' : ' · ${_uhr(_t(x['zeit']))}'}${_t(x['text']).isEmpty ? '' : ' · ${kurz(_t(x['text']))}'}'
    ],
  ));
  return (lampe: lampe, kopf: '', kacheln: k);
}

/// Antwort von GET /api/isp/noc/server.
typedef NocServer = ({NocServerTeil pve, NocServerTeil pbs});

extension TechnikNocServerApi on IspApi {
  Future<NocServer> tkNocServer() async {
    final j = await api.objekt('/api/isp/noc/server');
    return (pve: nocPve(_objekt(j['pve'])), pbs: nocPbs(_objekt(j['pbs']), sicherungStunden: _objekt(j['schwellen'])['sicherungStunden']));
  }
}
