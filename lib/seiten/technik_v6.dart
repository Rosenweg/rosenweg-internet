// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_anschluss.dart';
import '../daten_technik_ports.dart' show tkFehlerText, tkZeit;
import '../daten_technik_v6.dart';
import '../texte.dart';
import 'technik_senden.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Rueckfrage mit den Folgen, dann ausfuehren. `gefragt` = der Server wurde gefragt (auch bei einem
/// Fehler; der Aufrufer laedt neu), `wert` = das Ergebnis, wenn es ging.
Future<({bool gefragt, T? wert})> _v6Aktion<T>(
  BuildContext context, {
  required String titel,
  required String zusammenfassung,
  required List<String> folgen,
  required Future<T> Function(String? grund) aktion,
  String? grundLabel,
  required String ja,
  bool gefaehrlich = true,
}) async {
  T? wert;
  try {
    final r = await heikleAktion<T>(context,
        titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, grundLabel: grundLabel, grundPflicht: grundLabel != null, ja: ja, gefaehrlich: gefaehrlich, aktion: aktion);
    if (r.abgebrochen) return (gefragt: false, wert: null);
    wert = r.wert;
  } catch (e) {
    if (context.mounted) tkZeigeFehler(context, e);
  }
  return (gefragt: true, wert: wert);
}

/// «Bewilligen» eines IPv6-/60: Rueckfrage der Seite, dann vergibt der Server das naechste freie /60
/// und legt die Route an [nextHop] an. Die Seite nimmt [nextHop] aus ihrem Feld; wer keines hat, gibt
/// den Vorschlag des Servers mit. true = der Server wurde gefragt, der Aufrufer laedt neu. Mit
/// [neuLaden] laedt die Funktion selbst, bevor sie die Vergabe meldet – der Aufrufer laedt dann nicht nochmals.
Future<bool> tkV6Bewilligen(BuildContext context, IspApi api, TkV6Antrag a, {required String nextHop, Future<void> Function()? neuLaden}) async {
  final nh = nextHop.trim();
  if (nh.isEmpty) {
    zeigeMeldung(context, 'Next Hop fehlt.', fehler: true);
    return false;
  }
  final r = await _v6Aktion<TkV6Vergabe>(context,
      titel: 'Antrag #${a.id} bewilligen?',
      zusammenfassung: '${a.titel} · ${a.ortText}',
      folgen: [
        'Das nächste freie /60 im Block des Hauses wird vergeben${a.naechstesPraefix != null ? ' (voraussichtlich ${a.naechstesPraefix})' : ''}.',
        'Auf der UDM wird die Route dafür an $nh angelegt.',
      ],
      ja: Tun.bewilligen,
      gefaehrlich: false,
      aktion: (_) => api.tkV6Bestaetigen(a.id, nh));
  if (!r.gefragt) return false;
  if (context.mounted) await neuLaden?.call();
  final v = r.wert;
  if (v != null && context.mounted) zeigeMeldung(context, v.text);
  return true;
}

/// «Ablehnen» eines IPv6-Antrags, mit Grund. true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkV6Ablehnen(BuildContext context, IspApi api, TkV6Antrag a) async => (await _v6Aktion<bool>(context,
        titel: 'Antrag #${a.id} ablehnen?',
        zusammenfassung: '${a.titel} · ${a.ortText}',
        folgen: const ['Der Bewohner sieht die Ablehnung und den Grund.', 'Es wird kein Präfix vergeben.'],
        grundLabel: 'Grund der Ablehnung (sieht der Bewohner)',
        ja: Tun.ablehnen,
        aktion: (grund) async {
          await api.tkV6Ablehnen(a.id, grund ?? '');
          return true;
        }))
    .gefragt;

/// Reiter «IPv6 Client-Router» der Technik: Antraege auf ein /60 bestaetigen (vergibt das naechste
/// freie im Block des Hauses und legt die Route auf der UDM an) oder ablehnen, bei aktiven den
/// Next Hop aendern oder das Praefix entziehen, ohne Antrag direkt vergeben.
class TkV6Seite extends StatefulWidget {
  const TkV6Seite({super.key, required this.api, required this.fehlerAnzeige, this.offen});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;
  final ValueChanged<int>? offen;

  @override
  State<TkV6Seite> createState() => _TkV6SeiteState();
}

class _TkV6SeiteState extends State<TkV6Seite> {
  TkV6Daten? _daten;
  Object? _fehler;

