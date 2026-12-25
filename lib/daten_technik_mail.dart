// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht auf Mail (isp-admin.html, Reiter «Mailserver/PMG»): Mail-Relays aller (genehmigen,
// bearbeiten, Smarthost, MX pruefen, loeschen) und Mailbox-Antraege samt Mailboxen (bewilligen,
// ablehnen, Passwort neu, loeschen, direkt erstellen). Die Rechte prueft allein der Server.
// Passwoerter persoenlicher Mailboxen sieht die Technik nie; die geteilter («Shared») nur auf Tipp.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'daten_web.dart';
import 'texte.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Mail-Relay mit allen Feldern, die nur die Technik sieht und aendert.
class TkMailRelay {
  const TkMailRelay({
    required this.id,
    this.domain = '',
    this.zielHost = '',
    this.zielPort = 25,
    this.zielMx = false,
    this.dkimSelector,
    this.status = '',
    this.grund,
    this.aktiv = false,
    this.notizen,
    this.besitzer,
    this.verwaltet = false,
    this.gruppen = const [],
    this.smarthost = false,
    this.versendet,
    this.dkimGeprueft = false,
    this.rueckwegGeprueft = false,
    this.eintraege = const [],
    this.letztePruefung,
    this.imapName,
    this.imapHost,
    this.imapPort = 993,
    this.smtpsName,
    this.smtpsHost,
    this.smtpsPort = 465,
    this.erstellt,
  });
  final int id;
  final String domain;
  final String zielHost;
  final int zielPort;
  final bool zielMx;
  final String? dkimSelector;

  /// 'approved', 'pending_dns', 'pending_admin', 'rejected' oder leer (Altbestand).
  final String status;
  final String? grund;
  final bool aktiv;
  final String? notizen;
  final String? besitzer;

  /// `mailcow_managed`: Mailboxen dieser Domain fuehrt der Rosenweg (Mailcow).
  final bool verwaltet;

  /// Gruppen, die Mailboxen dieser Domain beantragen duerfen; leer = alle mit Mail-Zugang.
  final List<String> gruppen;
  final bool smarthost;
  final int? versendet;
  final bool dkimGeprueft;
  final bool rueckwegGeprueft;
  final List<SmarthostEintrag> eintraege;
  final String? letztePruefung;
  final String? imapName;
  final String? imapHost;
  final int imapPort;
  final String? smtpsName;
  final String? smtpsHost;
  final int smtpsPort;

  /// Zeitpunkt, zu dem die Domain erfasst wurde (`created_at`, ISO).
  final String? erstellt;

  factory TkMailRelay.aus(Map<String, dynamic> j) => TkMailRelay(
        id: _z(j['id']) ?? 0,
        domain: _t(j['domain']) ?? '',
        zielHost: _t(j['target_host']) ?? '',
        zielPort: _z(j['target_port']) ?? 25,
        zielMx: j['target_use_mx'] == true,
        dkimSelector: _t(j['dkim_selector']),
        status: _t(j['approval_status']) ?? '',
        grund: _t(j['approval_reason']),
        aktiv: j['active'] == true,
        notizen: _t(j['notizen']),
        besitzer: _t(j['owner_email']),
        verwaltet: j['mailcow_managed'] == true,
        gruppen: [for (final g in (j['allowed_groups'] as List? ?? const [])) if (_t(g) != null) _t(g)!],
        smarthost: j['outbound_via_smarthost'] == true,
        versendet: _z(j['outbound_this_month']),
        dkimGeprueft: j['smtp2go_dkim_verified'] == true,
        rueckwegGeprueft: j['smtp2go_rpath_verified'] == true,
        eintraege: [for (final r in _liste(j['smtp2go_dns_records'])) SmarthostEintrag.aus(r)],
        letztePruefung: _t(j['smtp2go_last_verify_at']),
        imapName: _t(j['imap_sni_hostname']),
        imapHost: _t(j['imap_host']),
        imapPort: _z(j['imap_port']) ?? 993,
        smtpsName: _t(j['smtps_sni_hostname']),
        smtpsHost: _t(j['smtps_host']),
        smtpsPort: _z(j['smtps_port']) ?? 465,
        erstellt: _t(j['created_at']),
      );

