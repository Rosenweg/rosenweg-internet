// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_ports.dart';
import '../texte.dart';
import 'technik_liste.dart';
import 'technik_senden.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Rueckfrage mit den Folgen, dann ausfuehren. `gefragt` = der Server wurde gefragt (auch wenn er
/// abgelehnt hat: auch ein halb gelungenes Einrichten aendert den Stand, der Aufrufer laedt neu);
/// `erledigt` = ohne Fehler ausgefuehrt.
Future<({bool gefragt, bool erledigt})> _pfAktion(
  BuildContext context, {
  required String titel,
  required String zusammenfassung,
  required List<String> folgen,
  required Future<void> Function(String? grund) aktion,
  String? grundLabel,
  required String ja,
  bool gefaehrlich = true,
}) async {
  var erledigt = false;
  try {
    final r = await heikleAktion<bool>(context,
        titel: titel,
        zusammenfassung: zusammenfassung,
        folgen: folgen,
        grundLabel: grundLabel,
        grundPflicht: grundLabel != null,
        ja: ja,
        gefaehrlich: gefaehrlich,
        aktion: (grund) async {
          await aktion(grund);
          return true;
        });
    if (r.abgebrochen) return (gefragt: false, erledigt: false);
    erledigt = r.erledigt;
  } catch (e) {
    if (context.mounted) tkZeigeFehler(context, e);
  }
  return (gefragt: true, erledigt: erledigt);
}

/// «Bewilligen» einer Portweiterleitung (oder nach einem Fehler erneut einrichten): der Dialog der Seite
/// mit der Haeuserwahl. [haeuser]: die waehlbaren Quell-Haeuser aus [TkPortDaten.haeuser].
/// true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkPortBewilligen(BuildContext context, IspApi api, TkPortfreigabe f, {required List<int> haeuser}) async {
  final ok = await tkDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BewilligenDialog(api: api, freigabe: f, haeuser: haeuser),
  );
  return ok != null;
}

/// «Ablehnen» einer Portweiterleitung, mit Grund. true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkPortAblehnen(BuildContext context, IspApi api, TkPortfreigabe f) async => (await _pfAktion(context,
        titel: 'Portweiterleitung ablehnen?',
        zusammenfassung: '#${f.id} ${f.basis.bezeichnung} · ${f.zielText}',
        folgen: const ['Der Bewohner sieht die Ablehnung und den Grund.', 'War sie nach einem Fehler halb eingerichtet, wird sie zuerst abgebaut.'],
        grundLabel: 'Grund der Ablehnung (sieht der Bewohner)',
        ja: Tun.ablehnen,
        aktion: (grund) => api.tkPfAblehnen(f.id, grund ?? '')))
    .gefragt;

/// Reiter «Portweiterleitungen» der Technik: Antraege der Bewohner bewilligen (und einrichten)
/// oder ablehnen, bestehende loeschen, direkt anlegen, Firewall und Router abgleichen.
/// Netzwerk-Thema; mit ANSCHLUESSEN hat es nur das Ziel gemeinsam.
class TkPortSeite extends StatefulWidget {
  const TkPortSeite({super.key, required this.api, required this.fehlerAnzeige, this.offen});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;
  final ValueChanged<int>? offen;

  @override
  State<TkPortSeite> createState() => _TkPortSeiteState();
}

