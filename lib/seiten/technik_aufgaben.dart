// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik.dart';
import '../daten_technik_aufgaben.dart';
import '../daten_technik_berichte.dart' show tkNurTechnik;
import '../daten_technik_mail.dart';
import '../daten_technik_netze.dart';
import '../daten_technik_ports.dart';
import '../daten_technik_v6.dart';
import '../daten_technik_web.dart';
import '../dienste.dart';
import '../texte.dart';
import 'technik.dart';
import 'technik_mail.dart';
import 'technik_netze.dart';
import 'technik_ports.dart';
import 'technik_v6.dart';
import 'technik_web.dart';

/// Ab dieser Breite stehen die Aufgaben als Zeilen mit Spalten da, darunter als Karten.
const _tabelleAb = 900.0;

extension on TkAufgabeArt {
  IconData get symbol => switch (this) {
        TkAufgabeArt.erschliessung => Icons.home_work_outlined,
        TkAufgabeArt.netz => Icons.lan_outlined,
        TkAufgabeArt.portweiterleitung => Icons.swap_horiz,
        TkAufgabeArt.ipv6 => Icons.router_outlined,
        TkAufgabeArt.allgemein => Icons.settings_ethernet,
        TkAufgabeArt.mailbox => Icons.mail_outline,
        TkAufgabeArt.webadresse => Icons.alt_route,
        TkAufgabeArt.weiterleitung => Icons.shortcut,
        TkAufgabeArt.mailDomain => Icons.alternate_email,
      };
}

/// Seite «Aufgaben» der Technik: alle Antraege, die auf die Technik warten, quer durch die Bereiche –
/// die aeltesten zuoberst. «Bewilligen» und «Ablehnen» oeffnen dieselben Dialoge wie auf der Seite des
/// Bereichs; «Zur Seite» fuehrt dorthin. Die Seite haelt nichts fest und nutzt die ganze Breite.
class TkAufgabenSeite extends StatefulWidget {
  const TkAufgabenSeite({super.key, required this.api, required this.dienste, this.zurSeite, this.offen, this.geladen});
  final IspApi api;
  final Dienste dienste;

  /// Oeffnet die Seite des Bereichs ([TkAufgabeArt.seiteId]).
  final void Function(String seiteId)? zurSeite;

  /// Zahl der offenen Aufgaben; null, wenn sich gar nichts laden liess.
  final void Function(int? anzahl)? offen;

  /// Nach jedem Laden: das Ergebnis (fuer die Zaehler der Navigation).
  final void Function(TkAufgaben daten)? geladen;

  @override
  State<TkAufgabenSeite> createState() => _TkAufgabenSeiteState();
}