  /// Marke wie im Web.
  String get statusText => switch (status) { 'approved' => Stand.bewilligtKurz, 'pending_dns' => 'MX wird geprüft', 'pending_admin' => Stand.wartetKurz, 'rejected' => Stand.abgelehntKurz, _ => '' };
  bool get smarthostFertig => dkimGeprueft && rueckwegGeprueft;

  /// Wohin Mailfilter und TCP-Relay nach der Freigabe verbinden (steht in der Rueckfrage).
  List<String> get ziele => ['$zielHost:$zielPort', if (imapHost != null) 'IMAPS $imapHost:$imapPort', if (smtpsHost != null) 'SMTPS $smtpsHost:$smtpsPort'];

  /// «IMAPS imap.x › 100.64.2.33:993», je eingerichtetem TCP-Relay.
  List<String> get tcp => [
        if (imapName != null) 'IMAPS $imapName › ${imapHost ?? '?'}:$imapPort',
        if (smtpsName != null) 'SMTPS $smtpsName › ${smtpsHost ?? '?'}:$smtpsPort',
      ];
}

/// Mailbox-Antrag bzw. Mailbox, wie die Technik sie sieht.
class TkMailbox {
  const TkMailbox({
    required this.id,
    this.lokal = '',
    this.domain = '',
    this.status = '',
    this.auto = false,
    this.antragsteller,
    this.zugeordnet,
    this.name,
    this.quotaMb = 1024,
    this.bearbeitetVon,
    this.notizen,
    this.grund,
    this.passwort,
    this.hatPasswort = false,
    this.erstellt,
  });
  final int id;
  final String lokal;
  final String domain;

  /// 'pending', 'approved', 'rejected', 'deleted'.
  final String status;
  final bool auto;
  final String? antragsteller;

  /// Person, der die Mailbox gehoert; null = geteilte Mailbox («Shared»).
  final String? zugeordnet;
  final String? name;
  final int quotaMb;
  final String? bearbeitetVon;
  final String? notizen;
  final String? grund;

  /// Anfangspasswort – der Server gibt es der Technik nur bei geteilten Mailboxen.
  final String? passwort;
  final bool hatPasswort;

  /// Zeitpunkt des Antrags (`created_at`, ISO).
  final String? erstellt;

  factory TkMailbox.aus(Map<String, dynamic> j) => TkMailbox(
        id: _z(j['id']) ?? 0,
        lokal: _t(j['local_part']) ?? '',
        domain: _t(j['domain']) ?? '',
        status: _t(j['status']) ?? '',
        auto: j['auto_approved'] == true,
        antragsteller: _t(j['antragsteller_email']),
        zugeordnet: _t(j['assigned_user_email']),
        name: _t(j['full_name']),
        quotaMb: _z(j['quota_mb']) ?? 1024,
        bearbeitetVon: _t(j['approved_by']),
        notizen: _t(j['notizen']),
        grund: _t(j['approval_reason']),
        passwort: _t(j['initial_password']),
        hatPasswort: j['has_initial_password'] == true,
        erstellt: _t(j['created_at']),
      );

  String get adresse => '$lokal@$domain';
  bool get geteilt => zugeordnet == null;
  String get statusText => switch (status) { 'approved' => Stand.laeuftKurz, 'pending' => Stand.wartetKurz, 'rejected' => Stand.abgelehntKurz, 'deleted' => 'gelöscht', _ => status };
}

/// Ergebnis von Bewilligen, direkt Erstellen und Passwort neu: [passwort] kommt nur bei geteilten Mailboxen.
typedef TkMailboxErgebnis = ({String adresse, String? passwort, String? hinweis});

extension TechnikMailApi on IspApi {
  /// Alle Mail-Relays. Bewohner bekaemen vom Server nur die eigenen (kein 403) – das gehoert nicht hierher.
  Future<List<TkMailRelay>> tkMailRelays() async {
    final j = await api.objekt('/api/isp/mail-relays');
    if (j['is_admin'] != true) throw KeineBerechtigung('Nur Technik/Präsident', j);
    return [for (final r in _liste(j['mail_relays'])) TkMailRelay.aus(r)];
  }