class _TkPortSeiteState extends State<TkPortSeite> {
  TkPortDaten? _daten;
  Object? _fehler;
  bool _gleichtAb = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.tkPortfreigaben();
      if (!mounted) return;
      setState(() => _daten = d);
      widget.offen?.call(d.liste.where((p) => p.offen).length); // samt «Erneut einrichten», wie in den Aufgaben
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden (wie im Web: auch ein
  /// halb gelungenes Einrichten aendert den Stand). true = ausgefuehrt.
  Future<bool> _aktion({
    required String titel,
    required String zusammenfassung,
    required List<String> folgen,
    required Future<void> Function(String? grund) aktion,
    String? grundLabel,
    required String ja,
    bool gefaehrlich = true,
  }) async {
    final r = await _pfAktion(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, aktion: aktion, grundLabel: grundLabel, ja: ja, gefaehrlich: gefaehrlich);
    if (!r.gefragt) return false;
    if (mounted) await _laden();
    return r.erledigt;
  }

  Future<void> _bewilligen(TkPortfreigabe f) async {
    if (await tkPortBewilligen(context, widget.api, f, haeuser: _daten!.haeuser) && mounted) await _laden();
  }

  Future<void> _ablehnen(TkPortfreigabe f) async {
    if (await tkPortAblehnen(context, widget.api, f) && mounted) await _laden();
  }

  Future<void> _loeschen(TkPortfreigabe f) => _aktion(
      titel: 'Portweiterleitung #${f.id} löschen?',
      zusammenfassung: '${f.basis.bezeichnung} · ${f.wegText}',
      folgen: [
        if (f.status == 'aktiv') 'Sie ist aktiv und wird sofort geschlossen: das Gerät ist über diesen Weg nicht mehr erreichbar.' else 'Der Eintrag verschwindet auch beim Bewohner.',
      ],
      ja: Tun.loeschen,
      aktion: (_) => widget.api.tkPfLoeschen(f.id));

  Future<void> _abgleich() async {
    setState(() => _gleichtAb = true);
    final ok = await _aktion(
        titel: 'Portweiterleitungen abgleichen?',
        zusammenfassung: 'Firewall (UDM) und Router der eigenen Netze auf den Stand dieser Liste bringen.',
        folgen: const [
          'Die Regeln werden aus der Liste neu gesetzt; was dort nicht steht, wird gelöscht.',
          'Weiterleitungen, die die Prüfung nicht bestehen, werden ausgeschaltet und als Fehler gezeigt.',
        ],
        ja: 'Abgleichen',
        gefaehrlich: false,
        aktion: (_) => widget.api.tkPfAbgleich());
    if (!mounted) return;
    setState(() => _gleichtAb = false);
    if (ok) zeigeMeldung(context, 'Abgleich fertig.');
  }

  Future<void> _direkt() async {
    final ok = await tkDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DirektDialog(api: widget.api, haeuser: _daten!.haeuser),
    );
    if (ok != null && mounted) await _laden();
  }

