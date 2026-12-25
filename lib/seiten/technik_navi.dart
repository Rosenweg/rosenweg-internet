// SPDX-License-Identifier: GPL-3.0-or-later
//
// Navigation der Technik (Welle D1, Konzept ISP 4.2): zwei Ebenen statt einer Wischleiste.
// «Aufgaben» als Start, darunter Gruppen mit ihren Seiten. Jede Seite hat genau einen Platz.
//
//   breit  (ab 880 px)   feste Seitenleiste links: alle Gruppen aufgeklappt, alle Seiten sichtbar
//   schmal (Handy)        Kopfzeile mit dem Namen der Seite; Antippen zeigt das ganze Menü
//
// Stefan 25.12.2026: «Das Menüband ist nicht sehr intuitiv» (21 Reiter, bei 1280 px abgeschnitten);
// Seitenleiste «alles aufgeklappt», Start «Aufgaben».
import 'package:material_ui/material_ui.dart';

/// Eine Seite der Technik.
class TkNaviSeite {
  const TkNaviSeite({
    required this.id,
    required this.titel,
    this.kurz,
    required this.symbol,
    required this.seite,
    this.zaehler,
    this.zaehlerUnbekannt = false,
    this.sichtbar = true,
  });
  final String id;
  final String titel;

  /// Kurzer Name fuer die Seitenleiste (ohne Fachwort in Klammern); ohne Angabe [titel].
  /// Stefan 25.12.2026: «Ja, kurz in der Leiste» – der volle Titel steht als Ueberschrift der Seite.
  final String? kurz;
  final IconData symbol;
  final WidgetBuilder seite;

  /// Offene Antraege o. ae.; null oder 0 = keine Marke.
  final int? zaehler;

  /// Die Abfrage des Zaehlers ist gescheitert: Marke «?» statt nichts.
  final bool zaehlerUnbekannt;

  /// false blendet die Seite aus (Rolle).
  final bool sichtbar;
}

/// Eine Gruppe mit ihren Seiten.
class TkNaviGruppe {
  const TkNaviGruppe({required this.id, required this.titel, required this.symbol, required this.seiten});
  final String id;
  final String titel;
  final IconData symbol;
  final List<TkNaviSeite> seiten;

  List<TkNaviSeite> get sichtbare => [for (final s in seiten) if (s.sichtbar) s];
  int get summe => sichtbare.fold(0, (n, s) => n + (s.zaehler ?? 0));
  bool get unbekannt => sichtbare.any((s) => s.zaehlerUnbekannt);
}

/// Ab dieser Breite (des Bereichs, ohne die Leiste der App) steht die Seitenleiste mit allen Seiten:
/// Tablet quer und Desktop. Darunter bliebe dem Inhalt zu wenig Platz (Lagebild, Tabellen).
const tkNaviBreit = 880.0;

class TechnikNavi extends StatefulWidget {
  const TechnikNavi({super.key, required this.start, required this.gruppen, required this.gewaehlt});

  /// Der Eingang («Aufgaben»), steht ueber den Gruppen.
  final TkNaviSeite start;
  final List<TkNaviGruppe> gruppen;

  /// ID der offenen Seite; von aussen setzbar («Zur Seite» in den Aufgaben).
  final ValueNotifier<String> gewaehlt;

  @override
  State<TechnikNavi> createState() => _TechnikNaviState();
}

class _TechnikNaviState extends State<TechnikNavi> {
  /// Handy: das Menue ist offen (statt der Seite).
  bool _menue = false;

  @override
  void initState() {
    super.initState();
    widget.gewaehlt.addListener(_gewechselt);
  }

  @override
  void didUpdateWidget(TechnikNavi alt) {
    super.didUpdateWidget(alt);
    if (alt.gewaehlt != widget.gewaehlt) {
      alt.gewaehlt.removeListener(_gewechselt);
      widget.gewaehlt.addListener(_gewechselt);
    }
  }

  @override
  void dispose() {
    widget.gewaehlt.removeListener(_gewechselt);
    super.dispose();
  }

  void _gewechselt() {
    if (mounted) setState(() => _menue = false);
  }

  void _oeffnen(String id) {
    if (widget.gewaehlt.value == id) {
      setState(() => _menue = false);
    } else {
      widget.gewaehlt.value = id;
    }
  }

  List<TkNaviGruppe> get _gruppen => [for (final g in widget.gruppen) if (g.sichtbare.isNotEmpty) g];