  /// Speichert das Relay (Felder wie im Web) und schaltet danach, falls geaendert, den Smarthost um –
  /// das ist beim Server ein eigener Schritt (meldet die Domain beim Versanddienst an).
  /// [smarthostFehler]: das Relay ist gespeichert, nur das Umschalten des Smarthosts schlug fehl.
  Future<({String? smarthostFehler})> tkMailRelaySpeichern(int? id, Map<String, dynamic> felder, {required bool smarthost, required bool smarthostBisher}) async {
    final j = _objekt(id == null ? await api.post('/api/isp/mail-relays', felder) : await api.put('/api/isp/mail-relays/$id', felder));
    final ziel = id ?? _z(j['id']);
    if (smarthost == smarthostBisher || ziel == null) return (smarthostFehler: null);
    try {
      await api.post('/api/isp/mail-relays/$ziel/smarthost', {'enable': smarthost});
      return (smarthostFehler: null);
    } on BestaetigungPerEmail {
      rethrow;
    } on ApiFehler catch (e) {
      return (smarthostFehler: e.text);
    }
  }

  /// Gibt das Relay frei und schaltet es ein: Mailfilter und TCP-Relay verbinden danach zum Ziel.
  Future<void> tkMailRelayGenehmigen(int id) => api.put('/api/isp/mail-relays/$id', {'approval_status': 'approved', 'active': true});

  /// Alle Mailbox-Antraege und Mailboxen (ohne «nur=meine»).
  Future<List<TkMailbox>> tkMailboxen() async {
    final j = await api.objekt('/api/isp/mailbox-requests');
    if (j['is_admin'] != true) throw KeineBerechtigung('Nur Technik/Präsident', j);
    return [for (final m in _liste(j['requests'])) TkMailbox.aus(m)];
  }

  TkMailboxErgebnis _ergebnis(Object? antwort, {String passwortFeld = 'initial_password'}) {
    final j = _objekt(antwort);
    return (adresse: _t(j['username']) ?? '', passwort: _t(j[passwortFeld]), hinweis: _t(j['msg']));
  }

  /// Legt die Mailbox im Mailserver an.
  Future<TkMailboxErgebnis> tkMailboxGenehmigen(int id, String notiz) async => _ergebnis(await api.post('/api/isp/mailbox-requests/$id/approve', {'reason': notiz}));

  Future<void> tkMailboxAblehnen(int id, String grund) => api.post('/api/isp/mailbox-requests/$id/reject', {'reason': grund});

  /// Setzt im Mailserver ein neues Passwort; das bisherige gilt sofort nicht mehr.
  Future<TkMailboxErgebnis> tkMailboxPasswortNeu(int id) async => _ergebnis(await api.post('/api/isp/mailbox-requests/$id/reset-password'), passwortFeld: 'new_password');

  /// Loescht Antrag und – falls angelegt – die Mailbox samt Inhalt im Mailserver.
  Future<void> tkMailboxLoeschen(int id) => api.delete('/api/isp/mailbox-requests/$id');

  /// «Mailbox direkt erstellen»: ohne [person] eine geteilte Mailbox (die Technik sieht das Anfangspasswort),
  /// mit [person] eine persoenliche (das Passwort liegt nur fuer die Person bereit).
  Future<TkMailboxErgebnis> tkMailboxErstellen({required int relay, required String lokal, String? name, String? person, int quotaMb = 1024, String? notiz}) async =>
      _ergebnis(await api.post('/api/isp/admin-create-mailbox', {'relay_id': relay, 'local_part': lokal, 'full_name': name, 'assigned_user_email': person, 'quota_mb': quotaMb, 'notizen': notiz}));

  /// Personen zur Zuordnung (ab zwei Zeichen, hoechstens 20 Treffer).
  Future<List<({String email, String? name})>> tkPersonenSuchen(String q) async {
    if (q.trim().length < 2) return const [];
    final j = await api.objekt('/api/isp/user-search?q=${Uri.encodeQueryComponent(q.trim())}');
    return [for (final u in _liste(j['users'])) if (_t(u['email']) != null) (email: _t(u['email'])!, name: _t(u['name']))];
  }
}