  /// Eine Portweiterleitung mit allen Angaben und Knoepfen – in der Liste (schmal) und neben der Tabelle.
  Widget _karte(TkPortfreigabe p) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      key: ValueKey('pf-${p.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('#${p.id} ${p.basis.bezeichnung}', style: t.titleSmall)),
            StatusSchild(Stand.von(p.status, kurz: true), art: p.statusArt),
          ]),
          Text('von ${p.erstelltVon ?? '?'}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(p.zielText, style: t.bodySmall),
          SelectableText(p.wegText, style: _fest.merge(t.bodySmall)),
          Text(p.umfangText, style: t.bodySmall),
          if (p.basis.erreichbar.isNotEmpty)
            SelectableText([for (final e in p.basis.erreichbar) '${e.adresse} (${e.internet ? 'Internet' : 'Rosenweg-Netz'})'].join(' · '), style: _fest.merge(t.bodySmall)),
          if (p.bewilligtVon != null) Text('bewilligt von ${p.bewilligtVon} · ${tkZeit(p.bewilligtAm)}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          if (p.basis.ablehnungGrund != null) Text('Ablehnung: ${p.basis.ablehnungGrund}', style: t.bodySmall?.copyWith(color: f.error)),
          if (p.basis.fehler != null) Text(p.basis.fehler!, style: t.bodySmall?.copyWith(color: f.error)),
          if (p.basis.hinweis != null) Text(p.basis.hinweis!, style: t.bodySmall?.copyWith(color: RosenwegFarben.warnung)),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              if (p.offen) ...[
                TextButton(onPressed: () => _bewilligen(p), child: Text(p.status == 'fehler' ? 'Erneut einrichten' : Tun.bewilligen)),
                TextButton(onPressed: () => _ablehnen(p), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.ablehnen)),
              ],
              TextButton(onPressed: () => _loeschen(p), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final d = _daten;
    if (d == null) return const LadeAnzeige();
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Portweiterleitungen', style: t.titleSmall),
          Wrap(spacing: 8, children: [
            Tooltip(
              message: 'UDM und Router-CTs auf den Stand der Datenbank bringen',
              child: OutlinedButton.icon(onPressed: _gleichtAb ? null : _abgleich, icon: const Icon(Icons.sync), label: const Text('Abgleich')),
            ),
            FilledButton.icon(onPressed: _direkt, icon: const Icon(Icons.add), label: const Text('Direkt anlegen')),
          ]),
        ]),
        const SizedBox(height: 8),
        TkListe<TkPortfreigabe>(
          name: 'pf',
          eintraege: d.liste,
          schluessel: (p) => p.id,
          leerText: 'Keine Portweiterleitungen.',
          suchHinweis: 'Suchen: Name, Person, Wohnung, Adresse, Port',
          suchText: (p) => '#${p.id} ${p.basis.bezeichnung} ${p.erstelltVon ?? ''} ${p.zielText} ${p.wegText} ${p.umfangText} ${Stand.von(p.status, kurz: true)}',
          filter: [
            TkListenFilter(id: 'offen', titel: 'Braucht die Technik', passt: (p) => p.offen),
            TkListenFilter(id: 'aktiv', titel: Stand.laeuft, passt: (p) => p.status == 'aktiv'),
            TkListenFilter(id: 'internet', titel: 'Aus dem Internet', passt: (p) => p.basis.erreichbar.any((e) => e.internet)),
          ],
          spalten: [
            ListenSpalte(id: 'nr', titel: 'Nr.', text: (p) => '${p.id}', breite: 56, sortierbar: true),
            ListenSpalte(id: 'name', titel: 'Bezeichnung', text: (p) => p.basis.bezeichnung, flex: 3, sortierbar: true),
            ListenSpalte(id: 'wer', titel: 'Von', text: (p) => p.erstelltVon ?? '', flex: 3, sortierbar: true),
            ListenSpalte(id: 'wohnung', titel: 'Wohnung', text: (p) => p.wohnung ?? '', flex: 2, sortierbar: true),
            ListenSpalte(id: 'ziel', titel: 'Ziel', text: (p) => '${p.basis.zielIp}:${p.basis.zielPort ?? '?'} ${p.basis.protokollText}', flex: 3),
            ListenSpalte(id: 'umfang', titel: 'Erreichbar', text: (p) => p.basis.umfangText, flex: 3, sortierbar: true),
            ListenSpalte(id: 'stand', titel: 'Stand', breite: 96, sortierbar: true, text: (p) => Stand.von(p.status, kurz: true), zelle: (_, p) => Align(alignment: Alignment.centerLeft, child: StatusSchild(Stand.von(p.status, kurz: true), art: p.statusArt))),
          ],
          karte: (context, p) => _karte(p),
        ),
      ]),
    );
  }
}

/// Auswahl der Quell-Haeuser im Rosenweg-Netz mit «alle» und «keine» (0 = Kooperation).
class _HausWahl extends StatelessWidget {
  const _HausWahl({required this.haeuser, required this.gewaehlt, required this.aendern, this.gesperrt = false});
  final List<int> haeuser;
  final Set<int> gewaehlt;
  final ValueChanged<Set<int>> aendern;
  final bool gesperrt;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final h in haeuser)
            FilterChip(
              key: ValueKey('pf-haus-$h'),
              label: Text(tkHausName(h)),
              selected: gewaehlt.contains(h),
              onSelected: gesperrt ? null : (an) => aendern(an ? {...gewaehlt, h} : ({...gewaehlt}..remove(h))),
            ),
        ]),
        Row(children: [
          TextButton(onPressed: gesperrt ? null : () => aendern({...haeuser}), child: const Text('alle')),
          TextButton(onPressed: gesperrt ? null : () => aendern(const {}), child: const Text('keine')),
        ]),
      ]);
}

/// «Bewilligen»: die Haeuserwahl des Bewohners steht da, die Technik kann sie anpassen. Der Dialog
/// sagt, was passiert; Ergebnis true = eingerichtet, false = Server hat geantwortet, aber nicht alles ging.
class _BewilligenDialog extends StatefulWidget {
  const _BewilligenDialog({required this.api, required this.freigabe, required this.haeuser});
  final IspApi api;
  final TkPortfreigabe freigabe;
  final List<int> haeuser;

  @override
  State<_BewilligenDialog> createState() => _BewilligenDialogState();
}

class _BewilligenDialogState extends State<_BewilligenDialog> {
  late Set<int> _haeuser = {...widget.freigabe.quellHaeuser.isEmpty ? widget.haeuser : widget.freigabe.quellHaeuser};
  bool _arbeitet = false;
  String? _fehler;