  /// Next Hop je offenem Antrag; vorbelegt mit dem Vorschlag des Servers.
  final _nextHop = <int, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    for (final c in _nextHop.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.tkV6Antraege();
      if (!mounted) return;
      final offene = {for (final a in d.antraege) if (a.offen) a.id};
      for (final id in _nextHop.keys.where((id) => !offene.contains(id)).toList()) {
        _nextHop.remove(id)!.dispose();
      }
      for (final a in d.antraege) {
        if (a.offen) _nextHop.putIfAbsent(a.id, () => TextEditingController(text: a.vorschlag?.nextHop ?? ''));
      }
      setState(() => _daten = d);
      widget.offen?.call(d.offen);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden (wie im Web).
  Future<T?> _aktion<T>({
    required String titel,
    required String zusammenfassung,
    required List<String> folgen,
    required Future<T> Function(String? grund) aktion,
    String? grundLabel,
    required String ja,
    bool gefaehrlich = true,
  }) async {
    final r = await _v6Aktion<T>(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, aktion: aktion, grundLabel: grundLabel, ja: ja, gefaehrlich: gefaehrlich);
    if (!r.gefragt) return null;
    if (mounted) await _laden();
    return r.wert;
  }

  Future<void> _bestaetigen(TkV6Antrag a) => tkV6Bewilligen(context, widget.api, a, nextHop: _nextHop[a.id]?.text ?? '', neuLaden: _laden);

  Future<void> _ablehnen(TkV6Antrag a) async {
    if (await tkV6Ablehnen(context, widget.api, a) && mounted) await _laden();
  }

  Future<void> _entziehen(TkV6Antrag a) => _aktion<bool>(
      titel: 'Präfix von Antrag #${a.id} entziehen?',
      zusammenfassung: '${a.titel} · ${a.praefix ?? '?'}',
      folgen: const ['Die Route auf der UDM wird gelöscht.', 'Das /60 ist danach frei; der Router des Bewohners verliert sein IPv6-Präfix.'],
      ja: Tun.entziehen,
      aktion: (_) async {
        await widget.api.tkV6Entziehen(a.id);
        return true;
      });

  Future<void> _nextHopAendern(TkV6Antrag a) async {
    final ok = await tkDialog<bool>(context: context, builder: (_) => _NextHopDialog(api: widget.api, antrag: a));
    if (ok != null && mounted) await _laden();
  }

  Future<void> _direkt() async {
    final v = await tkDialog<Object>(context: context, builder: (_) => _DirektDialog(api: widget.api));
    if (v == null || !mounted) return;
    await _laden();
    if (v is TkV6Vergabe && mounted) zeigeMeldung(context, v.text);
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final d = _daten;
    if (d == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final leise = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
            'Wenn Sie bewilligen, bekommt der Router das nächste freie /60 aus dem Bereich des Hauses. '
            'Auf der UDM Rosenweg entsteht dazu die Route /60 › Next Hop. '
            'Der Next Hop ist die globale WAN-Adresse des Routers. Prüfen Sie sie vor dem Bewilligen. '
            'Entziehen löscht die Route und gibt das /60 frei. '
            '«Direkt anlegen» vergibt ohne Antrag (eingetragenes Gerät oder Router am Anschluss).',
            style: leise),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _direkt, icon: const Icon(Icons.add), label: const Text('Direkt anlegen'))),
        const SizedBox(height: 8),
        if (d.antraege.isEmpty) Text('Keine Anträge.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final a in d.antraege)
          Card(
            key: ValueKey('v6c-${a.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text('#${a.id} ${a.titel}', style: t.titleSmall)),
                  StatusSchild(Stand.von(a.status, kurz: true), art: a.statusArt),
                ]),
                Text('von ${a.erstelltVon ?? '?'} · ${tkZeit(a.erstellt)}', style: leise),
                const SizedBox(height: 4),
                Text(a.ortText, style: t.bodySmall),
                SelectableText(a.geraetText, style: _fest.merge(t.bodySmall).copyWith(color: a.ip == null ? f.error : null)),
                if (a.praefix != null) SelectableText('Präfix ${a.praefix}${a.status == 'entzogen' ? ' (frei)' : ''}', style: _fest.merge(t.bodySmall)),
                if (a.nextHop != null) SelectableText('Next Hop ${a.nextHop}', style: _fest.merge(t.bodySmall)),
                if (a.bearbeitetVon != null) Text('${a.status == 'aktiv' ? Stand.bewilligtKurz : Stand.von(a.status, kurz: true)} durch ${a.bearbeitetVon} · ${tkZeit(a.bearbeitetAm)}', style: leise),
                if (a.grund != null) Text('Ablehnung: ${a.grund}', style: t.bodySmall?.copyWith(color: f.error)),
                if (a.offen) ..._vergabe(a, t, f),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                    if (a.offen) ...[
                      TextButton(onPressed: () => _bestaetigen(a), child: const Text(Tun.bewilligen)),
                      TextButton(onPressed: () => _ablehnen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.ablehnen)),
                    ],
                    if (a.aktiv) ...[
                      TextButton(onPressed: () => _nextHopAendern(a), child: const Text('Next Hop ändern')),
                      TextButton(onPressed: () => _entziehen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.entziehen)),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
  }

  /// Offener Antrag: welches /60 vergeben wuerde, das Feld fuer den Next Hop und wie verlaesslich der Vorschlag ist.
  List<Widget> _vergabe(TkV6Antrag a, TextTheme t, ColorScheme f) {
    final v = a.vorschlag ?? const TkV6Vorschlag();
    final feld = _nextHop[a.id];
    return [
      const Divider(height: 20),
      Text('Vergabe: ${a.naechstesPraefix ?? '— kein freies /60 im Haus —'} (nächstes freies, wird beim Bewilligen festgelegt)', style: t.bodySmall),
      const SizedBox(height: 8),
      TextField(
        key: ValueKey('v6c-nh-${a.id}'),
        controller: feld,
        autocorrect: false,
        enableSuggestions: false,
        style: _fest,
        decoration: const InputDecoration(labelText: 'Next Hop (globale WAN-Adresse des Routers)', hintText: '2a02:16a:1400:…', border: _rahmen, isDense: true),
      ),
      const SizedBox(height: 4),
      Text(v.zeile, style: t.bodySmall?.copyWith(color: v.quelleArt.farbe(f))),
      if (v.gesehen.isNotEmpty)
        Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Gesehen:', style: t.bodySmall),
          for (final x in v.gesehen) ActionChip(label: Text(x, style: _fest.merge(t.bodySmall)), tooltip: 'Als Next Hop übernehmen', onPressed: () => feld?.text = x),
        ]),
      Text('Hausnetz: ${v.hausnetz ?? 'unbekannt'}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
    ];
  }
}

