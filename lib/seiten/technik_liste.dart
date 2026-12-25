// SPDX-License-Identifier: GPL-3.0-or-later
//
// Listen der Technik (Welle D2, Konzept ISP 4.2): Suche und Filter ueberall; am Desktop eine
// Tabelle mit sortierbaren Spalten, die gewaehlte Zeile steht rechts als Karte mit allen Angaben
// und Knoepfen. Schmal (Handy, Tablet hochkant) bleiben die Karten untereinander wie bisher.
//
// Die Karte ist an beiden Orten dieselbe – jede Aktion gibt es genau einmal.
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Ein Filter ueber der Liste («Wartet», «Läuft», …). Mehrere gewaehlte gelten als «oder».
class TkListenFilter<T> {
  const TkListenFilter({required this.id, required this.titel, required this.passt});
  final String id;
  final String titel;
  final bool Function(T eintrag) passt;
}

/// Ab dieser Breite (der Liste selbst) steht die Tabelle; darunter die Karten. Bewusst tiefer als
/// die Grenze der Basis (840 px): neben der Leiste der App und der Seitenleiste der Technik bleiben
/// bei einem Fenster von 1280 px rund 770 px.
const tkTabelleAb = 700.0;

/// Ab dieser Breite steht die Karte der gewaehlten Zeile neben der Tabelle; darunter an ihrer Stelle.
const tkDetailDanebenAb = 1180.0;

/// Breite der Karte neben der Tabelle.
const _detailBreite = 440.0;

class TkListe<T> extends StatefulWidget {
  const TkListe({
    super.key,
    required this.name,
    required this.eintraege,
    required this.schluessel,
    required this.suchText,
    required this.spalten,
    required this.karte,
    this.filter = const [],
    this.sortWert = const {},
    this.anfangsSortierung,
    this.leerText,
    this.suchHinweis = 'Suchen',
  });

  /// Kurz und eindeutig, fuer die Keys (`tk-liste-<name>-…`), z. B. «pf».
  final String name;
  final List<T> eintraege;

  /// Bleibt ueber ein Neuladen gleich (die Nummer), damit die gewaehlte Zeile gewaehlt bleibt.
  final Object Function(T eintrag) schluessel;

  /// Alles, worin die Suche sucht (Name, Person, Wohnung, Adresse …).
  final String Function(T eintrag) suchText;
  final List<ListenSpalte<T>> spalten;

  /// Die Karte eines Eintrags mit allen Angaben und Knoepfen (samt ihrem Key).
  final Widget Function(BuildContext context, T eintrag) karte;
  final List<TkListenFilter<T>> filter;
  final Map<String, Comparable<Object?>? Function(T eintrag)> sortWert;
  final ListenSortierung? anfangsSortierung;

  /// Steht da, wenn es gar keine Eintraege gibt.
  final String? leerText;
  final String suchHinweis;

  @override
  State<TkListe<T>> createState() => _TkListeState<T>();
}

class _TkListeState<T> extends State<TkListe<T>> {
  String _suche = '';
  final _an = <String>{};
  Object? _gewaehlt;

  List<T> get _gefiltert {
    final worte = _suche.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final filter = [for (final f in widget.filter) if (_an.contains(f.id)) f];
    return [
      for (final e in widget.eintraege)
        if (filter.isEmpty || filter.any((f) => f.passt(e)))
          if (worte.isEmpty || _trifft(widget.suchText(e).toLowerCase(), worte)) e,
    ];
  }

