// SPDX-License-Identifier: GPL-3.0-or-later
//
// Antrag auf Erschliessung: Wohnungsdosen legt die Technik an. Hat ein Objekt noch keinen
// Anschluss, stellt eine Person mit aktivem Kontakt zu diesem Objekt einen Antrag (Objekt,
// gewuenschte Art, Bemerkung, bestaetigter Kostenhinweis). Gehoert zum ANSCHLUSS, nicht zu
// den Netzwerk-Antraegen. Kern-API: /api/isp/erschliessung/me (Website api/lib/erschliessung.js);
// wer fuer welches Objekt beantragen darf, entscheidet allein der Server.
import 'daten.dart';

String? _text(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int? _zahl(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

List<Map<String, dynamic>> _objekte(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

/// Bemerkung: freiwillig, hoechstens 1000 Zeichen, keine spitzen Klammern (wie der Server;
/// Zeilenumbrueche sind erlaubt).
String? erschlBemerkungFehler(String roh) {
  final s = roh.trim();
  if (s.length > 1000 || RegExp('[<>\u0000-\u0009\u000B-\u001F\u007F]').hasMatch(s)) return 'Bemerkung ist ungültig (höchstens 1000 Zeichen)';
  return null;
}

/// Ein Objekt ohne Anschluss, fuer das die Person jetzt beantragen kann.
class ErschlObjekt {
  const ErschlObjekt({required this.id, required this.bezeichnung});
  final int id;
  final String bezeichnung;

  static ErschlObjekt? aus(Map<String, dynamic> j) {
    final id = _zahl(j['wohnung_id']);
    return id == null ? null : ErschlObjekt(id: id, bezeichnung: _text(j['bezeichnung']) ?? 'Wohnung $id');
  }
}

/// Gewuenschte Art des Anschlusses; die Liste kommt vom Server.
class ErschlArt {
  const ErschlArt({required this.wert, required this.text});
  final String wert;
  final String text;

  static ErschlArt? aus(Map<String, dynamic> j) {
    final w = _text(j['wert']);
    return w == null ? null : ErschlArt(wert: w, text: _text(j['text']) ?? w);
  }
}

class ErschlAntrag {
  const ErschlAntrag({required this.id, required this.objekt, required this.artText, required this.status, this.bemerkung, this.grund});
  final int id;
  final String objekt;
  final String artText;

  /// beantragt | abgelehnt | erledigt | zurueckgezogen
  final String status;
  final String? bemerkung;
  final String? grund;

  bool get offen => status == 'beantragt';

  String get statusText => switch (status) {
        'beantragt' => 'Beantragt – wartet auf die Technik',
        'abgelehnt' => 'Abgelehnt',
        'erledigt' => 'Erledigt – der Anschluss ist angelegt',
        'zurueckgezogen' => 'Zurückgezogen',
        _ => status,
      };

  static ErschlAntrag? aus(Map<String, dynamic> j) {
    final id = _zahl(j['id']);
    if (id == null) return null;
    return ErschlAntrag(
      id: id,
      objekt: _text(j['objekt']) ?? 'Wohnung ${j['wohnung_id'] ?? ''}'.trim(),
      artText: _text(j['art_text']) ?? _text(j['art']) ?? '—',
      status: _text(j['status']) ?? '',
      bemerkung: _text(j['bemerkung']),
      grund: _text(j['ablehnung_grund']),
    );
  }
}

class ErschlDaten {
  const ErschlDaten({this.objekte = const [], this.antraege = const [], this.arten = const [], this.kostenHinweis});
  final List<ErschlObjekt> objekte;
  final List<ErschlAntrag> antraege;
  final List<ErschlArt> arten;

  /// Wortlaut vom Server; ohne ihn bietet die App keinen Antrag an (nichts selbst versprechen).
  final String? kostenHinweis;

  /// Nichts zu zeigen: kein Objekt ohne Anschluss und kein eigener Antrag.
  bool get leer => objekte.isEmpty && antraege.isEmpty;

  bool get beantragbar => objekte.isNotEmpty && arten.isNotEmpty && kostenHinweis != null;

  factory ErschlDaten.aus(Map<String, dynamic> j) => ErschlDaten(
        objekte: [for (final o in _objekte(j['objekte'])) ?ErschlObjekt.aus(o)],
        antraege: [for (final a in _objekte(j['antraege'])) ?ErschlAntrag.aus(a)],
        arten: [for (final a in _objekte(j['arten'])) ?ErschlArt.aus(a)],
        kostenHinweis: _text(j['kosten_hinweis']),
      );
}

extension ErschliessungApi on IspApi {
  Future<ErschlDaten> erschliessung() async => ErschlDaten.aus(await api.objekt('/api/isp/erschliessung/me'));

  /// [kostenGelesen] ist das Haekchen der Person – nie fest auf true setzen.
  Future<void> erschlBeantragen({required int objekt, required String art, required String bemerkung, required bool kostenGelesen}) =>
      api.post('/api/isp/erschliessung/me', {
        'wohnung_id': objekt,
        'art': art,
        'bemerkung': bemerkung.trim(),
        'kosten_gelesen': kostenGelesen,
      });

  /// Offenen Antrag zurueckziehen (bleibt als «zurückgezogen» stehen) oder Abgeschlossenes aus der
  /// eigenen Liste nehmen. Der Server loescht nie: der bestaetigte Kostenhinweis bleibt nachweisbar.
  Future<void> erschlEntfernen(int id) => api.delete('/api/isp/erschliessung/me/$id');
}
