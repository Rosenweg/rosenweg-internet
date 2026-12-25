// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: NOC-Lagebild, Teil 3b – Runner (GitHub Actions) und die Unterseite «Actions-Läufe»
// (js/noc-cockpit.js: malRunner, malGithub; noc-actions.html, js/noc-actions.js).
// Quelle ist der Bericht des Runner-Wächters – die App hat keinen eigenen GitHub-Zugang.
import 'daten.dart';
import 'daten_technik_noc.dart';
import 'daten_technik_noc_geraete.dart';

int _z(Object? w) => w is int ? w : (w is num ? w.round() : int.tryParse('${w ?? ''}') ?? 0);
num? _n(Object? w) => w is num ? w : (w == null ? null : num.tryParse('$w'));
String _t(Object? w) => w?.toString().trim() ?? '';
List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
List<String> _texte(Object? w) => [for (final x in (w as List? ?? const [])) _t(x)];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};
String _kurz(Object? repo) => _t(repo).replaceFirst(RegExp(r'^rosenweg-'), '');
String? _url(Object? w) => _t(w).startsWith('https://') ? _t(w) : null;
String _verbunden(Iterable<String> teile, [String mit = ' · ']) => teile.where((s) => s.isNotEmpty).join(mit);

/// Dauer im Lagebild: «—», «45 s», «12 min».
String nocDauer(num? sek) => sek == null ? '—' : (sek < 90 ? '${sek.round()} s' : '${(sek / 60).round()} min');

/// Dauer auf der Actions-Seite: «—», «45 s», «12 min», «3 h 05», «4 T».
String nocDauerLang(num? sek) {
  if (sek == null || sek.isNaN || sek.isInfinite) return '—';
  final s = sek < 0 ? 0 : sek.round();
  if (s < 90) return '$s s';
  final m = (s / 60).round();
  if (m < 120) return '$m min';
  final h = m ~/ 60;
  if (h < 48) return '$h h ${(m % 60).toString().padLeft(2, '0')}';
  return '${(h / 24).round()} T';
}

/// Speicher: «—», «512 MB», «3.5 GB» (Zweierpotenzen, wie im Web).
String nocMb(num? b) => b == null ? '—' : (b >= 1073741824 ? '${(b / 1073741824).toStringAsFixed(1)} GB' : '${(b / 1048576).round()} MB');