/// «Next Hop ändern» bei einem aktiven Praefix. Der Dialog sagt, was passiert; true = geaendert,
/// false = der Server hat geantwortet, aber nichts geaendert (Liste trotzdem neu laden).
class _NextHopDialog extends StatefulWidget {
  const _NextHopDialog({required this.api, required this.antrag});
  final IspApi api;
  final TkV6Antrag antrag;

  @override
  State<_NextHopDialog> createState() => _NextHopDialogState();
}

class _NextHopDialogState extends State<_NextHopDialog> {
  late final _feld = TextEditingController(text: widget.antrag.nextHop ?? '');
  bool _arbeitet = false;
  bool _gesendet = false;
  String? _fehler;

  @override
  void dispose() {
    _feld.dispose();
    super.dispose();
  }

  Future<void> _senden() async {
    final nh = _feld.text.trim();
    if (nh.isEmpty) {
      setState(() => _fehler = 'Next Hop fehlt.');
      return;
    }
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await tkSenden(context, () => widget.api.tkV6NextHop(widget.antrag.id, nh));
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _gesendet = true;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Next Hop von Antrag #${a.id} ändern'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${a.titel} · ${a.praefix ?? '?'}', style: t.bodySmall),
            const SizedBox(height: 4),
            Text('Die Route auf der UDM zeigt nach dem Speichern sofort auf die neue Adresse. Stimmt sie nicht, hat der Router des Bewohners kein IPv6 mehr.', style: t.bodySmall),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('v6c-nh-neu'),
              controller: _feld,
              autocorrect: false,
              enableSuggestions: false,
              style: _fest,
              enabled: !_arbeitet,
              decoration: const InputDecoration(labelText: 'Neuer Next Hop (globale WAN-Adresse des Routers)', border: _rahmen),
            ),
            if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(_gesendet ? false : null), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Stelle um …' : 'Route umstellen')),
      ],
    );
  }
}

/// «Direkt anlegen» (gleich bestaetigt): Anschluss › Geraet (Reservierung oder Router am Anschluss) › Next Hop.
/// Ergebnis: [TkV6Vergabe] = vergeben; false = der Server hat geantwortet, aber nichts vergeben.
class _DirektDialog extends StatefulWidget {
  const _DirektDialog({required this.api});
  final IspApi api;

  @override
  State<_DirektDialog> createState() => _DirektDialogState();
}

class _DirektDialogState extends State<_DirektDialog> {
  List<TkAnschluss>? _anschluesse;
  int? _anschluss;
  TkV6Geraete? _geraete;
  bool _laedtGeraete = false;
  String? _mac;
  final _feld = TextEditingController();
  bool _arbeitet = false;
  bool _gesendet = false;
  String? _fehler;

  @override
  void initState() {
    super.initState();
    widget.api.tkAnschluesse().catchError((Object _) => const <TkAnschluss>[]).then((s) {
      if (mounted) setState(() => _anschluesse = s);
    });
  }

  @override
  void dispose() {
    _feld.dispose();
    super.dispose();
  }

  TkV6Geraet? get _geraet => _geraete?.geraete.where((g) => g.mac == _mac).firstOrNull;