  /// Die offene Seite; ist sie ausgeblendet (Rolle geaendert) oder unbekannt, der Eingang.
  (TkNaviSeite, TkNaviGruppe?) get _offen {
    final id = widget.gewaehlt.value;
    for (final g in _gruppen) {
      for (final s in g.sichtbare) {
        if (s.id == id) return (s, g);
      }
    }
    return (widget.start, null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final (seite, gruppe) = _offen;
        final inhalt = KeyedSubtree(key: ValueKey('tk-seite-${seite.id}'), child: Builder(builder: seite.seite));
        if (c.maxWidth >= tkNaviBreit) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
                width: c.maxWidth >= 1100 ? 264 : 232,
                child: _Menue(start: widget.start, gruppen: _gruppen, gewaehlt: seite.id, oeffnen: _oeffnen, kurz: true, key: const Key('tk-navi-leiste'))),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(seite.titel, key: const Key('tk-navi-titel'), style: Theme.of(context).textTheme.titleLarge),
                ),
                Expanded(child: inhalt),
              ]),
            ),
          ]);
        }
        if (_menue) {
          return _Menue(start: widget.start, gruppen: _gruppen, gewaehlt: seite.id, oeffnen: _oeffnen, key: const Key('tk-navi-menue'));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Kopfzeile(seite: seite, gruppe: gruppe, oeffnen: () => setState(() => _menue = true)),
          Expanded(child: inhalt),
        ]);
      });
}

/// Marke mit der Zahl offener Dinge; «?» wenn die Abfrage scheiterte.
class _Marke extends StatelessWidget {
  const _Marke({required this.zahl, required this.unbekannt});
  final int zahl;
  final bool unbekannt;

  @override
  Widget build(BuildContext context) {
    if (zahl <= 0 && !unbekannt) return const SizedBox.shrink();
    final f = Theme.of(context).colorScheme;
    final text = zahl > 0 ? '$zahl${unbekannt ? '+?' : ''}' : '?';
    return Tooltip(
      message: unbekannt ? 'Der Zähler liess sich nicht ganz laden.' : '$zahl offen',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: zahl > 0 ? f.primary : f.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: zahl > 0 ? f.onPrimary : f.onSurfaceVariant)),
      ),
    );
  }
}

/// Das ganze Menue: Eingang, darunter jede Gruppe als Ueberschrift mit ihren Seiten. Seitenleiste
/// am Desktop und (bildschirmfuellend) Menue am Handy.
class _Menue extends StatelessWidget {
  const _Menue({super.key, required this.start, required this.gruppen, required this.gewaehlt, required this.oeffnen, this.kurz = false});

  /// Seitenleiste: kurze Namen, eine Zeile je Seite.
  final bool kurz;
  final TkNaviSeite start;
  final List<TkNaviGruppe> gruppen;
  final String gewaehlt;
  final ValueChanged<String> oeffnen;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Widget zeile(TkNaviSeite s, {bool gross = false}) {
      final an = s.id == gewaehlt;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          key: Key('tk-navi-${s.id}'),
          color: an ? f.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => oeffnen(s.id),
            child: Semantics(
              selected: an,
              button: true,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: gross ? 10 : 6),
                child: Row(children: [
                  Icon(s.symbol, size: gross ? 22 : 18, color: an ? f.onSecondaryContainer : f.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(kurz ? (s.kurz ?? s.titel) : s.titel,
                        maxLines: kurz ? 1 : null,
                        overflow: kurz ? TextOverflow.ellipsis : null,
                        style: (gross ? t.titleSmall : t.bodyMedium)?.copyWith(color: an ? f.onSecondaryContainer : f.onSurface, fontWeight: an || gross ? FontWeight.w600 : null)),
                  ),
                  _Marke(zahl: s.zaehler ?? 0, unbekannt: s.zaehlerUnbekannt),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
      zeile(start, gross: true),
      for (final g in gruppen) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 16, 4),
          child: Row(children: [
            Icon(g.symbol, size: 16, color: f.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(child: Text(g.titel.toUpperCase(), style: t.labelMedium?.copyWith(color: f.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w700))),
          ]),
        ),
        for (final s in g.sichtbare) zeile(s),
      ],
      const SizedBox(height: 8),
    ]);
  }
}

/// Handy: wo bin ich, und der Weg ins Menue.
class _Kopfzeile extends StatelessWidget {
  const _Kopfzeile({required this.seite, required this.gruppe, required this.oeffnen});
  final TkNaviSeite seite;
  final TkNaviGruppe? gruppe;
  final VoidCallback oeffnen;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Material(
      color: f.surfaceContainerHighest,
      child: InkWell(
        key: const Key('tk-navi-kopf'),
        onTap: oeffnen,
        child: Semantics(
          button: true,
          label: 'Menü der Technik öffnen',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              const Icon(Icons.menu),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  if (gruppe != null) Text(gruppe!.titel, style: t.labelSmall?.copyWith(color: f.onSurfaceVariant)),
                  Text(seite.titel, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              Text('Menü', style: t.labelLarge?.copyWith(color: f.primary)),
            ]),
          ),
        ),
      ),
    );
  }
}