  static bool _trifft(String text, List<String> worte) => worte.every(text.contains);

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final alle = widget.eintraege;
    if (alle.isEmpty) {
      return Text(widget.leerText ?? 'Keine Einträge.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic));
    }
    final liste = _gefiltert;
    final eingeschraenkt = _suche.trim().isNotEmpty || _an.isNotEmpty;
    final leiste = FilterLeiste(
      key: Key('tk-liste-${widget.name}-filter'),
      suche: _suche,
      onSuche: (s) => setState(() => _suche = s),
      suchHinweis: widget.suchHinweis,
      chips: [
        for (final x in widget.filter) FilterChipEintrag(id: x.id, titel: x.titel, zaehler: alle.where(x.passt).length),
      ],
      gewaehlteChips: _an,
      onChip: (id) => setState(() => _an.contains(id) ? _an.remove(id) : _an.add(id)),
      zaehler: eingeschraenkt ? '${liste.length} von ${alle.length}' : '${alle.length} ${alle.length == 1 ? 'Eintrag' : 'Einträge'}',
    );
    final nichts = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text('Nichts gefunden. Suche oder Filter ändern.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
    );
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < tkTabelleAb) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          leiste,
          const SizedBox(height: 8),
          if (liste.isEmpty) nichts,
          for (final e in liste) widget.karte(context, e),
        ]);
      }
      final offen = [for (final e in liste) if (widget.schluessel(e) == _gewaehlt) e].firstOrNull;
      final tabelle = liste.isEmpty
          ? nichts
          : _Tabelle<T>(
              key: Key('tk-liste-${widget.name}-tabelle'),
              eintraege: _sortiert(liste),
              spalten: widget.spalten,
              sortierung: _sort,
              sortieren: (id) => setState(() => _sort = _sort != null && _sort!.spalte == id ? _sort!.umgedreht() : ListenSortierung(id)),
              gewaehlt: offen,
              antippen: (e) => setState(() => _gewaehlt = widget.schluessel(e) == _gewaehlt ? null : widget.schluessel(e)),
            );
      final detail = offen == null
          ? null
          : Column(key: Key('tk-liste-${widget.name}-detail'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _gewaehlt = null),
                  icon: Icon(c.maxWidth >= tkDetailDanebenAb ? Icons.close : Icons.arrow_back, size: 18),
                  label: Text(c.maxWidth >= tkDetailDanebenAb ? 'Schliessen' : 'Zurück zur Liste'),
                ),
              ),
              widget.karte(context, offen),
            ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        leiste,
        const SizedBox(height: 8),
        if (detail == null) ...[
          tabelle,
          if (liste.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Zeile antippen: alle Angaben und Knöpfe.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant)),
            ),
        ] else if (c.maxWidth >= tkDetailDanebenAb)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: tabelle),
            const SizedBox(width: 12),
            SizedBox(width: _detailBreite, child: detail),
          ])
        else
          detail,
      ]);
    });
  }

  ListenSortierung? _sort;

  @override
  void initState() {
    super.initState();
    _sort = widget.anfangsSortierung;
  }

  Comparable<Object?>? _wert(ListenSpalte<T> sp, T e) {
    final w = widget.sortWert[sp.id];
    if (w != null) return w(e);
    final text = sp.text?.call(e);
    if (text == null || text.isEmpty) return null;
    return num.tryParse(text) ?? text.toLowerCase();
  }

  List<T> _sortiert(List<T> liste) {
    final s = _sort;
    final sp = s == null ? null : widget.spalten.where((x) => x.id == s.spalte).firstOrNull;
    if (s == null || sp == null) return liste;
    int vergleich(T a, T b) {
      final x = _wert(sp, a), y = _wert(sp, b);
      if (x == null && y == null) return 0;
      if (x == null) return 1; // Leere immer unten
      if (y == null) return -1;
      if (x is num && y is! num) return -1;
      if (y is num && x is! num) return 1;
      return s.aufsteigend ? x.compareTo(y) : y.compareTo(x);
    }

    return [...liste]..sort(vergleich);
  }
}

/// Die Tabelle: Kopf mit Sortierung, je Eintrag eine Zeile zum Antippen, die gewaehlte hervorgehoben.
class _Tabelle<T> extends StatelessWidget {
  const _Tabelle({super.key, required this.eintraege, required this.spalten, required this.sortierung, required this.sortieren, required this.gewaehlt, required this.antippen});
  final List<T> eintraege;
  final List<ListenSpalte<T>> spalten;
  final ListenSortierung? sortierung;
  final ValueChanged<String> sortieren;
  final T? gewaehlt;
  final ValueChanged<T> antippen;

  Widget _zelle(ListenSpalte<T> sp, Widget kind) => sp.breite != null ? SizedBox(width: sp.breite, child: kind) : Expanded(flex: sp.flex, child: kind);

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final kopfStil = t.labelMedium?.copyWith(color: f.onSurfaceVariant, fontWeight: FontWeight.w600);
    Widget reihe(List<Widget> zellen) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(children: [
            for (var i = 0; i < zellen.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              zellen[i],
            ],
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: f.outlineVariant))),
        child: reihe([
          for (final sp in spalten)
            _zelle(
              sp,
              sp.sortierbar
                  ? InkWell(
                      key: Key('tk-spalte-${sp.id}'),
                      onTap: () => sortieren(sp.id),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text(sp.titel, style: kopfStil, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        if (sortierung?.spalte == sp.id) Icon(sortierung!.aufsteigend ? Icons.arrow_upward : Icons.arrow_downward, size: 14, color: f.primary),
                      ]),
                    )
                  : Text(sp.titel, style: kopfStil, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ]),
      ),
      for (final e in eintraege)
        Material(
          color: identical(e, gewaehlt) ? f.secondaryContainer : Colors.transparent,
          child: InkWell(
            onTap: () => antippen(e),
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: f.outlineVariant.withValues(alpha: 0.5)))),
              child: reihe([
                for (final sp in spalten)
                  _zelle(sp, sp.zelle != null ? sp.zelle!(context, e) : Text(sp.text!(e), style: t.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
        ),
    ]);
  }
}
