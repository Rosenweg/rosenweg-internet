// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_vxlan.dart';
import '../texte.dart';

/// VXLAN (Expertenfunktion): eigene Netze ueber den Usernetz-Router mit Gegenstellen verbinden.
/// Eine Wohnung besitzt das VXLAN, andere koennen eingeladen werden. Alle Regeln prueft der
/// Server; die Seite zeigt, was er liefert, und bietet nur an, was er der Rolle erlaubt.
///
/// [technik]: Sicht des ISP-Admins – alle VXLANs, die Technik handelt ausdruecklich als Technik
/// (direkte Eintraege ohne Antrag, «Technik übernimmt», «neu abgleichen»). Der Server gibt das nur
/// Technik/Praesident. [eingebettet]: ohne eigenen Rahmen, als Abschnitt in einer anderen Liste.
class VxlanSeite extends StatefulWidget {
  const VxlanSeite({super.key, required this.api, this.technik = false, this.eingebettet = false, this.fehlerAnzeige});
  final IspApi api;
  final bool technik;
  final bool eingebettet;

  /// Eingebettet: Fehler beim Laden so zeigen wie die umgebende Seite (z. B. 403 der Technik).
  final Widget Function(Object fehler, VoidCallback nochmals)? fehlerAnzeige;

  @override
  State<VxlanSeite> createState() => _VxlanSeiteState();
}

