// SPDX-License-Identifier: GPL-3.0-or-later
// Technik: Problemmeldungen der Apps und Zugriffsprotokoll (isp-admin.html, Reiter
// «Problemmeldungen» und «Zugriffsprotokoll»). Beides gibt der Server nur der Gruppe Technik
// (403 «Nur für Technik»), der Präsident sieht die Reiter nicht.
import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Gehoert die Person zur Gruppe Technik (wie `isTechnik` des Servers, ohne Praesident)?
bool tkNurTechnik(Iterable<String> gruppen) => gruppen.any((g) => g.toLowerCase() == 'technik');

/// Auswahl «Status» der Problemmeldungen (Wert → Anzeige), Reihenfolge wie im Web.
const tkProblemStatus = {'offen': 'offen', 'erledigt': 'erledigt', 'alle': 'alle'};

/// Bericht aus «Problem melden» einer App, Kurzform der Liste.
class TkProblem {
  const TkProblem({required this.id, this.paket = '', this.version, this.plattform, this.geraet, this.beschreibung, this.personName, this.personEmail, this.erstellt, this.erledigt});
  factory TkProblem.aus(Map<String, dynamic> j) => TkProblem(
        id: _z(j['id']) ?? 0,
        paket: _t(j['paket']) ?? '',
        version: _t(j['version']),
        plattform: _t(j['plattform']),
        geraet: _t(j['geraet']),
        beschreibung: _t(j['beschreibung']),
        personName: _t(j['person_name']),
        personEmail: _t(j['person_email']),
        erstellt: _t(j['created_at']),
        erledigt: _t(j['erledigt_at']),
      );
  final int id;
  final String paket;
  final String? version;
  final String? plattform;
  final String? geraet;

  /// Anfang der Beschreibung (der Server kuerzt in der Liste auf 200 Zeichen).
  final String? beschreibung;
  final String? personName;
  final String? personEmail;
  final String? erstellt;
  final String? erledigt;

  bool get offen => erledigt == null;

  /// Wer gemeldet hat; ohne Anmeldung steht das da.
  String get person => personEmail == null ? 'ohne Anmeldung' : (personName ?? personEmail!);
}

/// Ganzer Bericht samt Log (GET …/problemmeldungen/:id).
class TkProblemBericht {
  const TkProblemBericht({this.ip, this.personEmail, this.erledigtVon, this.kopf = const {}, this.beschreibung, this.log});
  factory TkProblemBericht.aus(Map<String, dynamic> j) => TkProblemBericht(
        ip: _t(j['ip']),
        personEmail: _t(j['person_email']),
        erledigtVon: _t(j['erledigt_von']),
        kopf: _objekt(j['kopf_json']),
        beschreibung: _t(j['beschreibung']),
        log: (j['log_text'] is String && (j['log_text'] as String).isNotEmpty) ? j['log_text'] as String : null,
      );
  final String? ip;
  final String? personEmail;
  final String? erledigtVon;
  final Map<String, dynamic> kopf;
  final String? beschreibung;
  final String? log;
}

/// Zeile der Auswahl «alle Apps».
typedef TkProblemPaket = ({String paket, int anzahl, int offen});

/// Auswahl «Quelle» des Zugriffsprotokolls.
const tkZugriffQuellenWahl = {'samba': 'Fileserver (Samba)', 'nextcloud': 'Nextcloud'};

/// Quelle → Anzeige (Liste und Zeitleiste).
const tkZugriffQuellen = {'samba': 'Fileserver', 'nextcloud': 'Nextcloud', 'audit': 'Änderung (API)', 'email-archiv': 'E-Mail-Archiv', 'ssh': 'SSH'};

/// Aktionen zur Auswahl (Wert → Anzeige), Reihenfolge wie im Web.
const tkZugriffAktionenWahl = {
  'angelegt': 'angelegt',
  'geaendert': 'geändert',
  'umbenannt': 'umbenannt',
  'geloescht': 'gelöscht',
  'ordner_angelegt': 'Ordner angelegt',
  'ordner_geloescht': 'Ordner gelöscht',
  'wiederhergestellt': 'wiederhergestellt',
  'anmeldung': 'Anmeldung',
  'anmeldung_fehlgeschlagen': 'Anmeldung fehlgeschlagen',
  'freigabe_angelegt': 'Freigabe angelegt',
  'freigabe_geaendert': 'Freigabe geändert',
  'freigabe_entfernt': 'Freigabe entfernt',
  'konto_geaendert': 'Konto geändert',
  'app_geaendert': 'App geändert',
};

/// Aktionen, die nur die Zeitleiste kennt (audit_log, E-Mail-Archiv, SSH).
const _zeitleisteAktionen = {
  'insert': 'angelegt (DB)',
  'update': 'geändert (DB)',
  'delete': 'gelöscht (DB)',
  'sitzung_offen': 'SSH-Sitzung offen',
  'angesehen': 'angesehen',
  'heruntergeladen': 'heruntergeladen',
};