/// Uhrzeit «HH:MM» (Ortszeit); leer ohne Angabe.
String nocUhr(Object? iso) {
  final d = DateTime.tryParse(_t(iso))?.toLocal();
  return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String _jobName(Map<String, dynamic> j) => _verbunden([_kurz(j['repo']), _t(j['workflow']), _t(j['job'])]);
String _jobWo(Map<String, dynamic> j) => j['pr'] != null ? 'PR #${_t(j['pr'])}' : _t(j['branch']);

/// Karte eines Runners oder eines GitHub-Jobs; [url] öffnet den Lauf auf GitHub, [prozent] ist der Fortschritt.
typedef NocRunnerKarte = ({NocKartenDaten karte, String? url, num? prozent});

/// Zeile in «Warteschlange», «Letzte Jobs» oder «offene Läufe»: links Text und Ort, rechts Ergebnis und Zeit.
typedef NocLaufZeile = ({String text, String wo, String ergebnis, NocLampe? ergebnisLampe, String rechts, String? url});

const _ergebnis = {
  'success': ('ok', NocLampe.gruen),
  'failure': ('Fehler', NocLampe.rot),
  'cancelled': ('abgebrochen', NocLampe.grau),
  'timed_out': ('Zeit um', NocLampe.rot),
  'skipped': ('übersprungen', NocLampe.grau),
};
const _osName = {'linux': 'Ubuntu', 'windows': 'Windows', 'macos': 'macOS'};

/// Antwort von GET /api/isp/noc/runner.
class NocRunner {
  NocRunner(this._d);
  final Map<String, dynamic> _d;

  NocLampe get lampe => nocAmpel(_d['ampel']);
  String get kopf => _d['wartend'] == null ? '' : '· ${_z(_d['wartend'])} Job(s) warten';
  String get warnungen => _texte(_d['warnungen']).join(' · ');

  /// Eine Karte je eigenem Runner; rot = soll laufen, ist offline.
  List<NocRunnerKarte> get runner => [for (final r in _liste(_d['runner'])) _runnerKarte(r)];

  static NocRunnerKarte _runnerKarte(Map<String, dynamic> r) {
    final zustand = _t(r['zustand']);
    final j = r['job'] is Map<String, dynamic> ? r['job'] as Map<String, dynamic> : null;
    final zeilen = <String>[
      _verbunden([_t(r['art']), _t(r['knoten']), _t(r['ct']), r['online'] == true ? 'erreichbar' : 'nicht erreichbar'])
    ];
    num? prozent;
    if (j != null) {
      final wo = _verbunden([_t(j['repo']), _t(j['workflow']), _t(j['job'])]);
      zeilen.add(wo.isEmpty ? 'Job' : wo);
      final was = _verbunden([_t(j['branch']), if (j['pr'] != null) 'PR #${_t(j['pr'])}', if (_t(j['seit']).isNotEmpty) 'seit ${nocUhr(j['seit'])}']);
      if (was.isNotEmpty) zeilen.add(was);
      prozent = _n(j['prozent']);
      if (prozent != null) {
        zeilen.add('${_t(j['prozent'])} %${j['rest_s'] != null ? ' · noch ~${nocDauer(_n(j['rest_s']))}' : ''} · ${nocDauer(_n(j['laufzeit_s']))}');
      } else if (j['laufzeit_s'] != null) {
        zeilen.add('läuft ${nocDauer(_n(j['laufzeit_s']))}');
      }
      if (_t(j['schritt']).isNotEmpty) {
        zeilen.add('Schritt ${j['schritte_fertig'] != null ? '${_z(j['schritte_fertig']) + 1}/${_t(j['schritte_gesamt'])}: ' : ''}${_t(j['schritt'])}');
      }
    } else if (zustand == 'busy') {
      zeilen.add('Job läuft (Angaben folgen)');
    }
    final vm = r['vm'] is Map<String, dynamic> ? r['vm'] as Map<String, dynamic> : null;
    if (r['art'] == 'windows' && vm != null) {
      final cpu = _n(vm['cpu']);
      zeilen.add('CPU ${cpu != null ? (cpu * 100).round() : '—'} % · RAM ${nocMb(_n(vm['ram']))}/${nocMb(_n(vm['ram_gesamt']))}');
    } else if (r['dienst_ram_b'] != null || r['dienst_cpu_pct'] != null) {
      zeilen.add('Runner: CPU ${r['dienst_cpu_pct'] != null ? '${_t(r['dienst_cpu_pct'])} %' : '—'} · RAM ${nocMb(_n(r['dienst_ram_b']))}');
    }
    return (
      karte: (
        lampe: nocAmpel(r['ampel']),
        name: _kurz(r['name']),
        zeit: const {'busy': 'Job', 'idle': 'frei', 'startet': 'startet', 'aus': 'aus'}[zustand] ?? zustand,
        zeilen: zeilen,
        etiketten: const <NocEtikett>[],
        titel: _t(r['name']),
      ),
      url: _url(j?['url']),
      prozent: prozent,
    );
  }

  Map<String, dynamic>? get _github => _d['github'] is Map<String, dynamic> ? _d['github'] as Map<String, dynamic> : null;
  List<Map<String, dynamic>> get _offen => _liste(_d['offen']);

  /// GitHub-eigene Runner: laufende Jobs, dann «Job» ohne Angaben, dann die freien Plätze.
  List<NocRunnerKarte> get github {
    final g = _github;
    final laufend = g == null ? const <Map<String, dynamic>>[] : _liste(g['laufend']);
    final ohneDetail = g != null ? 0 : _offen.fold<int>(0, (s, o) => s + _z(o['github']) + _z(o['mac']));
    final max = g != null && _z(g['max']) > 0 ? _z(g['max']) : 20;
    NocRunnerKarte leer(String text) => (karte: (lampe: NocLampe.grau, name: 'GitHub', zeit: text, zeilen: const <String>[], etiketten: const <NocEtikett>[], titel: ''), url: null, prozent: null);
    return [
      for (final j in laufend)
        (
          karte: (
            lampe: NocLampe.gruen,
            name: _osName[_t(j['os'])] ?? 'GitHub',
            zeit: nocDauer(_n(j['laufzeit_s'])),
            zeilen: [
              () {
                final name = _verbunden([_kurz(j['repo']), _t(j['workflow'])]);
                return name.isEmpty ? 'Job' : name;
              }(),
              if (_t(j['job']).isNotEmpty) _t(j['job']),
              if (_t(j['branch']).isNotEmpty) _t(j['branch']),
            ],
            etiketten: const <NocEtikett>[],
            titel: _t(j['runner']).isEmpty ? 'GitHub' : _t(j['runner']),
          ),
          url: _url(j['url']),
          prozent: null,
        ),
      for (var i = 0; i < ohneDetail; i++) leer('Job'),
      for (var i = laufend.length + ohneDetail; i < max; i++) leer('frei'),
    ];
  }

  /// «GitHub-Runner · 3/20 belegt · 2 wartend (ältester 4 min)».
  String get githubKopf {
    final g = _github;
    final belegt = github.where((k) => k.karte.zeit != 'frei').length;
    final max = g != null && _z(g['max']) > 0 ? _z(g['max']) : 20;
    final wartend = g == null ? 0 : _z(g['wartend']);
    return 'GitHub-Runner · $belegt/$max belegt'
        '${wartend > 0 ? ' · $wartend wartend${g!['aeltester_wartend_s'] != null && _n(g['aeltester_wartend_s']) != 0 ? ' (ältester ${nocDauer(_n(g['aeltester_wartend_s']))})' : ''}' : ''}';
  }

  String get githubStand => _github != null ? 'live' : 'ohne Live-Stand';

  /// Zustand des Wächters, letzter Schaltvorgang, Stau, Release-Warteschlange und Last der Container.
  List<String> get fuss {
    final w = _objekt(_d['waechter']), sch = _objekt(_d['letzter_schaltvorgang']);
    final zustand = const {'ok': 'läuft', 'still': 'still', 'fehler': 'Fehler', 'nie': 'nie gemeldet'}[_t(w['zustand'])] ?? '—';
    final zeilen = [
      'Wächter: $zustand${w['alter_min'] != null ? ' (${nocAlter(_z(w['alter_min']))})' : ''}${w['trocken'] == true ? ' · Trockenlauf' : ''}'
          '${_t(sch['text']).isNotEmpty ? ' · zuletzt: ${_t(sch['text'])}${_t(sch['zeit']).isNotEmpty ? ' (${nocUhr(sch['zeit'])})' : ''}' : ''}'
    ];
    final stau = _objekt(_d['stau']);
    if (stau['aktiv'] == true) {
      zeilen.add('STAU: ${_z(stau['lange'])} Jobs warten länger als ${_z(stau['grenze_min'])} Min (insgesamt ${_z(stau['wartend'])}, ältester ${((_n(stau['aeltester_s']) ?? 0) / 60).round()} Min)');
    }
    if (_d['release'] is Map) {
      final rl = _objekt(_d['release']);
      String eintrag(Map<String, dynamic> x) => '${_kurz(x['repo'])} ${_t(x['tag'])}';
      String oder(String s) => s.isEmpty ? '—' : s;
      final lauf = oder(_liste(rl['laeuft']).map((x) => '${eintrag(x)}${_z(x['versuche']) > 0 ? ' (2. Versuch)' : ''}').join(', '));
      final wart = oder(_liste(rl['wartend']).map(eintrag).join(', '));
      final letzte = rl['letzte'] is Map ? '${eintrag(_objekt(rl['letzte']))} ${_t(_objekt(rl['letzte'])['ergebnis'])}' : '—';
      final skip = _liste(rl['uebersprungen']);
      zeilen.add('Release-Warteschlange${rl['aktiv'] == true ? '' : ' (aus)'}: läuft: $lauf · wartend: $wart · letzte: $letzte'
          '${skip.isEmpty ? '' : ' · übersprungen: ${skip.map(eintrag).join(', ')}'}');
    }
    final cts = _liste(_d['cts']).map((c) {
      final gesamt = _n(c['ram_gesamt_b']), frei = _n(c['ram_frei_b']);
      return 'CT ${_t(c['ct'])} (${_t(c['knoten'])}): Last ${_n(c['last'])?.toStringAsFixed(1) ?? '—'}/${_t(c['kerne']).isEmpty ? '—' : _t(c['kerne'])}'
          ', RAM ${gesamt != null && frei != null ? '${nocMb(gesamt - frei)}/${nocMb(gesamt)}' : '—'}';
    }).join(' · ');
    if (cts.isNotEmpty) zeilen.add(cts);
    return zeilen;
  }

  String get warteschlangeKopf => 'Warteschlange eigene Runner${_d['wartend'] != null ? ' · ${_z(_d['wartend'])}' : ''}';
  List<NocLaufZeile> get warteschlange =>
      [for (final q in _liste(_d['warteschlange'])) (text: _jobName(q), wo: _jobWo(q), ergebnis: '', ergebnisLampe: null, rechts: nocDauer(_n(q['wartezeit_s'])), url: _url(q['url']))];

  /// Die letzten zehn Jobs der eigenen Runner.
  List<NocLaufZeile> get letzteJobs => [
        for (final x in _liste(_d['letzte_jobs']).take(10))
          (
            text: '${_kurz(x['runner'])} · ${_jobName(x)}',
            wo: _jobWo(x),
            ergebnis: _ergebnis[_t(x['ergebnis'])]?.$1 ?? (_t(x['ergebnis']).isEmpty ? '—' : _t(x['ergebnis'])),
            ergebnisLampe: _ergebnis[_t(x['ergebnis'])]?.$2 ?? NocLampe.grau,
            rechts: '${nocDauer(_n(x['dauer_s']))}${_t(x['ende']).isEmpty ? '' : ' · ${nocUhr(x['ende'])}'}',
            url: _url(x['url']),
          )
      ];

  /// Kachel «Actions · offene Läufe»: Zahl und Zusammenfassung.
  int get offenAnzahl => _offen.length;
  String get offenText {
    final lauf = _offen.where((o) => o['status'] == 'in_progress').length;
    int summe(String k) => _offen.fold<int>(0, (s, o) => s + _z(o[k]));
    return '$lauf laufend · ${_offen.length - lauf} wartend · Jobs ${summe('eigen')} eigen, ${summe('github')} GitHub, ${summe('mac')} macOS · ${summe('wartend')} wartend';
  }

  /// Die ersten acht offenen Läufe; [offenWeitere] sagt, wie viele fehlen.
  List<NocLaufZeile> get offen => [
        for (final o in _offen.take(8))
          (
            text: _t(o['repo']).isEmpty ? _t(o['status']) : '${_kurz(o['repo'])} · ${_t(o['workflow'])}${o['pr'] != null ? ' #${_t(o['pr'])}' : (_t(o['branch']).isEmpty ? '' : ' (${_t(o['branch'])})')}',
            wo: '',
            ergebnis: _z(o['wartend']) > 0 ? '${_z(o['wartend'])} wartend' : '',
            ergebnisLampe: NocLampe.gelb,
            rechts: _verbunden([
              () {
                final wo = _verbunden([if (_z(o['eigen']) > 0) '${_z(o['eigen'])} eigen', if (_z(o['github']) > 0) '${_z(o['github'])} GitHub', if (_z(o['mac']) > 0) '${_z(o['mac'])} macOS'], ', ');
                return wo.isEmpty && _z(o['wartend']) == 0 ? '—' : wo;
              }(),
              '${_z(o['fertig'])}/${_z(o['gesamt'])}',
              nocDauer(_n(o['alter_s'])),
            ]),
            url: _url(o['url']),
          )
      ];
  int get offenWeitere => _offen.length > 8 ? _offen.length - 8 : 0;
}

const _status = {
  'in_progress': ('läuft', NocLampe.gruen),
  'queued': ('in Warteschlange', NocLampe.gelb),
  'waiting': ('wartet auf Freigabe', NocLampe.blau),
  'pending': ('wartet (nur einer gleichzeitig)', NocLampe.blau),
  'requested': ('angefragt', NocLampe.gelb),
};
const _ereignis = {
  'push': 'Push',
  'pull_request': 'PR',
  'pull_request_target': 'PR (Ziel)',
  'workflow_dispatch': 'von Hand / Wächter',
  'schedule': 'Zeitplan',
  'workflow_run': 'nach Lauf',
  'workflow_call': 'Aufruf',
  'release': 'Release',
  'repository_dispatch': 'Auslöser',
  'merge_group': 'Merge-Queue',
  'dynamic': 'GitHub',
  'create': 'Erstellt',
};
const _art = {'eigen': 'eigen', 'github': 'GitHub', 'macos': 'macOS'};

/// Ein Lauf auf der Actions-Seite.
typedef NocLauf = ({String kopf, String? url, String ref, String status, NocLampe statusLampe, String jobs, List<String> arten, String dauer, String titel, String suche});

/// Eintrag der Release-Warteschlange.
typedef NocRelease = ({String text, String rechts, String? url});

/// Antwort von GET /api/isp/noc/actions; [empfangen] ist der Zeitpunkt des Abrufs.
class NocActions {
  NocActions(this._d, {DateTime? empfangen}) : _empfangen = empfangen ?? DateTime.now();
  final Map<String, dynamic> _d;
  final DateTime _empfangen;

  Map<String, dynamic> get _s => _objekt(_d['summen']);
  NocLampe get lampe => switch (_t(_d['ampel'])) { 'gruen' => NocLampe.gruen, 'rot' => NocLampe.rot, _ => NocLampe.grau };

  /// «Stand 14:03:22 · Wächter läuft» bzw. «kein Bericht».
  String get stand {
    final z = DateTime.tryParse(_t(_d['zeit']))?.toLocal();
    String zz(int n) => n.toString().padLeft(2, '0');
    final w = const {'ok': 'Wächter läuft', 'still': 'Wächter still', 'fehler': 'Wächter meldet Fehler', 'nie': 'Wächter hat nie gemeldet'}[_t(_objekt(_d['waechter'])['zustand'])] ?? '';
    return '${z == null ? 'kein Bericht' : 'Stand ${zz(z.hour)}:${zz(z.minute)}:${zz(z.second)}'}${w.isEmpty ? '' : ' · $w'}';
  }

  String get warnungen => _texte(_d['warnungen']).join(' · ');
  String get fuss {
    final st = _objekt(_d['stau']);
    return st['aktiv'] == true ? 'STAU: ${_z(st['lange'])} Jobs warten länger als ${_z(st['grenze_min'])} Min' : '';
  }

  String get laufend => _s['laufend'] == null ? '—' : '${_z(_s['laufend'])}';
  String get laufendLeise => '${_z(_s['laeufe'])} offene Läufe${_d['abgeschnitten'] == true ? ' (gekürzt)' : ''}';
  String get wartend => _s['wartend'] == null ? '—' : '${_z(_s['wartend'])}';
  String get wartendLeise {
    final st = _objekt(_s['status']);
    final t = [for (final k in const ['queued', 'waiting', 'pending', 'requested']) if (_z(st[k]) > 0) '${_z(st[k])} ${_status[k]!.$1}'].join(' · ');
    return t.isEmpty ? 'nichts wartet' : t;
  }

  String get jobs => '${_z(_s['jobs_eigen']) + _z(_s['jobs_github']) + _z(_s['jobs_mac'])}';
  String get jobsLeise => '${_z(_s['jobs_eigen'])} eigen · ${_z(_s['jobs_github'])} GitHub · ${_z(_s['jobs_mac'])} macOS · ${_z(_s['jobs_wartend'])} Jobs wartend';

  /// Sekunden seit [iso]; ohne Zeitstempel das gemeldete Alter plus die Zeit seit dem Bericht.
  num? _seit(Object? iso, Object? alterS, DateTime jetzt) {
    final t = DateTime.tryParse(_t(iso));
    if (t != null) return jetzt.difference(t).inMilliseconds / 1000;
    final a = _n(alterS);
    if (a == null) return null;
    final bericht = DateTime.tryParse(_t(_d['zeit'])) ?? _empfangen;
    return a + jetzt.difference(bericht).inMilliseconds / 1000;
  }

  String _zeitpunkt(Object? iso) {
    final d = DateTime.tryParse(_t(iso))?.toLocal();
    if (d == null) return '—';
    String z(int n) => n.toString().padLeft(2, '0');
    return '${z(d.day)}.${z(d.month)}. ${z(d.hour)}:${z(d.minute)}';
  }

  NocLauf _lauf(Map<String, dynamic> o, bool istLaufend, DateTime jetzt) {
    final st = _status[_t(o['status'])];
    final versuch = _z(o['versuch']);
    final ereignis = _ereignis[_t(o['event'])] ?? _t(o['event']);
    final ref = _verbunden([if (o['pr'] != null) 'PR #${_t(o['pr'])}', _t(o['branch'])]);
    final wo = _verbunden([
      if (_z(o['eigen']) > 0) '${_z(o['eigen'])} eigen',
      if (_z(o['github']) > 0) '${_z(o['github'])} GitHub',
      if (_z(o['mac']) > 0) '${_z(o['mac'])} macOS',
      if (_z(o['wartend']) > 0) '${_z(o['wartend'])} wartend',
    ], ', ');
    return (
      kopf: _t(o['repo']).isEmpty ? (st?.$1 ?? _t(o['status'])) : '${_kurz(o['repo'])} · ${_t(o['workflow'])}',
      url: _url(o['url']),
      ref: '${ref.isEmpty ? '—' : ref}${ereignis.isEmpty ? '' : ' · $ereignis'}${versuch > 1 ? ' · Versuch $versuch' : ''}',
      status: st?.$1 ?? (_t(o['status']).isEmpty ? '—' : _t(o['status'])),
      statusLampe: st?.$2 ?? NocLampe.grau,
      jobs: '${_z(o['gesamt']) > 0 ? '${_z(o['fertig'])}/${_z(o['gesamt'])} fertig' : 'keine Jobs'}${wo.isEmpty ? '' : ' · $wo'}',
      arten: [for (final a in _texte(o['arten'])) _art[a] ?? a],
      dauer: nocDauerLang(istLaufend ? _seit(_t(o['gestartet']).isNotEmpty ? o['gestartet'] : o['erstellt'], o['alter_s'], jetzt) : _seit(o['erstellt'], o['alter_s'], jetzt)),
      titel: 'angelegt ${_zeitpunkt(o['erstellt'])}${_t(o['gestartet']).isEmpty ? '' : ' · gestartet ${_zeitpunkt(o['gestartet'])}'}'
          '${versuch > 1 ? ' · Versuch $versuch' : ''}${_t(o['run_id']).isEmpty ? '' : ' · Lauf ${_t(o['run_id'])}'}',
      suche: [_t(o['repo']), _t(o['workflow']), _t(o['branch']), _t(o['event']), _t(o['status']), if (o['pr'] != null) '#${_t(o['pr'])}'].join(' ').toLowerCase(),
    );
  }

  List<NocLauf> laeuft(DateTime jetzt) => [for (final o in _liste(_d['laufend'])) _lauf(o, true, jetzt)];
  List<NocLauf> wartet(DateTime jetzt) => [for (final o in _liste(_d['wartend'])) _lauf(o, false, jetzt)];

  // Release-Warteschlange des Wächters
  bool get hatRelease => _d['release'] is Map;
  Map<String, dynamic> get _rl => _objekt(_d['release']);
  List<Map<String, dynamic>> get _rlLaeuft => _liste(_rl['laeuft']);
  List<Map<String, dynamic>> get _rlWartend => _liste(_rl['wartend']);
  List<Map<String, dynamic>> get _rlSkip => _liste(_rl['uebersprungen']);
  String get releaseZahl => hatRelease ? '${_rlLaeuft.length} / ${_rlWartend.length}' : '—';
  String get releaseLeise =>
      hatRelease ? 'läuft / wartend${_rl['aktiv'] == true ? '' : ' · ausgeschaltet'}${_rlSkip.isEmpty ? '' : ' · ${_rlSkip.length} übersprungen'}' : 'kein Stand vom Wächter';
  NocLampe get releaseLampe =>
      !hatRelease ? NocLampe.grau : (_rlSkip.isNotEmpty ? NocLampe.rot : (_rl['aktiv'] != true ? NocLampe.grau : (_rlLaeuft.isNotEmpty ? NocLampe.gruen : NocLampe.gelb)));
  String get releaseKopf => hatRelease ? '${_rl['aktiv'] == true ? 'aktiv' : 'aus'}${_z(_rl['parallel_max']) > 0 ? ' · höchstens ${_z(_rl['parallel_max'])} gleichzeitig' : ''}' : '';
  String get releaseHinweis => _t(_rl['hinweis']);

  List<NocRelease> releaseLaeuft(DateTime jetzt) => [
        for (final x in _rlLaeuft)
          (text: '${_kurz(x['repo'])} ${_t(x['tag'])}${_z(x['versuche']) > 0 ? ' (2. Versuch)' : ''}', rechts: 'seit ${nocDauerLang(_seit(x['seit'], null, jetzt))}', url: _url(x['url']))
      ];
  List<NocRelease> releaseWartend(DateTime jetzt) => [
        for (final (i, x) in _rlWartend.indexed) (text: '${i + 1}. ${_kurz(x['repo'])} ${_t(x['tag'])}', rechts: 'fällig seit ${nocDauerLang(_seit(x['seit'], null, jetzt))}', url: null)
      ];
  NocRelease? get releaseLetzte {
    if (_rl['letzte'] is! Map) return null;
    final l = _objekt(_rl['letzte']);
    return (text: '${_kurz(l['repo'])} ${_t(l['tag'])}', rechts: _t(l['ergebnis']), url: _url(l['url']));
  }

  List<NocRelease> get releaseUebersprungen =>
      [for (final x in _rlSkip) (text: '${_kurz(x['repo'])} ${_t(x['tag'])}', rechts: _t(x['grund']).isEmpty ? 'zweimal fehlgeschlagen' : _t(x['grund']), url: _url(x['url']))];
}

extension TechnikNocRunnerApi on IspApi {
  Future<NocRunner> tkNocRunner() async => NocRunner(await api.objekt('/api/isp/noc/runner'));

  Future<NocActions> tkNocActions() async => NocActions(await api.objekt('/api/isp/noc/actions'));
}