class _VxlanSeiteState extends State<VxlanSeite> {
  List<Vxlan>? _vxlans;
  VxZustimmungen _zu = const VxZustimmungen();
  bool _zuFehlt = false;
  List<VpnOption> _einheiten = const [];
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      // Future.wait reicht den Fehler des Servers unveraendert durch (403 der Technik bleibt erkennbar).
      // Wie im Web bleibt die Liste stehen, wenn nur die Zustimmungen nicht laden – mit Hinweis.
      var zuFehlt = false;
      final r = await Future.wait<Object>([
        widget.api.vxlans(technik: _t),
        widget.api.vxZustimmungen(technik: _t).catchError((Object _) {
          zuFehlt = true;
          return const VxZustimmungen();
        }),
        // die Technik waehlt die Wohnung per Nummer, nicht aus den eigenen Einheiten
        _t ? Future.value(const <VpnOption>[]) : widget.api.vpnOptionen(),
      ]);
      final v = r[0] as ({List<Vxlan> vxlans, String schleifeHinweis});
      final z = r[1] as VxZustimmungen;
      final o = r[2] as List<VpnOption>;
      final ids = <int>{};
      if (mounted) {
        setState(() {
          _vxlans = v.vxlans;
          _zu = z;
          _zuFehlt = zuFehlt;
          _einheiten = [for (final x in o) if (x.wohnungId != null && ids.add(x.wohnungId!)) x];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  bool get _t => widget.technik;

  String _einheit(int id, [Vxlan? v]) => _einheiten.where((e) => e.wohnungId == id).firstOrNull?.name ?? v?.wohnungName(id) ?? 'Wohnung $id';

  /// Fuehrt [tun] aus, zeigt Fehler des Servers und laedt neu. Meldet der Router nach dem Speichern
  /// einen Fehler, steht das da (wie im Web) statt der Erfolgsmeldung.
  Future<void> _tun(Future<String?> Function() tun, {String? danach}) async {
    try {
      final router = await tun();
      if (mounted && (router ?? danach) != null) zeigeMeldung(context, router ?? danach!, fehler: router != null);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
  }

  Future<int?> _einheitWaehlen(String titel, List<int> wahl, [Vxlan? v]) async {
    if (wahl.length == 1) return wahl.first;
    return showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(title: Text(titel), children: [
        for (final w in wahl) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, w), child: Text(_einheit(w, v))),
      ]),
    );
  }

  /// Technik: die Wohnung per Nummer, wie im ISP-Admin.
  Future<int?> _wohnungFragen() async {
    final c = TextEditingController();
    final w = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verbindung direkt anlegen'),
        content: TextField(
          key: const ValueKey('vx-wohnung-id'),
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Wohnung (ID)',
            helperText: 'Besitzerin, bzw. bei «Besitz: Technik» die Wohnung für Router und Quelle',
            helperMaxLines: 3,
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () {
              final n = RegExp(r'^\d+$').hasMatch(c.text.trim()) ? int.tryParse(c.text.trim()) : null;
              if (n != null) Navigator.pop(ctx, n);
            },
            child: const Text('Weiter'),
          ),
        ],
      ),
    );
    // Der Regler wird nicht von Hand entsorgt: der Dialog zeichnet beim Schliessen noch damit.
    return w;
  }

  /// Wie im Web: wer den Besitz annimmt, waehlt dabei seine Quelle. null = abgebrochen, leer = Vorgabe des Servers.
  Future<String?> _quelleFragen() async {
    final c = TextEditingController();
    final q = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quelle wählen'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Als neue Besitzerin geben Sie die Quelle der Verbindung an: eine freie Adresse aus dem Adressbereich Ihrer Wohnung. '
              'Der Router wird danach umgestellt.'),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Quelle (IP-Adresse)', helperText: 'Leer = die erste Adresse Ihrer Wohnung', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Besitz annehmen')),
        ],
      ),
    );
    return q;
  }

  Future<void> _besitzAnnehmen(int vxlan, int wohnung) async {
    final q = await _quelleFragen();
    if (q == null || !mounted) return;
    await _tun(() => widget.api.vxBesitzAnnehmen(vxlan, wohnung, quelle: q, technik: _t), danach: _t ? 'Der Besitz ist angenommen.' : 'Sie sind jetzt Besitzerin.');
  }

  /// [ohneWohnung]: die Technik bearbeitet ein VXLAN der Technik, in dem noch keine Wohnung dabei ist –
  /// im eigenen Namen (der Server schreibt die Person ins Protokoll), ohne Netze.
  Future<void> _formular({Vxlan? alt, bool ohneWohnung = false}) async {
    final int? w;
    if (ohneWohnung) {
      w = null;
    } else if (alt == null && _t) {
      w = await _wohnungFragen();
    } else {
      final wahl = alt == null ? [for (final e in _einheiten) e.wohnungId!] : alt.meineDabei;
      if (wahl.isEmpty) return;
      w = await _einheitWaehlen(alt == null ? 'Welche Wohnung besitzt die Verbindung?' : 'Für welche Wohnung?', wahl, alt);
    }
    if ((w == null && !ohneWohnung) || !mounted) return;
    final wohnung = w;
    final ok = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => VxlanFormularSeite(api: widget.api, wohnung: wohnung, alt: alt, technik: _t)));
    if (ok == null) return;
    await _laden();
    if (mounted) zeigeMeldung(context, ok);
  }

  Future<void> _loeschen(Vxlan v) async {
    if (!await frage(context, 'Verbindung löschen?', '„${v.titel}“ wird beim Router abgebaut. Die Netze darin verlieren die Verbindung zu den Gegenstellen.', ja: Tun.loeschen, gefaehrlich: true)) return;
    await _tun(() => widget.api.vxLoeschen(v.id, technik: _t), danach: 'Die Verbindung ist gelöscht.');
  }

  Future<void> _austreten(Vxlan v, VxWohnung w) async {
    if (!await frage(context, 'Verbindung verlassen?', '${w.bezeichnung} verlässt „${v.titel}“. Ihre Netze fallen aus dem VXLAN, ihre Zustimmungen gelten nicht mehr.', ja: 'Verlassen', gefaehrlich: true)) return;
    await _tun(() => widget.api.vxWohnungEntfernen(v.id, w.id, technik: _t));
  }

  Future<void> _entfernen(Vxlan v, VxWohnung w) async {
    final t = w.angenommen ? '${w.bezeichnung} wird aus „${v.titel}“ herausgenommen. Ihre Netze sind danach nicht mehr verbunden.' : 'Die Einladung an ${w.bezeichnung} wird zurückgezogen.';
    if (!await frage(context, w.angenommen ? 'Wohnung herausnehmen?' : 'Einladung zurückziehen?', t, ja: w.angenommen ? 'Herausnehmen' : Tun.zurueckziehen, gefaehrlich: true)) return;
    await _tun(() => widget.api.vxWohnungEntfernen(v.id, w.id, technik: _t));
  }

  Future<void> _uebergeben(Vxlan v, VxWohnung w) async {
    final rest = _t ? 'Die Wohnung muss die Übergabe annehmen.' : 'Ihre Wohnung bleibt als Teilnehmerin dabei.';
    if (!await frage(context, 'Besitz übergeben?', '${w.bezeichnung} wird Besitzerin von „${v.titel}“, sobald sie annimmt. $rest', ja: 'Übergeben')) return;
    await _tun(() => widget.api.vxBesitzUebergeben(v.id, w.id, technik: _t), danach: 'Die Übergabe wartet auf die Annahme.');
  }

  Future<void> _technikUebernimmt(Vxlan v) async {
    if (!await frage(context, 'Technik übernimmt?', 'Die Technik übernimmt den Besitz von „${v.titel}“. Die Wohnung bleibt Teilnehmerin und sieht einen Vermerk.', ja: 'Übernehmen')) return;
    await _tun(() => widget.api.vxTechnikUebernimmt(v.id), danach: 'Die Verbindung gehört jetzt der Technik.');
  }

  Future<void> _abgleich(Vxlan v) async {
    if (!await frage(context, 'Neu abgleichen?', '„${v.titel}“ (VNI ${v.vni}) wird neu auf den Router gebracht: Brücke, Tunnel und Zustimmungen werden nach dem Stand im Portal gesetzt.', ja: 'Abgleichen')) return;
    await _tun(() => widget.api.vxAbgleich(v.id), danach: 'Der Router ist abgeglichen.');
  }

  /// Entscheid ueber eine Gegenstelle; «nein» fragt nach (wie im Web), weil sie dann aus dem VXLAN faellt.
  Future<void> _gegenstelle(int vxlan, String adresse, String entscheid) async {
    if (entscheid == 'nein' && !await frage(context, 'Nicht zustimmen?', 'Die Gegenstelle $adresse bekommt keine Zustimmung (mehr). Sie fällt aus der Verbindung.', ja: 'Nicht zustimmen', gefaehrlich: true)) return;
    await _tun(() => widget.api.vxGegenstelleEntscheid(vxlan, adresse, entscheid, technik: _t));
  }

  Future<void> _einladen(Vxlan v) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wohnung einladen'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Bezeichnung der Wohnung', hintText: 'z. B. 9.EG.3', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Einladen')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await _tun(() => widget.api.vxEinladen(v.id, name, technik: _t), danach: 'Die Einladung ist verschickt. Wer in der Wohnung wohnt, nimmt sie hier an.');
  }

  @override
  Widget build(BuildContext context) {
    final v = _vxlans;
    if (widget.eingebettet) {
      if (_fehler != null) {
        final e = _fehler!;
        // Eingebettet steht die Liste in einer Scroll-Liste: der Hinweis darf selbst nicht scrollen
        if (widget.eingebettet) {
          final rolle = e is KeineBerechtigung;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Hinweis(rolle ? 'Dieser Bereich ist nur für Technik und Präsident. Wenn das nicht stimmt, melden Sie sich bitte bei der Technik.' : 'Die Verbindungen liessen sich nicht laden. ${fehlerSatz(e).satz}',
                art: rolle ? HinweisArt.warnung : HinweisArt.fehler),
            TextButton(onPressed: _laden, child: const Text('Nochmals versuchen')),
          ]);
        }
        return widget.fehlerAnzeige?.call(e, _laden) ?? FehlerAnzeige(text: fehlerText(e), nochmals: _laden);
      }
      if (v == null) return const Padding(padding: EdgeInsets.all(16), child: LadeAnzeige());
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: _inhalt(context, v));
    }
    return Scaffold(
      appBar: AppBar(title: Text(mitFach(Wort.netzeVerbindenKurz, Wort.netzeVerbindenFach))),
      body: _fehler != null
          ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
          : v == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: RefreshIndicator(
                    onRefresh: _laden,
                    child: ListView(padding: const EdgeInsets.all(16), children: _inhalt(context, v)),
                  ),
                ),
    );
  }

  List<Widget> _inhalt(BuildContext context, List<Vxlan> v) {
    final t = Theme.of(context).textTheme;
    return [
      if (_t) ...[
        // Wrap: am Handy rutschen die Knöpfe unter den Titel statt über den Rand
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
          Text(mitFachImmer('Verbindungen', Wort.netzeVerbindenFach), style: t.titleMedium),
          Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Neu laden', onPressed: _laden, icon: const Icon(Icons.refresh)),
            FilledButton.icon(onPressed: _formular, icon: const Icon(Icons.add), label: const Text('Verbindung direkt anlegen')),
          ]),
        ]),
        const SizedBox(height: 4),
        Text(
            'Eine Verbindung ist eine Brücke zwischen eigenen Netzen einer oder mehrerer Wohnungen (VXLAN auf dem Usernetz-Router). Direkt angelegt oder geändert wirkt sofort, '
            'ohne Antrag. Bearbeiten öffnet das Formular für die jeweilige Wohnung.',
            style: t.bodySmall),
      ] else
        const Erklaerung('Für Fortgeschrittene: Eine Verbindung (VXLAN) verbindet eigene Netze in verschiedenen Wohnungen, '
            'als lägen sie am selben Kabel. Eine Wohnung besitzt die Verbindung und kann andere Wohnungen einladen.'),
      const SizedBox(height: 12),
      if (_zuFehlt) ...[
        const Hinweis('Die Zustimmungen lassen sich gerade nicht laden – was auf einen Entscheid wartet, fehlt hier.', art: HinweisArt.warnung),
        const SizedBox(height: 12),
      ],
      if (!_zu.leer) ...[_zustimmungen(context), const SizedBox(height: 12)],
      if (v.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Noch keine Verbindung.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
      for (final x in v) _karte(context, x),
      if (_t)
        const SizedBox.shrink()
      else if (_einheiten.isEmpty)
        const Text('Für Sie ist keine Wohnung im Rosenweg erfasst, zu der eine Verbindung gehören könnte.')
      else
        Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: _formular, icon: const Icon(Icons.add), label: const Text('Verbindung anlegen'))),
    ];
  }

  Widget _zustimmungen(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget zeile(String text, List<Widget> knoepfe) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(text), Wrap(spacing: 4, children: knoepfe)]),
        );
    return Abschnitt(
      titel: _t ? 'Zustimmungen' : 'Wartet auf Sie',
      symbol: Icons.how_to_vote_outlined,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final u in _zu.uebergaben)
          zeile('${u['besitzer_bezeichnung'] ?? 'Die Besitzerin'} möchte Ihnen „${u['vxlan_name'] ?? 'VXLAN ${u['vni']}'}“ übergeben (an ${u['bezeichnung'] ?? 'Ihre Wohnung'}).', [
            TextButton(
              onPressed: () => _besitzAnnehmen(u['vxlan_id'] as int, u['wohnung_id'] as int),
              child: const Text('Annehmen'),
            ),
            TextButton(onPressed: () => _tun(() => widget.api.vxBesitzAblehnen(u['vxlan_id'] as int, technik: _t)), child: const Text('Ablehnen')),
          ]),
        for (final a in _zu.aenderungen)
          zeile('Änderungsantrag von ${a.wohnung} für „${a.vxlanName ?? 'VXLAN'}“: ${a.text}', [
            TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(a.vxlan, a.id, ja: true, technik: _t)), child: const Text('Bewilligen')),
            TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(a.vxlan, a.id, ja: false, technik: _t)), child: const Text('Ablehnen')),
          ]),
        for (final g in _zu.gegenstellen)
          zeile(
              [
                if (_t)
                  '„${g['vxlan_name'] ?? 'VXLAN ${g['vni']}'}“ (VNI ${g['vni']}) von ${g['besitzer_bezeichnung'] ?? '—'}: Gegenstelle ${g['adresse']}'
                      '${g['bezeichnung'] != null ? ' (${g['bezeichnung']})' : ''} im Adressbereich von ${g['fuer_bezeichnung'] ?? 'Technik'} – ${_freigabeText(g['freigabe'])}.'
                else
                  '„${g['vxlan_name'] ?? 'VXLAN ${g['vni']}'}“ (${g['besitzer_bezeichnung'] ?? 'Besitzerin unbekannt'}) möchte die Adresse ${g['adresse']} '
                      'aus dem Adressbereich von ${g['fuer_bezeichnung'] ?? 'Ihrer Wohnung'} als Gegenstelle nutzen.'
                      '${g['freigabe'] == 'frei' ? (g['durch_technik'] == true ? '' : ' Sie haben zugestimmt.') : ''}',
                if (g['durch_technik'] == true && g['freigabe'] == 'frei')
                  'Von der Technik für die Wohnung zugestimmt${g['vermerk'] is Map && (g['vermerk'] as Map)['am'] != null ? ' am ${vxZeit((g['vermerk'] as Map)['am'])}' : ''}.',
                if (g['besitz'] == 'wohnung' && g['zustimmung_wohnung_id'] == null) 'Zustimmen macht die Technik zur Besitzerin.',
              ].join(' '),
              [
                if (g['freigabe'] != 'frei') TextButton(onPressed: () => _gegenstelle(g['vxlan_id'] as int, '${g['adresse']}', 'ja'), child: const Text('Zustimmen')),
                TextButton(
                  onPressed: () => _gegenstelle(g['vxlan_id'] as int, '${g['adresse']}', 'nein'),
                  child: Text(g['freigabe'] == 'frei' ? 'Zustimmung zurückziehen' : 'Ablehnen'),
                ),
              ]),
        const SizedBox(height: 4),
        Text(
            _t
                ? 'Als Technik entscheiden Sie hier auch für eine Wohnung; sie sieht dazu einen Vermerk und kann die Zustimmung selbst zurückziehen.'
                : 'Eine Gegenstelle mit einer Adresse Ihrer Wohnung lässt der Router erst zu, wenn Sie zustimmen.',
            style: t.bodySmall),
      ]),
    );
  }

  static String _freigabeText(Object? f) => switch (f) { 'frei' => 'zugestimmt', 'wartet' => 'wartet auf Zustimmung', 'abgelehnt' => 'abgelehnt', _ => '$f' };

  Widget _karte(BuildContext context, Vxlan v) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const fest = TextStyle(fontFamily: 'monospace');
    final klein = t.bodySmall;
    return Container(
      key: ValueKey('vx-${v.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v.titel, style: t.titleSmall),
        Text(['VNI ${v.vni}', 'Besitzerin ${v.verwaist ? '— (gekündigt)' : (v.besitzerin ?? '—')}', ?v.router].join(' · '), style: klein),
        Text(
            [
              v.wireguard ? 'WireGuard (verschlüsselt)' : 'klar (unverschlüsselt)',
              'Quelle ${v.quelle ?? '—'}:${v.port ?? '—'}',
              'MTU ${v.mtu ?? '—'}',
              'MAC-Lernen ${v.lernen ? 'an' : 'aus'}',
            ].join(' · '),
            style: klein),
        if (v.wireguard) ...[
          Text('Schlüssel des Routers:', style: klein),
          SelectableText(v.routerSchluessel ?? 'noch nicht eingerichtet', style: fest.merge(klein)),
          if (v.transfernetz != null) Text('Transfernetz ${v.transfernetz} · VXLAN im Tunnel auf Port ${v.tunnelPort ?? vxlanTunnelPort}', style: klein),
        ],
        if (v.angehalten != null)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('Angehalten: ${v.angehalten} – bitte unter „Bearbeiten“ eine neue Quelle wählen.', style: TextStyle(color: f.error))),
        if (v.uebergabeAn != null)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Übergabe an ${v.uebergabeAn} wartet auf Annahme.'),
            if (v.istBesitzer) TextButton(onPressed: () => _tun(() => widget.api.vxBesitzAblehnen(v.id, technik: _t)), child: const Text('Übergabe zurückziehen')),
          ]),
        if (v.verwaist && v.meineDabei.isNotEmpty)
          TextButton(
            onPressed: () async {
              final w = await _einheitWaehlen('Mit welcher Wohnung übernehmen?', v.meineDabei, v);
              if (w != null && mounted) await _besitzAnnehmen(v.id, w);
            },
            child: const Text('Besitz übernehmen'),
          ),
        const SizedBox(height: 6),
        Text('Gegenstellen', style: t.labelLarge),
        if (v.gegenstellen.isEmpty) Text('keine', style: klein),
        for (final g in v.gegenstellen)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
            SelectableText(g.adresse, style: fest),
            if (g.transferIp != null) Text('› ${g.transferIp}', style: klein),
            if (g.bezeichnung != null) Text(g.bezeichnung!, style: klein),
            if (g.statusText != null) Text(g.statusText!, style: klein?.copyWith(color: g.freigabe == 'abgelehnt' ? f.error : f.tertiary)),
            if (g.freigabe == 'abgelehnt' && v.istBesitzer)
              TextButton(onPressed: () => _tun(() => widget.api.vxGegenstelleEntscheid(v.id, g.adresse, 'erneut', technik: _t)), child: const Text('Erneut anfragen')),
          ]),
        for (final a in v.aenderungen)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Änderungsantrag von ${a.wohnung}: ${a.text}', style: klein),
            if (v.istBesitzer) ...[
              TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(v.id, a.id, ja: true, technik: _t)), child: const Text('Bewilligen')),
              TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(v.id, a.id, ja: false, technik: _t)), child: const Text('Ablehnen')),
            ] else
              TextButton(onPressed: () => _tun(() => widget.api.vxAenderungZurueck(v.id, a.id, technik: _t)), child: const Text(Tun.antragZurueckziehen)),
          ]),
        const SizedBox(height: 6),
        Text('Netze', style: t.labelLarge),
        if (v.netze.isEmpty) Text('noch keine Netze', style: klein),
        for (final n in v.netze)
          Text(
              n.eigen
                  ? [n.name ?? 'Netz', if (n.vlan != null) 'VLAN ${n.vlan}', 'innen ${vxlanInnenText(n.innen)}', ?n.wohnung, ?n.status, ?n.vermerk].join(' · ')
                  : 'innen ${vxlanInnenText(n.innen)} · ${n.wohnung ?? 'andere Wohnung'}',
              style: klein),
        if (v.vermerke.isNotEmpty) ...[
          Text('Von der Technik für ${v.vermerke.length == 1 ? 'eine Wohnung' : 'Wohnungen'} geändert (${v.vermerke.length}):', style: klein),
          for (final m in v.vermerke) Text('• $m', style: klein),
          Text('Netze herausnehmen und Zustimmungen zurückziehen geht jederzeit selbst.', style: klein),
        ],
        const SizedBox(height: 6),
        Text('Wohnungen', style: t.labelLarge),
        for (final w in v.wohnungen)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${w.bezeichnung} (${w.id == v.besitzerWohnung ? 'Besitzerin' : (w.angenommen ? 'dabei' : 'eingeladen')})'),
            if (v.istBesitzer && w.id != v.besitzerWohnung) ...[
              TextButton(onPressed: () => _entfernen(v, w), child: Text(w.angenommen ? 'Herausnehmen' : 'Einladung zurückziehen')),
              if (w.angenommen && v.uebergabeAn == null) TextButton(onPressed: () => _uebergeben(v, w), child: const Text('Besitz übergeben')),
            ],
          ]),
        const Divider(),
        Wrap(spacing: 4, children: [
          if (v.meineDabei.isNotEmpty && !v.verwaist) TextButton.icon(onPressed: () => _formular(alt: v), icon: const Icon(Icons.edit_outlined), label: const Text('Bearbeiten')),
          // wie im ISP-Admin: gehoert das VXLAN der Technik und ist noch keine Wohnung dabei, aendert die Technik im eigenen Namen
          if (_t && v.besitzTechnik && v.meineDabei.isEmpty)
            Tooltip(
              message: 'Noch keine Wohnung dabei: die Technik ändert die Einstellungen im eigenen Namen (steht im Protokoll)',
              child: TextButton.icon(
                key: ValueKey('vx-bearbeiten-technik-${v.id}'),
                onPressed: () => _formular(alt: v, ohneWohnung: true),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Bearbeiten (Technik)'),
              ),
            ),
          if (v.istBesitzer) TextButton.icon(onPressed: () => _einladen(v), icon: const Icon(Icons.person_add_alt), label: const Text('Wohnung einladen')),
          for (final w in v.meineEingeladen)
            FilledButton.tonal(
              onPressed: () => _tun(() => widget.api.vxAnnehmen(v.id, w.id, technik: _t), danach: 'Einladung angenommen. Unter „Bearbeiten“ wählen Sie die Netze, die verbunden werden.'),
              child: Text('Einladung für ${w.bezeichnung} annehmen'),
            ),
          for (final w in v.meineAustritt) TextButton(onPressed: () => _austreten(v, w), child: Text('${w.bezeichnung} austreten')),
          if (v.istBesitzer) TextButton.icon(onPressed: () => _loeschen(v), icon: const Icon(Icons.delete_outline), label: const Text('Löschen')),
          if (_t && !v.besitzTechnik) TextButton(onPressed: () => _technikUebernimmt(v), child: const Text('Technik übernimmt')),
          if (_t) TextButton.icon(onPressed: () => _abgleich(v), icon: const Icon(Icons.sync), label: const Text('Neu abgleichen')),
        ]),
      ]),
    );
  }
}

