// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht auf Wartungen/Stoerungen (isp-admin.html, Reiter «Wartungen») und auf die System-
// Meldungen der Proxmox-Hosts (Reiter «Host-Meldungen»). Die Rechte prueft allein der Server.
// Achtung Wartungen: Speichern und «senden» loesen E-Mail/WhatsApp an Bewohner aus.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

int? _z(Object? w) => w is int ? w : (w is num ? w.toInt() : int.tryParse('${w ?? ''}'));
String? _t(Object? w) {
  final s = w?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _liste(Object? w) => [for (final x in (w as List? ?? const [])) if (x is Map<String, dynamic>) x];
Map<String, dynamic> _objekt(Object? w) => w is Map<String, dynamic> ? w : const {};

/// Haeuser zur Auswahl des Bereichs (wie im Web).
const tkWartungHaeuser = [1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16, 17, 18];
const tkWartungSchwere = {'info': 'Hinweis', 'warning': 'Warnung', 'critical': 'kritisch'};
const tkWartungStatus = {'planned': 'geplant', 'active': 'läuft', 'completed': 'abgeschlossen', 'cancelled': 'abgesagt'};

/// Schwere einer Host-Meldung (Wert der API → Wort).
const tkHostSchwere = {'info': 'Hinweis', 'warning': 'Warnung', 'error': 'Fehler'};

/// «TT.MM.JJJJ HH:MM» (Ortszeit) fuer die Eingabe; unlesbar = leer.
String tkZeitEingabe(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String z(int n) => n.toString().padLeft(2, '0');
  return '${z(l.day)}.${z(l.month)}.${l.year} ${z(l.hour)}:${z(l.minute)}';
}

/// Liest «TT.MM.JJJJ HH:MM» als Ortszeit; null = leer oder unlesbar ([tkZeitLesbar] unterscheidet).
DateTime? tkZeitLesen(String s) {
  final m = RegExp(r'^\s*(\d{1,2})\.(\d{1,2})\.(\d{4})[ ,]+(\d{1,2})[:.](\d{2})\s*$').firstMatch(s);
  if (m == null) return null;
  final t = [for (var i = 1; i <= 5; i++) int.parse(m.group(i)!)];
  if (t[1] < 1 || t[1] > 12 || t[0] < 1 || t[0] > 31 || t[3] > 23 || t[4] > 59) return null;
  final d = DateTime(t[2], t[1], t[0], t[3], t[4]);
  return d.day == t[0] ? d : null;
}

bool tkZeitLesbar(String s) => s.trim().isEmpty || tkZeitLesen(s) != null;

/// Wartung oder Stoerung mit allem, was die Technik sieht.
class TkWartung {
  const TkWartung({
    required this.id,
    this.titel = '',
    this.beschreibung,
    this.schwere = 'info',
    this.status = 'planned',
    this.start,
    this.ende,
    this.alle = false,
    this.haeuser = const [],
    this.vlans = const [],
    this.email = true,
    this.whatsapp = false,
    this.vorlaufMin = 60,
    this.unifiAuto = false,
    this.vorabGesendet = false,
    this.startGesendet = false,
    this.endeGesendet = false,
  });
  final int id;
  final String titel;
  final String? beschreibung;
  final String schwere;
  final String status;
  final DateTime? start;
  final DateTime? ende;
  final bool alle;
  final List<int> haeuser;
  final List<int> vlans;
  final bool email;
  final bool whatsapp;
  final int vorlaufMin;

  /// Vom Server selbst angelegt (erkanntes UniFi-Geraete-Update).
  final bool unifiAuto;
  final bool vorabGesendet;
  final bool startGesendet;
  final bool endeGesendet;

  factory TkWartung.aus(Map<String, dynamic> j) {
    final b = _objekt(j['scope']);
    return TkWartung(
      id: _z(j['id']) ?? 0,
      titel: _t(j['title']) ?? '',
      beschreibung: _t(j['description']),
      schwere: _t(j['severity']) ?? 'info',
      status: _t(j['status']) ?? 'planned',
      start: DateTime.tryParse('${j['start_at'] ?? ''}'),
      ende: DateTime.tryParse('${j['end_at'] ?? ''}'),
      alle: b['all'] == true,
      haeuser: [for (final h in (b['houses'] as List? ?? const [])) if (_z(h) != null) _z(h)!],
      vlans: [for (final v in (b['vlans'] as List? ?? const [])) if (_z(v) != null) _z(v)!],
      email: j['notify_email'] != false,
      whatsapp: j['notify_whatsapp'] == true,
      vorlaufMin: _z(j['notify_lead_time_minutes']) ?? 60,
      unifiAuto: j['auto_source'] == 'unifi_device_update',
      vorabGesendet: j['notify_email_pre_at'] != null,
      startGesendet: j['notify_start_at'] != null,
      endeGesendet: j['notify_end_at'] != null,
    );
  }

  /// Wie im Web: «alle Häuser» / «Häuser: RW9, RW13 · VLANs: 99» / «alle».
  String get bereich {
    if (alle) return 'alle Häuser';
    final t = [if (haeuser.isNotEmpty) 'Häuser: ${haeuser.map((h) => 'RW$h').join(', ')}', if (vlans.isNotEmpty) 'VLANs: ${vlans.join(', ')}'];
    return t.isEmpty ? 'alle' : t.join(' · ');
  }

  String get kanaele => [if (email) 'E-Mail', if (whatsapp) 'WhatsApp'].join(' + ');
  String get gesendet => [if (vorabGesendet) 'vorab ✓', if (startGesendet) 'Start ✓', if (endeGesendet) 'Ende ✓'].join(', ');
  bool get benachrichtigt => email || whatsapp;
}

/// Meldung eines Proxmox-Hosts (Cron, System) statt E-Mail.
class TkHostMeldung {
  const TkHostMeldung({required this.id, this.host = '', this.schwere = 'info', this.betreff = '', this.text, this.empfangen, this.gelesen = false});
  final int id;
  final String host;

  /// 'error', 'warning' oder 'info'.
  final String schwere;
  final String betreff;
  final String? text;
  final String? empfangen;
  final bool gelesen;

  factory TkHostMeldung.aus(Map<String, dynamic> j) => TkHostMeldung(
        id: _z(j['id']) ?? 0,
        host: _t(j['host']) ?? '',
        schwere: _t(j['severity']) ?? 'info',
        betreff: _t(j['subject']) ?? '',
        text: _t(j['body']),
        empfangen: _t(j['received_at']),
        gelesen: j['read_at'] != null,
      );
}

extension TechnikMeldungenApi on IspApi {
  /// Alle Wartungen. Wer nicht schreiben darf, bekaeme vom Server nur die laufenden und geplanten
  /// in Kurzform (kein 403) – das gehoert nicht in die Technik-Sicht.
  Future<List<TkWartung>> tkWartungen() async {
    final j = await api.objekt('/api/isp/maintenance');
    if (j['can_write'] != true) throw KeineBerechtigung('Nur Technik oder Präsident', j);
    return [for (final m in _liste(j['maintenance'])) TkWartung.aus(m)];
  }

  /// Legt an bzw. aendert. Wechselt der Status dabei auf «active» oder «completed», verschickt der
  /// Server sofort die Start- bzw. Ende-Meldung ueber die gewaehlten Kanaele.
  Future<void> tkWartungSpeichern(int? id, Map<String, dynamic> felder) => id == null ? api.post('/api/isp/maintenance', felder) : api.put('/api/isp/maintenance/$id', felder);

  Future<void> tkWartungLoeschen(int id) => api.delete('/api/isp/maintenance/$id');

  /// Verschickt die Meldung [art] ('pre', 'start', 'end') jetzt; liefert, wie viele hinausgingen.
  Future<({int email, int whatsapp})> tkWartungSenden(int id, String art) async {
    final j = _objekt(await api.post('/api/isp/maintenance/$id/notify?kind=$art'));
    return (email: _z(_objekt(j['email'])['sent']) ?? 0, whatsapp: _z(_objekt(j['whatsapp'])['sent']) ?? 0);
  }

  Future<({List<TkHostMeldung> liste, int ungelesen})> tkHostMeldungen() async {
    final j = await api.objekt('/api/pve-messages');
    return (liste: [for (final m in _liste(j['messages'])) TkHostMeldung.aus(m)], ungelesen: _z(j['unread']) ?? 0);
  }

  /// Ohne [id]: alle als gelesen merken.
  Future<void> tkHostMeldungGelesen([int? id]) => api.post('/api/pve-messages/read', id == null ? <String, dynamic>{} : {'ids': [id]});

  Future<void> tkHostMeldungLoeschen(int id) => api.delete('/api/pve-messages/$id');
}