  Future<void> _senden() async {
    final f = widget.freigabe;
    if (!f.basis.internet && _haeuser.isEmpty) return setState(() => _fehler = 'Mindestens ein Haus wählen.');
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await tkSenden(context, () => widget.api.tkPfBewilligen(f.id, [for (final h in widget.haeuser) if (_haeuser.contains(h)) h]));
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      // Auch ein halb gelungenes Einrichten aendert den Stand: Meldung zeigen, die Liste laedt danach neu.
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.freigabe;
    final farben = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Portweiterleitung #${f.id} ${f.status == 'fehler' ? 'erneut einrichten' : 'bewilligen'}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${f.basis.bezeichnung} · ${f.basis.umfangText} · gewünscht: ${f.basis.quellText ?? 'alle Häuser'}', style: t.bodySmall),
            const SizedBox(height: 4),
            SelectableText(f.wegText, style: _fest.merge(t.bodySmall)),
            const SizedBox(height: 8),
            Text(
                f.basis.internet
                    ? 'Bewilligen richtet die Weiterleitung sofort ein: Das Gerät ist dann aus dem Internet erreichbar.'
                    : 'Bewilligen richtet die Weiterleitung sofort ein: Das Gerät ist dann aus den gewählten Häusern erreichbar.',
                style: t.bodySmall?.copyWith(color: f.basis.internet ? RosenwegFarben.warnung : null)),
            const SizedBox(height: 12),
            Text(f.basis.internet ? 'Zusätzlich aus diesen Häusern im Rosenweg-Netz' : 'Aus welchen Häusern im Rosenweg-Netz (mindestens eines)', style: t.labelLarge),
            const SizedBox(height: 4),
            _HausWahl(haeuser: widget.haeuser, gewaehlt: _haeuser, gesperrt: _arbeitet, aendern: (n) => setState(() => _haeuser = n)),
            if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: farben.error))),
          ]),
        ),
      ),
      actions: [
        // Nach einer Antwort des Servers (auch einer ablehnenden) laedt die Liste neu.
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(_fehler == null ? null : false), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Richte ein …' : 'Bewilligen und einrichten')),
      ],
    );
  }
}

/// «Direkt anlegen» (gleich bewilligt und eingerichtet): Anschluss mit Reservierung oder eigenes Netz.
class _DirektDialog extends StatefulWidget {
  const _DirektDialog({required this.api, required this.haeuser});
  final IspApi api;
  final List<int> haeuser;

  @override
  State<_DirektDialog> createState() => _DirektDialogState();
}

class _DirektDialogState extends State<_DirektDialog> {
  List<TkPortZiel>? _ziele;
  String? _ziel;
  final _ip = TextEditingController();
  final _port = TextEditingController();
  final _ip6 = TextEditingController();
  final _bez = TextEditingController();
  String _protokoll = 'tcp';
  String _umfang = 'gbt';
  late Set<int> _haeuser = {...widget.haeuser};
  bool _arbeitet = false;
  bool _gesendet = false;
  String? _fehler;