class _GsZeile {
  _GsZeile([VxGegenstelle? g])
      : adresse = TextEditingController(text: g?.adresse ?? ''),
        schluessel = TextEditingController(text: g?.schluessel ?? ''),
        bezeichnung = TextEditingController(text: g?.bezeichnung ?? '');
  final TextEditingController adresse, schluessel, bezeichnung;
  String? adresseFehler, schluesselFehler;
  void weg() {
    adresse.dispose();
    schluessel.dispose();
    bezeichnung.dispose();
  }
}

/// VXLAN anlegen oder bearbeiten, aus Sicht der Einheit [wohnung]. Ergebnis: Meldung fuer die Liste.
/// Ohne [wohnung] nur die Technik fuer ein bestehendes VXLAN der Technik: Einstellungen ja, Netze nein.
class VxlanFormularSeite extends StatefulWidget {
  const VxlanFormularSeite({super.key, required this.api, required this.wohnung, this.alt, this.technik = false})
      : assert(wohnung != null || (alt != null && technik), 'ohne Wohnung nur die Technik und nur zum Bearbeiten');
  final IspApi api;
  final int? wohnung;
  final Vxlan? alt;

  /// Die Technik im ISP-Admin: handelt ausdruecklich als Technik, ohne Schleifen-Bestaetigung (Regel des Servers).
  final bool technik;