class _TkAufgabenSeiteState extends State<TkAufgabenSeite> {
  TkAufgaben? _daten;
  bool _laedt = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _laedt = true);
    final d = await widget.api.tkAufgaben(nurTechnik: tkNurTechnik(widget.api.gruppen?.call() ?? const []));
    if (!mounted) return;
    setState(() {
      _daten = d;
      _laedt = false;
    });
    widget.offen?.call(d.nichtsGeladen ? null : d.liste.length);
    widget.geladen?.call(d);
  }

  /// Geht «Bewilligen» gleich hier? Erschliessung nicht: dort heisst es «abschliessen», und zuerst muss
  /// der Anschluss stehen. IPv6 nur, wenn UniFi den Next Hop verlaesslich gesehen hat – sonst prueft
  /// ihn die Technik auf der Seite.
  bool _kannBewilligen(TkAufgabe a) => switch (a.roh) {
        TkErschlAntrag() => false,
        TkV6Antrag(:final vorschlag) => vorschlag?.nextHop != null && vorschlag?.quelleArt == StatusArt.gut,
        TkAllgAntrag() => _daten?.zusatz.allgemein != null,
        _ => true,
      };

  /// Webadressen, Weiterleitungen und Mail-Domains kennt die Seite nur mit «Bewilligen» und «Löschen».
  bool _kannAblehnen(TkAufgabe a) => switch (a.roh) {
        TkRoute() || TkUmleitung() || TkMailRelay() => false,
        _ => true,
      };

  Future<void> _bewilligen(TkAufgabe a) async {
    final api = widget.api;
    final z = _daten!.zusatz;
    // Dialoge, die nach dem Entscheid noch etwas zeigen, laden selbst neu (wie auf ihrer Seite).
    var neu = false;
    switch (a.roh) {
      case final TkNetzAntrag n:
        await tkNetzBewilligen(context, api, n, router: z.router, neuLaden: _laden);
      case final TkPortfreigabe p:
        neu = await tkPortBewilligen(context, api, p, haeuser: z.haeuser);
      case final TkV6Antrag v:
        await tkV6Bewilligen(context, api, v, nextHop: v.vorschlag?.nextHop ?? '', neuLaden: _laden);
      case final TkAllgAntrag g:
        final daten = z.allgemein;
        if (daten != null) neu = await tkAllgBewilligen(context, api, g, daten: daten);
      case final TkMailbox m:
        await tkMailboxBewilligen(context, api, m, dienste: widget.dienste, neuLaden: _laden);
      case final TkRoute r:
        neu = await tkWebadresseBewilligen(context, api, r);
      case final TkUmleitung u:
        await tkWeiterleitungBewilligen(context, api, u, neuLaden: _laden);
      case final TkMailRelay r:
        neu = await tkMailDomainBewilligen(context, api, r);
    }
    if (neu && mounted) await _laden();
  }

  Future<void> _ablehnen(TkAufgabe a) async {
    final api = widget.api;
    var neu = false;
    switch (a.roh) {
      case final TkErschlAntrag e:
        neu = await tkErschlAblehnen(context, api, e);
      case final TkNetzAntrag n:
        neu = await tkNetzAblehnen(context, api, n);
      case final TkPortfreigabe p:
        neu = await tkPortAblehnen(context, api, p);
      case final TkV6Antrag v:
        neu = await tkV6Ablehnen(context, api, v);
      case final TkAllgAntrag g:
        neu = await tkAllgAblehnen(context, api, g);
      case final TkMailbox m:
        neu = await tkMailboxAblehnen(context, api, m);
    }
    if (neu && mounted) await _laden();
  }

  List<Widget> _knoepfe(TkAufgabe a, ColorScheme f) => [
        if (_kannBewilligen(a))
          TextButton(onPressed: () => _bewilligen(a), child: Text(a.roh is TkPortfreigabe && (a.roh as TkPortfreigabe).status == 'fehler' ? 'Erneut einrichten' : Tun.bewilligen)),
        if (_kannAblehnen(a)) TextButton(onPressed: () => _ablehnen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.ablehnen)),
        if (widget.zurSeite != null) TextButton(onPressed: () => widget.zurSeite!(a.art.seiteId), child: const Text('Zur Seite')),
      ];

  Widget _art(TkAufgabe a, TextTheme t, ColorScheme f) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(a.art.symbol, size: 16, color: f.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(child: Text(a.art.titel, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant))),
      ]);

  Widget _karte(TkAufgabe a, TextTheme t, ColorScheme f) => Card(
        key: ValueKey('aufgabe-${a.art.name}-${a.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _art(a, t, f),
            const SizedBox(height: 4),
            Text(a.was, style: t.titleSmall),
            if (a.wer != null) Text(a.wer!, style: t.bodySmall),
            Text(tkSeitText(a.seit), style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
            Align(alignment: Alignment.centerRight, child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: _knoepfe(a, f))),
          ]),
        ),
      );

  /// Eine Zeile der breiten Ansicht; [zellen]: Art, Was, Wer, Seit, Knoepfe.
  Widget _zeile(List<Widget> zellen, {Key? key, required ColorScheme f}) => Container(
        key: key,
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: f.outlineVariant))),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(flex: 4, child: zellen[0]),
          const SizedBox(width: 12),
          Expanded(flex: 6, child: zellen[1]),
          const SizedBox(width: 12),
          Expanded(flex: 4, child: zellen[2]),
          const SizedBox(width: 12),
          Expanded(flex: 3, child: zellen[3]),
          const SizedBox(width: 12),
          Expanded(flex: 5, child: zellen[4]),
        ]),
      );

  List<Widget> _tabelle(List<TkAufgabe> liste, TextTheme t, ColorScheme f) {
    final kopf = t.labelMedium?.copyWith(color: f.onSurfaceVariant);
    return [
      _zeile([Text('Art', style: kopf), Text('Was', style: kopf), Text('Wer', style: kopf), Text('Seit', style: kopf), const SizedBox.shrink()], f: f),
      for (final a in liste)
        _zeile(
          [
            _art(a, t, f),
            Text(a.was, style: t.bodyMedium),
            Text(a.wer ?? '', style: t.bodySmall),
            Text(tkSeitText(a.seit), style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
            Align(alignment: Alignment.centerRight, child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: _knoepfe(a, f))),
          ],
          key: ValueKey('aufgabe-${a.art.name}-${a.id}'),
          f: f,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = _daten;
    if (d == null) return const LadeAnzeige();
    if (d.nichtsGeladen && d.fehler != null) return TkFehler(fehler: d.fehler!, nochmals: _laden);
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: LayoutBuilder(
        builder: (context, masse) => ListView(padding: const EdgeInsets.all(16), children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Expanded(child: Erklaerung('Hier stehen alle Anträge, die auf die Technik warten – die ältesten zuoberst.')),
            const SizedBox(width: 8),
            IconButton(tooltip: 'Neu laden', onPressed: _laedt ? null : _laden, icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 12),
          for (final titel in d.nichtGeladen)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Hinweis('$titel liess sich nicht laden.', art: HinweisArt.warnung)),
                const SizedBox(width: 8),
                TextButton(onPressed: _laedt ? null : _laden, child: const Text('Nochmals versuchen')),
              ]),
            ),
          if (d.liste.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                d.nichtGeladen.isEmpty ? 'Nichts offen. Alle Anträge sind entschieden.' : 'In den übrigen Bereichen ist nichts offen.',
                style: TextStyle(color: f.onSurfaceVariant),
              ),
            )
          else if (masse.maxWidth >= _tabelleAb)
            ..._tabelle(d.liste, t, f)
          else
            for (final a in d.liste) _karte(a, t, f),
        ]),
      ),
    );
  }
}