  Future<void> _anschlussWaehlen(int? id) async {
    setState(() {
      _anschluss = id;
      _geraete = null;
      _mac = null;
      _fehler = null;
      _laedtGeraete = id != null;
    });
    _feld.clear();
    if (id == null) return;
    try {
      final g = await widget.api.tkV6Geraete(id);
      if (!mounted || _anschluss != id) return;
      setState(() {
        _geraete = g;
        _laedtGeraete = false;
        _mac = g.geraete.firstOrNull?.mac;
      });
      _feld.text = g.geraete.firstOrNull?.vorschlag.nextHop ?? '';
    } catch (e) {
      if (!mounted || _anschluss != id) return;
      setState(() {
        _laedtGeraete = false;
        _fehler = tkFehlerText(e);
      });
    }
  }

  Future<void> _senden() async {
    final sid = _anschluss;
    final g = _geraet;
    final nh = _feld.text.trim();
    if (sid == null || g == null) {
      setState(() => _fehler = 'Anschluss und Gerät wählen.');
      return;
    }
    if (nh.isEmpty) {
      setState(() => _fehler = 'Next Hop fehlt.');
      return;
    }
    final ja = await frageHeikel(context,
        titel: 'IPv6-/60 vergeben und routen?',
        zusammenfassung: 'Anschluss #$sid · ${g.titel}',
        folgen: [
          'Das nächste freie /60 im Block des Hauses wird ohne Antrag vergeben${_geraete?.naechstesPraefix != null ? ' (voraussichtlich ${_geraete!.naechstesPraefix})' : ''}.',
          'Auf der UDM wird die Route dafür an $nh angelegt.',
        ],
        ja: 'Vergeben',
        gefaehrlich: false);
    if (ja == null || !mounted) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      final v = await tkSenden(context, () => widget.api.tkV6Anlegen(anschluss: sid, mac: g.mac, nextHop: nh));
      if (mounted) Navigator.of(context).pop<Object>(v);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop<Object>(false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _gesendet = true;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final anschluesse = _anschluesse;
    final geraete = _geraete;
    final v = _geraet?.vorschlag;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      title: const Text('IPv6-/60 direkt vergeben'),
      content: SizedBox(
        width: 480,
        child: anschluesse == null
            ? const SizedBox(height: 120, child: LadeAnzeige())
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 4),
                  DropdownButtonFormField<int>(
                    key: const ValueKey('v6cd-anschluss'),
                    initialValue: _anschluss,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Anschluss', border: _rahmen),
                    hint: const Text('— wählen —'),
                    items: [
                      for (final s in anschluesse)
                        if (s.id != null) DropdownMenuItem(value: s.id, child: Text('#${s.id} ${s.wohnung ?? ''}'.trim(), overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _arbeitet ? null : _anschlussWaehlen,
                  ),
                  const SizedBox(height: 12),
                  if (_laedtGeraete)
                    const SizedBox(height: 56, child: LadeAnzeige())
                  else if (geraete == null)
                    Text(_anschluss == null ? 'Gerät: zuerst den Anschluss wählen.' : 'Die Geräte liessen sich nicht laden.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant))
                  else if (geraete.geraete.isEmpty)
                    Text('Gerät: Am Anschluss ist kein Gerät eingetragen und kein Router.', style: t.bodySmall?.copyWith(color: f.error))
                  else
                    DropdownButtonFormField<String>(
                      key: ValueKey('v6cd-geraet-$_anschluss'),
                      initialValue: _mac,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Gerät', border: _rahmen),
                      items: [for (final g in geraete.geraete) DropdownMenuItem(value: g.mac, child: Text(g.titel, overflow: TextOverflow.ellipsis))],
                      onChanged: _arbeitet
                          ? null
                          : (m) {
                              setState(() => _mac = m);
                              _feld.text = _geraet?.vorschlag.nextHop ?? '';
                            },
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('v6cd-nh'),
                    controller: _feld,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: _fest,
                    enabled: !_arbeitet,
                    decoration: const InputDecoration(labelText: 'Next Hop (globale WAN-Adresse des Routers)', hintText: '2a02:16a:1400:…', border: _rahmen),
                  ),
                  if (geraete != null) ...[
                    const SizedBox(height: 8),
                    Text('Vergabe: ${geraete.naechstesPraefix ?? '— kein freies /60 im Haus —'}', style: t.bodySmall),
                    if (v != null) Text('Next Hop ${v.zeile}', style: t.bodySmall?.copyWith(color: v.quelleArt.farbe(f))),
                  ],
                  if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop<Object>(_gesendet ? false : null), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet || anschluesse == null ? null : _senden, child: Text(_arbeitet ? 'Vergebe …' : 'Vergeben und routen')),
      ],
    );
  }
}