  @override
  State<VxlanFormularSeite> createState() => _VxlanFormularSeiteState();
}

class _VxlanFormularSeiteState extends State<VxlanFormularSeite> {
  VxFormular? _f;
  Object? _ladeFehler;
  late final _name = TextEditingController(text: widget.alt?.name ?? '');
  final _vni = TextEditingController(), _port = TextEditingController(), _mtu = TextEditingController();
  late bool _wg = widget.alt?.wireguard ?? true;
  late bool _lernen = widget.alt?.lernen ?? false;
  String? _quelle;
  late final List<_GsZeile> _gs = [for (final g in widget.alt?.gegenstellen ?? const <VxGegenstelle>[]) _GsZeile(g)];
  final _gewaehlt = <int, TextEditingController>{}; // Antrag -> Lage innen
  bool _schleifeOk = false;
  bool _besitzTechnik = false;
  bool _arbeitet = false;
  String? _nameFehler, _vniFehler, _portFehler, _mtuFehler, _netzFehler, _fehler;

  bool get _neu => widget.alt == null;

  /// Besitzerin (oder Technik) aendert direkt; eine Teilnehmerin stellt einen Antrag und setzt nur ihre Netze.
  /// Wie im Web entscheidet die Rolle, die der Server nennt.
  bool get _besitz => _neu || widget.alt!.istBesitzer;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    for (final c in [_name, _vni, _port, _mtu, ..._gewaehlt.values]) {
      c.dispose();
    }
    for (final g in _gs) {
      g.weg();
    }
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _ladeFehler = null);
    try {
      final f = await widget.api.vxFormular(widget.wohnung, vxlan: widget.alt?.id);
      if (!mounted) return;
      final a = widget.alt;
      setState(() {
        _f = f;
        _vni.text = '${a?.vni ?? f.vniVorschlag ?? ''}';
        _port.text = '${a?.port ?? (_wg ? f.portWireguard : f.portKlar) ?? ''}';
        _mtu.text = '${a?.mtu ?? (_wg ? f.mtuWireguard : f.mtuKlar)}';
        final ips = [for (final q in f.quellen) '${q['ip']}'];
        _quelle = a?.quelle ?? (f.quellen.where((q) => q['vorgabe'] == true).firstOrNull?['ip'] as String? ?? ips.firstOrNull);
        for (final n in f.netze) {
          if (a != null && n['vxlan_id'] == a.id) _gewaehlt[n['id'] as int] = TextEditingController(text: '${n['vxlan_innen']}' == 'untagged' ? '' : '${n['vxlan_innen'] ?? ''}');
        }
        if (_neu && _gs.isEmpty) _gs.add(_GsZeile());
      });
    } catch (e) {
      if (mounted) setState(() => _ladeFehler = e);
    }
  }

  void _unterlage(bool wg) {
    final f = _f!;
    setState(() {
      _wg = wg;
      _port.text = '${(wg ? f.portWireguard : f.portKlar) ?? ''}';
      _mtu.text = '${wg ? f.mtuWireguard : f.mtuKlar}';
    });
  }

  Future<void> _senden() async {
    final name = _name.text.trim();
    final netze = <Map<String, dynamic>>[];
    String? netzFehler;
    for (final e in _gewaehlt.entries) {
      final innen = vxlanInnenWert(e.value.text);
      if (innen == null) netzFehler = 'Nummer innen: leer lassen (ungetaggt) oder eine Zahl von 1 bis 4094.';
      netze.add({'antrag_id': e.key, 'innen': innen == null || innen == 'untagged' ? 'untagged' : int.parse(innen)});
    }
    if (netze.map((n) => '${n['innen']}').toSet().length != netze.length) netzFehler = 'Jede Nummer innen gibt es in der Verbindung nur einmal.';
    final zeilen = [for (final g in _gs) if (g.adresse.text.trim().isNotEmpty || g.schluessel.text.trim().isNotEmpty) g];
    setState(() {
      _fehler = null;
      _nameFehler = name.isEmpty ? null : fachNameFehler(name);
      _vniFehler = vxlanVniFehler(_vni.text);
      _portFehler = vxlanPortFehler(_port.text, wireguard: _wg);
      _mtuFehler = vxlanMtuFehler(_mtu.text);
      _netzFehler = netzFehler;
      for (final g in _gs) {
        g.adresseFehler = zeilen.contains(g) ? gegenstelleFehler(g.adresse.text) : null;
        g.schluesselFehler = zeilen.contains(g) && _wg ? wgSchluesselFehler(g.schluessel.text) : null;
      }
    });
    if ([_nameFehler, _vniFehler, _portFehler, _mtuFehler, _netzFehler].any((x) => x != null) || zeilen.any((g) => g.adresseFehler != null || g.schluesselFehler != null)) return;
    if (zeilen.length > 32) return setState(() => _fehler = 'Höchstens 32 Gegenstellen.');
    if (!widget.technik && !_schleifeOk) return setState(() => _fehler = 'Bitte den Hinweis zur Schleife bestätigen.');
    final gegenstellen = [
      for (final g in zeilen)
        {
          'adresse': g.adresse.text.trim(),
          if (g.bezeichnung.text.trim().isNotEmpty) 'bezeichnung': g.bezeichnung.text.trim(),
          if (_wg) 'schluessel': g.schluessel.text.trim(),
        },
    ];
    final felder = <String, dynamic>{
      if (name.isNotEmpty) 'name': name,
      'vni': int.parse(_vni.text.trim()),
      'port': int.parse(_port.text.trim()),
      'mtu': int.parse(_mtu.text.trim()),
      'unterlage': _wg ? 'wireguard' : 'klar',
      'lernen': _lernen,
      'quelle': ?_quelle,
      'gegenstellen': gegenstellen,
      'schleife_bestaetigt': true,
    };
    setState(() => _arbeitet = true);
    final tk = widget.technik;
    final wo = widget.wohnung;
    try {
      var meldung = 'Die Verbindung ist gespeichert.';
      String? router;
      var uebernommen = false;
      if (_neu) {
        final r = await widget.api.vxAnlegen({'wohnung_id': widget.wohnung, ...felder, 'netze': netze, if (_besitzTechnik) 'besitz': 'technik'}, technik: tk);
        router = r.router;
        uebernommen = r.uebernommen;
        meldung = _besitzTechnik
            ? 'Die Verbindung der Technik ist angelegt. Die Wohnung ist eingeladen und hängt nach der Annahme ihre Netze an.'
            : 'Die Verbindung ist angelegt. Gegenstellen mit Adressen anderer Wohnungen warten auf die Zustimmung der Wohnung oder der Technik.';
      } else {
        final a = widget.alt!;
        // Teilnehmerin: nur schicken, wenn sie an den Einstellungen etwas geaendert hat (sonst entstuende ein leerer Antrag).
        final alt = {
          if (a.name != null) 'name': a.name,
          'vni': a.vni, 'port': a.port, 'mtu': a.mtu, 'unterlage': a.wireguard ? 'wireguard' : 'klar', 'lernen': a.lernen, 'quelle': ?a.quelle,
          'gegenstellen': [
            for (final g in a.gegenstellen) {'adresse': g.adresse, if (g.bezeichnung != null) 'bezeichnung': g.bezeichnung, if (a.wireguard) 'schluessel': g.schluessel ?? ''},
          ],
          'schleife_bestaetigt': true,
        };
        if (_besitz || '$alt' != '$felder') {
          final r = await widget.api.vxAendern(a.id, {if ((!_besitz || tk) && wo != null) 'wohnung_id': wo, ...felder}, technik: tk);
          router = r.router;
          uebernommen = r.uebernommen;
          if (r.wartet) meldung = 'Ihr Änderungsantrag ist bei der Besitzerin. Ihre Netze sind gespeichert.';
        }
        // Meldet der Router schon beim ersten Schritt einen Fehler, bleibt er stehen (wie im Web)
        // ohne Wohnung (Technik im eigenen Namen) gibt es keine Netze zu setzen
        if (wo != null) router = await widget.api.vxNetze(a.id, wo, netze, technik: tk) ?? router;
      }
      if (mounted) {
        Navigator.of(context).pop([
          router ?? meldung,
          if (uebernommen) 'Die Technik hat eine Gegenstelle ausserhalb der Adressen der Wohnungen bewilligt und ist jetzt Besitzerin.',
        ].join(' '));
      }
    } catch (e) {
      if (!mounted) return;
      // VNI oder Port belegt: der Server schlaegt den naechsten freien vor – eintragen wie im Web
      final j = e is ApiFehler ? e.json : null;
      final vni = j is Map ? j['vni_vorschlag'] : null, port = j is Map ? j['port_vorschlag'] : null;
      setState(() {
        _arbeitet = false;
        if (vni is num) {
          _vni.text = '${vni.toInt()}';
          _fehler = '${fehlerText(e)} – die nächste freie (${vni.toInt()}) ist eingetragen.';
        } else if (port is num) {
          _port.text = '${port.toInt()}';
          _fehler = '${fehlerText(e)} – Port ${port.toInt()} ist frei und eingetragen.';
        } else {
          _fehler = fehlerSatz(e).satz;
        }
      });
    }
  }

  /// Vorschlag des Servers uebernehmen: in die erste leere Zeile, sonst eine neue (nie doppelt).
  void _vorschlag(Map<String, dynamic> v) {
    final adresse = '${v['adresse'] ?? ''}';
    if (adresse.isEmpty || _gs.any((g) => g.adresse.text.trim() == adresse)) return;
    setState(() {
      var z = _gs.where((g) => g.adresse.text.trim().isEmpty).firstOrNull;
      if (z == null) {
        if (_gs.length >= 32) return;
        z = _GsZeile();
        _gs.add(z);
      }
      z.adresse.text = adresse;
      z.bezeichnung.text = '${v['bezeichnung'] ?? ''}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = _f;
    final farben = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const rahmen = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: Text(_neu ? 'Verbindung anlegen' : 'Verbindung bearbeiten')),
      body: _ladeFehler != null
          ? FehlerAnzeige(text: fehlerText(_ladeFehler!), nochmals: _laden)
          : f == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Text(
                        'Rosenweg verbindet die gewählten Netze nur (Brücke auf dem Usernetz-Router). Adressen, Routing und Sicherheit im Netz gehören '
                        '${widget.technik ? 'der Wohnung' : 'Ihnen'}: Rosenweg stellt hier keinen Router und vergibt keine Adressen (kein Gateway, kein DHCP, kein NAT).${f.router != null ? ' Router: ${f.router}.' : ''}',
                        style: t.bodySmall),
                    const SizedBox(height: 12),
                    if (f.hinweis != null) ...[Erklaerung(f.hinweis!), const SizedBox(height: 12)],
                    if (_neu && widget.technik)
                      CheckboxListTile(
                        key: const ValueKey('vx-technik'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _besitzTechnik,
                        onChanged: _arbeitet ? null : (v) => setState(() => _besitzTechnik = v ?? false),
                        title: const Text('Besitz: Technik'),
                        subtitle: const Text('Die Wohnung wird eingeladen und hängt nach der Annahme ihre Netze an.'),
                      ),
                    if (!_besitz) ...[
                      const Erklaerung('Die Einstellungen der Verbindung bestimmt die Besitzerin. Ändern Sie sie hier, geht ein Antrag an sie; Ihre Netze setzen Sie direkt.'),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _name,
                      maxLength: 32,
                      decoration: InputDecoration(labelText: 'Name (freiwillig)', hintText: 'z. B. Juro', errorText: _nameFehler, errorMaxLines: 2, border: rahmen),
                    ),
                    Text('Verbundene Netze', style: t.titleSmall),
                    Text('Ein verbundenes Netz verliert Router und Adressvergabe von Rosenweg (Gateway, DHCP, NAT) und bekommt sie beim Herausnehmen zurück.', style: t.bodySmall),
                    if (f.netze.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(widget.wohnung == null ? 'Ohne Wohnung: Netze hängt jede eingeladene Wohnung nach der Annahme selbst an.' : 'Diese Wohnung hat noch kein eigenes Netz.', style: t.bodySmall)),
                    for (final n in f.netze) _netzZeile(n, rahmen),
                    if (f.belegteInnen.isNotEmpty)
                      Text('Schon belegt durch andere Wohnungen: ${f.belegteInnen.map((b) => '${vxlanInnenText(b['innen'])} (${b['wohnung_bezeichnung'] ?? '?'})').join(', ')}', style: t.bodySmall),
                    if (_netzFehler != null) Text(_netzFehler!, style: TextStyle(color: farben.error)),
                    const SizedBox(height: 12),
                    Text('Unterlage', style: t.titleSmall),
                    RadioGroup<bool>(
                      groupValue: _wg,
                      onChanged: (v) => _unterlage(v ?? true),
                      child: const Column(children: [
                        RadioListTile<bool>(contentPadding: EdgeInsets.zero, value: true, title: Text('WireGuard (verschlüsselt, Vorgabe)')),
                        RadioListTile<bool>(contentPadding: EdgeInsets.zero, value: false, title: Text('klar (ohne Verschlüsselung)')),
                      ]),
                    ),
                    Text(
                        _wg
                            ? 'Je Gegenstelle ihren öffentlichen WireGuard-Schlüssel eintragen. Den Schlüssel des Routers erzeugt der Router selbst; die App zeigt nur den öffentlichen.'
                            : 'Ohne Verschlüsselung prüft der Router nur die Absenderadresse – wer im Rosenweg-Netz hängt, kann sie fälschen und Daten in die Verbindung einspielen.',
                        style: t.bodySmall?.copyWith(color: _wg ? null : farben.error)),
                    if (f.quellen.isNotEmpty || _quelle != null) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _quelle,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Quelle (Adresse des Routers für diese Verbindung)', border: rahmen),
                        items: [
                          for (final q in f.quellen)
                            DropdownMenuItem(value: '${q['ip']}', child: Text('${q['ip']}${q['hinweis'] != null ? ' – ${q['hinweis']}' : ''}', overflow: TextOverflow.ellipsis)),
                          // die bisherige Quelle bleibt waehlbar, auch wenn der Server sie nicht mehr als frei nennt
                          if (_quelle != null && !f.quellen.any((q) => '${q['ip']}' == _quelle)) DropdownMenuItem(value: _quelle!, child: Text(_quelle!)),
                        ],
                        onChanged: _arbeitet ? null : (v) => setState(() => _quelle = v),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text('Gegenstellen', style: t.titleSmall),
                    Text(
                        'Die Router am anderen Ende, mit ihrer Adresse im Rosenweg-Netz. Nur was in dieser Liste steht, lässt der Router zu; '
                        'Gegenstellen sollten per Kabel am Rosenweg-Netz hängen. Gehört eine Adresse zu einer anderen Wohnung, muss diese zustimmen; '
                        'bei allen anderen Adressen entscheidet die Technik (sie wird dann Besitzerin). Bis dahin lässt der Router sie nicht zu.',
                        style: t.bodySmall),
                    if (f.vorschlaege.isNotEmpty)
                      Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text('Vorschläge:', style: t.bodySmall),
                        for (final v in f.vorschlaege)
                          ActionChip(
                            label: Text('${v['adresse']}${v['bezeichnung'] != null ? ' (${v['bezeichnung']})' : ''}'),
                            onPressed: _arbeitet ? null : () => _vorschlag(v),
                          ),
                      ]),
                    for (final (i, g) in _gs.indexed) ...[
                      const SizedBox(height: 8),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(children: [
                            TextField(
                              controller: g.adresse,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: 'Adresse ${i + 1}',
                                hintText: '100.64.x.x',
                                helperText: f.zustimmungHinweis(g.adresse.text),
                                helperMaxLines: 2,
                                errorText: g.adresseFehler,
                                errorMaxLines: 2,
                                border: rahmen,
                              ),
                            ),
                            if (_wg) ...[
                              const SizedBox(height: 8),
                              TextField(
                                controller: g.schluessel,
                                autocorrect: false,
                                enableSuggestions: false,
                                style: const TextStyle(fontFamily: 'monospace'),
                                decoration: InputDecoration(labelText: 'Öffentlicher WireGuard-Schlüssel der Gegenstelle', errorText: g.schluesselFehler, errorMaxLines: 2, border: rahmen),
                              ),
                            ],
                            const SizedBox(height: 8),
                            TextField(controller: g.bezeichnung, maxLength: 80, decoration: const InputDecoration(labelText: 'Bezeichnung (freiwillig)', border: rahmen)),
                          ]),
                        ),
                        IconButton(
                          tooltip: 'Gegenstelle löschen',
                          onPressed: _arbeitet
                              ? null
                              : () => setState(() {
                                    _gs.removeAt(i).weg();
                                  }),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ]),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(onPressed: _arbeitet || _gs.length >= 32 ? null : () => setState(() => _gs.add(_GsZeile())), icon: const Icon(Icons.add), label: const Text('Gegenstelle hinzufügen')),
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Erweitert'),
                      subtitle: const Text('VNI, Port, MTU, MAC-Lernen – die Vorgaben passen meistens.'),
                      initiallyExpanded: !_neu,
                      childrenPadding: const EdgeInsets.only(top: 8),
                      children: [
                        TextField(controller: _vni, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Nummer der Verbindung (VNI)', errorText: _vniFehler, border: rahmen)),
                        const SizedBox(height: 12),
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: TextField(controller: _port, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'UDP-Port', errorText: _portFehler, errorMaxLines: 2, border: rahmen))),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: _mtu, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'MTU', errorText: _mtuFehler, errorMaxLines: 2, border: rahmen))),
                        ]),
                        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('MAC-Lernen'), value: _lernen, onChanged: _arbeitet ? null : (v) => setState(() => _lernen = v)),
                      ],
                    ),
                    if (!widget.technik)
                      CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _schleifeOk,
                      onChanged: _arbeitet ? null : (v) => setState(() => _schleifeOk = v ?? false),
                      title: Text('${f.schleifeHinweis} Ich habe das geprüft.'.trim()),
                    ),
                    if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: farben.error))),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : (_neu ? 'Verbindung anlegen' : Tun.speichern))),
                  ]),
                ),
    );
  }

  Widget _netzZeile(Map<String, dynamic> n, InputBorder rahmen) {
    final id = n['id'] as int;
    final anderes = n['anderes_vxlan'] is Map ? n['anderes_vxlan'] as Map : null;
    final pf = n['portfreigaben'] is num ? (n['portfreigaben'] as num) > 0 : (n['portfreigaben'] == true);
    final gesperrt = anderes != null || pf;
    final c = _gewaehlt[id];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: c != null,
        onChanged: _arbeitet || (gesperrt && c == null)
            ? null
            : (v) => setState(() {
                  if (v == true) {
                    _gewaehlt[id] = TextEditingController(text: '${n['vlan_id'] ?? ''}');
                  } else {
                    _gewaehlt.remove(id)?.dispose();
                  }
                }),
        title: Text('${n['name'] ?? 'Netz #$id'}${n['vlan_id'] != null ? ' · VLAN ${n['vlan_id']}' : ''}'),
        subtitle: Text(anderes != null
            ? 'hängt schon an der Verbindung ${anderes['name'] ?? anderes['vni']}'
            : pf
                ? 'ist von aussen erreichbar (Portweiterleitung) – zuerst das löschen'
                : (n['kind'] == 'subnet' ? 'Netz mit Router und DHCP' : 'nur VLAN')),
      ),
      if (c != null)
        Padding(
          padding: const EdgeInsets.only(left: 40, bottom: 8),
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Nummer innen', helperText: 'Leer = ohne Nummer (ungetaggt), sonst VLAN-Nummer 1–4094', border: rahmen),
          ),
        ),
    ]);
  }
}