  @override
  void initState() {
    super.initState();
    widget.api.tkPortZiele().catchError((Object _) => const <TkPortZiel>[]).then((z) {
      if (!mounted) return;
      setState(() {
        _ziele = z;
        _ziel = z.firstOrNull?.wert;
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_ip, _port, _ip6, _bez]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _senden() async {
    final ziel = _ziel;
    if (ziel == null) return setState(() => _fehler = 'Bitte das Ziel wählen.');
    final nr = int.parse(ziel.substring(2));
    final internet = _umfang == 'internet';
    final felder = <String, dynamic>{
      if (ziel.startsWith('s:')) 'subscriber_id': nr else 'vlan_request_id': nr,
      'ziel_ip': _ip.text.trim(),
      'ziel_port': _port.text.trim(),
      'protokoll': _protokoll,
      'umfang': _umfang,
      'quell_haeuser': [for (final h in widget.haeuser) if (_haeuser.contains(h)) h],
      'ziel_ip6': _ip6.text.trim().isEmpty ? null : _ip6.text.trim(),
      'bezeichnung': _bez.text.trim(),
    };
    final ja = await frageHeikel(context,
        titel: 'Portweiterleitung anlegen und einrichten?',
        zusammenfassung: '${_bez.text.trim()} › ${_ip.text.trim()}:${_port.text.trim()} ${_protokoll == 'beide' ? 'TCP+UDP' : _protokoll.toUpperCase()}',
        folgen: [
          'Sie gilt sofort als bewilligt und wird gleich eingerichtet (Firewall, bei eigenen Netzen der Router).',
          if (internet) 'Das Gerät ist danach aus dem Internet erreichbar.' else 'Das Gerät ist danach aus den gewählten Häusern erreichbar.',
        ],
        ja: Tun.anlegen,
        gefaehrlich: internet);
    if (ja == null || !mounted) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await tkSenden(context, () => widget.api.tkPfAnlegen(felder));
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (!mounted) return;
      // 502: angelegt, aber das Einrichten ging nicht – der Eintrag steht mit dem Fehler in der Liste (wie im Web).
      if (e is ApiFehler && e.status == 502) {
        tkZeigeFehler(context, e);
        return Navigator.of(context).pop(false);
      }
      setState(() {
        _arbeitet = false;
        _gesendet = true;
        _fehler = tkFehlerText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final ziele = _ziele;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      title: const Text('Portweiterleitung direkt anlegen'),
      content: SizedBox(
        width: 480,
        child: ziele == null
            ? const SizedBox(height: 120, child: LadeAnzeige())
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 4),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('pfa-ziel'),
                    initialValue: _ziel,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Ziel', helperText: 'Anschluss (eingetragenes Gerät) oder eigenes Netz', border: _rahmen),
                    items: [for (final z in ziele) DropdownMenuItem(value: z.wert, child: Text(z.titel, overflow: TextOverflow.ellipsis))],
                    onChanged: _arbeitet ? null : (v) => setState(() => _ziel = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ip,
                    autocorrect: false,
                    style: _fest,
                    decoration: const InputDecoration(labelText: 'IPv4 des Geräts (am Anschluss eingetragen oder im eigenen Netz)', border: _rahmen),
                  ),
                  const SizedBox(height: 12),
                  FormularRaster(spalten: 2, children: [
                    TextField(controller: _port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Port am Gerät', border: _rahmen)),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('pfa-protokoll'),
                      initialValue: _protokoll,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Protokoll', border: _rahmen),
                      items: const [
                        DropdownMenuItem(value: 'tcp', child: Text('TCP')),
                        DropdownMenuItem(value: 'udp', child: Text('UDP')),
                        DropdownMenuItem(value: 'beide', child: Text('TCP + UDP')),
                      ],
                      onChanged: _arbeitet ? null : (v) => setState(() => _protokoll = v ?? 'tcp'),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('pfa-umfang'),
                    initialValue: _umfang,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Umfang',
                      helperText: 'Geräte an allgemeinen Anschlüssen: nur im Rosenweg-Netz – «aus dem Internet» lehnt der Server ab (auch beim Bewilligen).',
                      helperMaxLines: 3,
                      border: _rahmen,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'gbt', child: Text('nur im Rosenweg-Netz')),
                      DropdownMenuItem(value: 'internet', child: Text('aus dem Internet (und aus den gewählten Häusern)', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _arbeitet ? null : (v) => setState(() => _umfang = v ?? 'gbt'),
                  ),
                  const SizedBox(height: 12),
                  Text('Aus welchen Häusern im Rosenweg-Netz (bei «nur im Rosenweg-Netz» mindestens eines)', style: t.labelLarge),
                  _HausWahl(haeuser: widget.haeuser, gewaehlt: _haeuser, gesperrt: _arbeitet, aendern: (n) => setState(() => _haeuser = n)),
                  TextField(controller: _ip6, autocorrect: false, style: _fest, decoration: const InputDecoration(labelText: 'IPv6 des Geräts (optional)', border: _rahmen)),
                  const SizedBox(height: 12),
                  TextField(controller: _bez, maxLength: 80, decoration: const InputDecoration(labelText: 'Bezeichnung', border: _rahmen)),
                  if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(_gesendet ? false : null), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet || ziele == null ? null : _senden, child: Text(_arbeitet ? 'Richte ein …' : 'Anlegen und einrichten')),
      ],
    );
  }
}