String tkZugriffAktion(String a) => tkZugriffAktionenWahl[a] ?? _zeitleisteAktionen[a] ?? a;
String tkZugriffQuelle(String q) => tkZugriffQuellen[q] ?? q;

/// «TT.MM.JJJJ» fuer die Eingabe.
String tkTagEingabe(DateTime d) {
  String z(int n) => n.toString().padLeft(2, '0');
  return '${z(d.day)}.${z(d.month)}.${d.year}';
}

/// Liest «TT.MM.JJJJ» als Ortszeit 00:00; null = leer oder unlesbar.
DateTime? tkTagLesen(String s) {
  final m = RegExp(r'^\s*(\d{1,2})\.(\d{1,2})\.(\d{4})\s*$').firstMatch(s);
  if (m == null) return null;
  final t = [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  if (t[1] < 1 || t[1] > 12 || t[0] < 1 || t[0] > 31) return null;
  final d = DateTime(t[2], t[1], t[0]);
  return d.day == t[0] ? d : null;
}

/// «TT.MM.JJ HH:MM:SS» (Ortszeit) – im Protokoll zaehlen die Sekunden.
String tkZeitGenau(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '—';
  String z(int n) => n.toString().padLeft(2, '0');
  return '${z(d.day)}.${z(d.month)}.${z(d.year % 100)} ${z(d.hour)}:${z(d.minute)}:${z(d.second)}';
}

/// Filter des Zugriffsprotokolls; leere Felder schickt die App nicht.
class TkZugriffFilter {
  const TkZugriffFilter({this.von, this.bis, this.quelle, this.aktion, this.person, this.pfad, this.server});

  /// Erster und letzter Tag (Ortszeit): von 00:00:00, bis 23:59:59 – wie das Web.
  final DateTime? von;
  final DateTime? bis;
  final String? quelle;
  final String? aktion;
  final String? person;
  final String? pfad;
  final String? server;

  String? get vonIso => von == null ? null : DateTime(von!.year, von!.month, von!.day).toUtc().toIso8601String();
  String? get bisIso => bis == null ? null : DateTime(bis!.year, bis!.month, bis!.day, 23, 59, 59).toUtc().toIso8601String();

  Map<String, String> get abfrage => {
        if (vonIso != null) 'von': vonIso!,
        if (bisIso != null) 'bis': bisIso!,
        if (_t(quelle) != null) 'quelle': _t(quelle)!,
        if (_t(aktion) != null) 'aktion': _t(aktion)!,
        if (_t(person) != null) 'person': _t(person)!,
        if (_t(pfad) != null) 'pfad': _t(pfad)!,
        if (_t(server) != null) 'server': _t(server)!,
      };
}

/// Zeile des Zugriffsprotokolls (Fileserver, Nextcloud).
class TkZugriff {
  const TkZugriff({this.zeit, this.quelle = '', this.server = '', this.personName, this.konto, this.personEmail, this.userId, this.aktion = '', this.fehler = false, this.freigabe, this.pfad, this.pfadNeu, this.anzahl = 1});
  factory TkZugriff.aus(Map<String, dynamic> j) => TkZugriff(
        zeit: _t(j['zeit']),
        quelle: _t(j['quelle']) ?? '',
        server: _t(j['server']) ?? '',
        personName: _t(j['person_name']),
        konto: _t(j['konto']),
        personEmail: _t(j['person_email']),
        userId: _t(j['user_id']),
        aktion: _t(j['aktion']) ?? '',
        fehler: j['ergebnis'] == 'fehler',
        freigabe: _t(j['freigabe']),
        pfad: _t(j['pfad']),
        pfadNeu: _t(j['pfad_neu']),
        anzahl: _z(j['anzahl']) ?? 1,
      );
  final String? zeit;
  final String quelle;
  final String server;
  final String? personName;
  final String? konto;
  final String? personEmail;
  final String? userId;
  final String aktion;
  final bool fehler;
  final String? freigabe;
  final String? pfad;
  final String? pfadNeu;
  final int anzahl;

  String get person => personName ?? konto ?? '—';

  /// Laesst sich zu dieser Zeile eine Zeitleiste oeffnen?
  bool get zeitleisteMoeglich => userId != null || konto != null;

  /// Pfad, bei Umbenennung mit dem neuen Namen.
  String get ziel => '${pfad ?? ''}${aktion == 'umbenannt' && pfadNeu != null ? ' → $pfadNeu' : ''}';
}

/// Seite des Zugriffsprotokolls.
typedef TkZugriffSeite = ({List<TkZugriff> eintraege, String? weiter, String? von, String? bis, int tage});

/// Eintrag der Zeitleiste einer Person.
typedef TkZeitleisteEintrag = ({String? zeit, String quelle, String aktion, String ziel, String? detail});

/// Zeitleiste einer Person ueber alle Quellen – oder die Auswahl, wenn mehrere Personen passen.
class TkZeitleiste {
  const TkZeitleiste({this.mehrdeutig = false, this.personen = const [], this.name = '', this.zusatz = '', this.von, this.bis, this.anzahl = const {}, this.gekuerzt = false, this.hinweise = const [], this.eintraege = const []});
  factory TkZeitleiste.aus(Map<String, dynamic> j) {
    final p = _objekt(j['person']);
    final z = _objekt(j['zeitraum']);
    return TkZeitleiste(
      mehrdeutig: j['mehrdeutig'] == true,
      personen: [for (final x in _liste(j['personen'])) (id: '${x['id']}', name: _t(x['name']) ?? '', zusatz: _t(x['username']) ?? _t(x['email']) ?? '')],
      name: _t(p['name']) ?? _t(p['konto']) ?? '',
      zusatz: [_t(p['username']), _t(p['email'])].whereType<String>().join(' · '),
      von: _t(z['von']),
      bis: _t(z['bis']),
      anzahl: {for (final e in _objekt(j['anzahl']).entries) e.key: _z(e.value) ?? 0},
      gekuerzt: j['gekuerzt'] == true,
      hinweise: [for (final h in (j['hinweise'] as List? ?? const [])) '$h'],
      eintraege: [for (final e in _liste(j['eintraege'])) (zeit: _t(e['zeit']), quelle: _t(e['quelle']) ?? '', aktion: _t(e['aktion']) ?? '', ziel: _t(e['ziel']) ?? '', detail: _t(e['detail']))],
    );
  }
  final bool mehrdeutig;
  final List<({String id, String name, String zusatz})> personen;
  final String name;
  final String zusatz;
  final String? von;
  final String? bis;
  final Map<String, int> anzahl;
  final bool gekuerzt;
  final List<String> hinweise;
  final List<TkZeitleisteEintrag> eintraege;
}

String _mit(String pfad, Map<String, String> abfrage) => abfrage.isEmpty ? pfad : Uri(path: pfad, queryParameters: abfrage).toString();

extension TechnikBerichteApi on IspApi {
  /// Problemmeldungen; [offen] zaehlt ueber alle Apps (Zaehler am Reiter), unabhaengig vom Filter.
  Future<({List<TkProblem> meldungen, List<TkProblemPaket> pakete, int offen})> tkProblemmeldungen({String status = 'offen', String? paket}) async {
    final j = await api.objekt(_mit('/api/isp/noc/problemmeldungen', {'status': status, if (_t(paket) != null) 'paket': _t(paket)!}));
    final pakete = <TkProblemPaket>[for (final p in _liste(j['pakete'])) (paket: _t(p['paket']) ?? '', anzahl: _z(p['anzahl']) ?? 0, offen: _z(p['offen']) ?? 0)];
    return (meldungen: [for (final m in _liste(j['meldungen'])) TkProblem.aus(m)], pakete: pakete, offen: pakete.fold<int>(0, (n, p) => n + p.offen));
  }

  /// Ganzer Bericht samt Log. Wird nicht aufbewahrt: die Seite laedt ihn nur auf Tipp.
  Future<TkProblemBericht> tkProblemBericht(int id) async => TkProblemBericht.aus(_objekt((await api.objekt('/api/isp/noc/problemmeldungen/$id'))['meldung']));

  Future<void> tkProblemErledigt(int id, bool erledigt) => api.post('/api/isp/noc/problemmeldungen/$id/erledigt', {'erledigt': erledigt});

  /// Zugriffsprotokoll. Der Server haelt jede Suche selbst fest – nur auf Wunsch der Person rufen.
  Future<TkZugriffSeite> tkZugriffe(TkZugriffFilter f, {String? weiter}) async {
    final j = await api.objekt(_mit('/api/isp/noc/zugriffe', {...f.abfrage, 'limit': '200', if (weiter != null) 'weiter': weiter}));
    final z = _objekt(j['zeitraum']);
    return (eintraege: [for (final e in _liste(j['eintraege'])) TkZugriff.aus(e)], weiter: _t(j['weiter']), von: _t(z['von']), bis: _t(z['bis']), tage: _z(j['aufbewahrung_tage']) ?? 90);
  }

  /// Zeitleiste einer Person: per Nummer ([userId]) oder Konto/Name ([person], mind. 2 Zeichen).
  Future<TkZeitleiste> tkZeitleiste({String? userId, String? person, String? von, String? bis}) async => TkZeitleiste.aus(await api.objekt(
      _mit('/api/isp/noc/zugriffe/zeitleiste', {if (userId != null) 'user_id': userId else if (person != null) 'person': person, if (von != null) 'von': von, if (bis != null) 'bis': bis})));
}
