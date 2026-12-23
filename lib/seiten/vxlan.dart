// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_vxlan.dart';

/// VXLAN (Expertenfunktion): eigene Netze ueber den Usernetz-Router mit Gegenstellen verbinden.
/// Eine Wohnung besitzt das VXLAN, andere koennen eingeladen werden. Alle Regeln prueft der
/// Server; die Seite zeigt, was er liefert, und bietet nur an, was er der Rolle erlaubt.
class VxlanSeite extends StatefulWidget {
  const VxlanSeite({super.key, required this.api});
  final IspApi api;

  @override
  State<VxlanSeite> createState() => _VxlanSeiteState();
}

class _VxlanSeiteState extends State<VxlanSeite> {
  List<Vxlan>? _vxlans;
  VxZustimmungen _zu = const VxZustimmungen();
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
      final (v, z, o) = await (widget.api.vxlans(), widget.api.vxZustimmungen(), widget.api.vpnOptionen()).wait;
      final ids = <int>{};
      if (mounted) {
        setState(() {
          _vxlans = v.vxlans;
          _zu = z;
          _einheiten = [for (final x in o) if (x.wohnungId != null && ids.add(x.wohnungId!)) x];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  String _einheit(int id) => _einheiten.where((e) => e.wohnungId == id).firstOrNull?.name ?? 'Einheit $id';

  /// Fuehrt [tun] aus, zeigt Fehler des Servers und laedt neu.
  Future<void> _tun(Future<void> Function() tun, {String? danach}) async {
    try {
      await tun();
      if (mounted && danach != null) zeigeMeldung(context, danach);
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
    await _laden();
  }

  Future<int?> _einheitWaehlen(String titel, List<int> wahl) async {
    if (wahl.length == 1) return wahl.first;
    return showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(title: Text(titel), children: [
        for (final w in wahl) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, w), child: Text(_einheit(w))),
      ]),
    );
  }

  /// Wie im Web: wer den Besitz annimmt, waehlt dabei seine Quelle. null = abgebrochen, leer = Vorgabe des Servers.
  Future<String?> _quelleFragen() async {
    final c = TextEditingController();
    final q = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quelle wählen'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Als neue Besitzerin gibst du die Quelle des VXLANs an: eine freie Adresse aus dem Adressblock deiner Einheit. '
              'Der Router wird danach umgestellt.'),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Quelle (IP-Adresse)', helperText: 'Leer = die erste Adresse deines Blocks', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Besitz annehmen')),
        ],
      ),
    );
    c.dispose();
    return q;
  }

  Future<void> _besitzAnnehmen(int vxlan, int wohnung) async {
    final q = await _quelleFragen();
    if (q == null || !mounted) return;
    await _tun(() => widget.api.vxBesitzAnnehmen(vxlan, wohnung, quelle: q), danach: 'Du bist jetzt Besitzerin.');
  }

  Future<void> _formular({Vxlan? alt}) async {
    final wahl = alt == null ? [for (final e in _einheiten) e.wohnungId!] : alt.meineDabei;
    if (wahl.isEmpty) return;
    final w = await _einheitWaehlen(alt == null ? 'Besitzer-Einheit des VXLANs' : 'Für welche Einheit?', wahl);
    if (w == null || !mounted) return;
    final ok = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => VxlanFormularSeite(api: widget.api, wohnung: w, alt: alt)));
    if (ok == null) return;
    await _laden();
    if (mounted) zeigeMeldung(context, ok);
  }

  Future<void> _loeschen(Vxlan v) async {
    if (!await frage(context, 'VXLAN löschen?', '„${v.titel}“ wird beim Router abgebaut. Die Netze darin verlieren die Verbindung zu den Gegenstellen.', ja: 'Löschen', gefaehrlich: true)) return;
    await _tun(() => widget.api.vxLoeschen(v.id), danach: 'Das VXLAN ist gelöscht.');
  }

  Future<void> _austreten(Vxlan v, VxWohnung w) async {
    if (!await frage(context, 'Aus dem VXLAN austreten?', '${w.bezeichnung} verlässt „${v.titel}“. Ihre Netze fallen aus dem VXLAN, ihre Zustimmungen gelten nicht mehr.', ja: 'Austreten', gefaehrlich: true)) return;
    await _tun(() => widget.api.vxWohnungEntfernen(v.id, w.id));
  }

  Future<void> _entfernen(Vxlan v, VxWohnung w) async {
    final t = w.angenommen ? '${w.bezeichnung} wird aus „${v.titel}“ entfernt. Ihre Netze fallen aus dem VXLAN.' : 'Die Einladung an ${w.bezeichnung} wird zurückgezogen.';
    if (!await frage(context, w.angenommen ? 'Wohnung entfernen?' : 'Einladung zurückziehen?', t, ja: w.angenommen ? 'Entfernen' : 'Zurückziehen', gefaehrlich: true)) return;
    await _tun(() => widget.api.vxWohnungEntfernen(v.id, w.id));
  }

  Future<void> _uebergeben(Vxlan v, VxWohnung w) async {
    if (!await frage(context, 'Besitz übergeben?', '${w.bezeichnung} wird Besitzerin von „${v.titel}“, sobald sie annimmt. Deine Wohnung bleibt als Teilnehmerin dabei.', ja: 'Übergeben')) return;
    await _tun(() => widget.api.vxBesitzUebergeben(v.id, w.id), danach: 'Die Übergabe wartet auf die Annahme.');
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
    await _tun(() => widget.api.vxEinladen(v.id, name), danach: 'Die Einladung ist verschickt. Wer in der Wohnung wohnt, nimmt sie hier an.');
  }

  @override
  Widget build(BuildContext context) {
    final v = _vxlans;
    return Scaffold(
      appBar: AppBar(title: const Text('VXLAN')),
      body: _fehler != null
          ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
          : v == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: RefreshIndicator(
                    onRefresh: _laden,
                    child: ListView(padding: const EdgeInsets.all(16), children: [
                      const Hinweis('Für Fortgeschrittene: Ein VXLAN verbindet eigene Netze über den Usernetz-Router mit anderen Routern '
                          '(Gegenstellen) im Rosenweg-Netz, als lägen sie am selben Kabel. Eine Wohnung besitzt das VXLAN und kann andere Wohnungen einladen.'),
                      const SizedBox(height: 12),
                      if (!_zu.leer) ...[_zustimmungen(context), const SizedBox(height: 12)],
                      if (v.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Keine VXLANs.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                      for (final x in v) _karte(context, x),
                      if (_einheiten.isEmpty)
                        const Text('Für dich ist keine Einheit im Rosenweg erfasst, zu der ein VXLAN gehören könnte.')
                      else
                        Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: _formular, icon: const Icon(Icons.add), label: const Text('VXLAN anlegen'))),
                    ]),
                  ),
                ),
    );
  }

  Widget _zustimmungen(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget zeile(String text, List<Widget> knoepfe) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(text), Wrap(spacing: 4, children: knoepfe)]),
        );
    return Abschnitt(
      titel: 'Wartet auf dich',
      symbol: Icons.how_to_vote_outlined,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final u in _zu.uebergaben)
          zeile('${u['besitzer_bezeichnung'] ?? 'Die Besitzerin'} möchte dir „${u['vxlan_name'] ?? 'VXLAN ${u['vni']}'}“ übergeben (an ${u['bezeichnung'] ?? 'deine Wohnung'}).', [
            TextButton(
              onPressed: () => _besitzAnnehmen(u['vxlan_id'] as int, u['wohnung_id'] as int),
              child: const Text('Annehmen'),
            ),
            TextButton(onPressed: () => _tun(() => widget.api.vxBesitzAblehnen(u['vxlan_id'] as int)), child: const Text('Ablehnen')),
          ]),
        for (final a in _zu.aenderungen)
          zeile('Änderungsantrag von ${a.wohnung} für „${a.vxlanName ?? 'VXLAN'}“: ${a.text}', [
            TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(a.vxlan, a.id, ja: true)), child: const Text('Bewilligen')),
            TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(a.vxlan, a.id, ja: false)), child: const Text('Ablehnen')),
          ]),
        for (final g in _zu.gegenstellen)
          zeile(
              '„${g['vxlan_name'] ?? 'VXLAN ${g['vni']}'}“ (${g['besitzer_bezeichnung'] ?? 'Besitzerin unbekannt'}) möchte die Adresse ${g['adresse']} '
              'aus dem Block von ${g['fuer_bezeichnung'] ?? 'deiner Wohnung'} als Gegenstelle nutzen.'
              '${g['freigabe'] == 'frei' ? ' Du hast zugestimmt.' : ''}',
              [
                if (g['freigabe'] != 'frei')
                  TextButton(onPressed: () => _tun(() => widget.api.vxGegenstelleEntscheid(g['vxlan_id'] as int, '${g['adresse']}', 'ja')), child: const Text('Zustimmen')),
                TextButton(
                  onPressed: () => _tun(() => widget.api.vxGegenstelleEntscheid(g['vxlan_id'] as int, '${g['adresse']}', 'nein')),
                  child: Text(g['freigabe'] == 'frei' ? 'Zustimmung zurückziehen' : 'Ablehnen'),
                ),
              ]),
        const SizedBox(height: 4),
        Text('Eine Gegenstelle in deinem Adressblock gibt der Router erst frei, wenn du zustimmst.', style: t.bodySmall),
      ]),
    );
  }

  Widget _karte(BuildContext context, Vxlan v) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const fest = TextStyle(fontFamily: 'monospace');
    final klein = t.bodySmall;
    return Container(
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
            if (v.istBesitzer) TextButton(onPressed: () => _tun(() => widget.api.vxBesitzAblehnen(v.id)), child: const Text('Übergabe zurückziehen')),
          ]),
        if (v.verwaist && v.meineDabei.isNotEmpty)
          TextButton(
            onPressed: () async {
              final w = await _einheitWaehlen('Mit welcher Einheit übernehmen?', v.meineDabei);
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
            if (g.transferIp != null) Text('→ ${g.transferIp}', style: klein),
            if (g.bezeichnung != null) Text(g.bezeichnung!, style: klein),
            if (g.statusText != null) Text(g.statusText!, style: klein?.copyWith(color: g.freigabe == 'abgelehnt' ? f.error : f.tertiary)),
            if (g.freigabe == 'abgelehnt' && v.istBesitzer)
              TextButton(onPressed: () => _tun(() => widget.api.vxGegenstelleEntscheid(v.id, g.adresse, 'erneut')), child: const Text('Erneut anfragen')),
          ]),
        for (final a in v.aenderungen)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Änderungsantrag von ${a.wohnung}: ${a.text}', style: klein),
            if (v.istBesitzer) ...[
              TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(v.id, a.id, ja: true)), child: const Text('Bewilligen')),
              TextButton(onPressed: () => _tun(() => widget.api.vxAenderungEntscheiden(v.id, a.id, ja: false)), child: const Text('Ablehnen')),
            ] else
              TextButton(onPressed: () => _tun(() => widget.api.vxAenderungZurueck(v.id, a.id)), child: const Text('Antrag zurückziehen')),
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
        if (v.vermerke.isNotEmpty) Text('Von der Technik geändert: ${v.vermerke.join('; ')}', style: klein),
        const SizedBox(height: 6),
        Text('Wohnungen', style: t.labelLarge),
        for (final w in v.wohnungen)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${w.bezeichnung} (${w.id == v.besitzerWohnung ? 'Besitzerin' : (w.angenommen ? 'dabei' : 'eingeladen')})'),
            if (v.istBesitzer && w.id != v.besitzerWohnung) ...[
              TextButton(onPressed: () => _entfernen(v, w), child: Text(w.angenommen ? 'Entfernen' : 'Einladung zurückziehen')),
              if (w.angenommen && v.uebergabeAn == null) TextButton(onPressed: () => _uebergeben(v, w), child: const Text('Besitz übergeben')),
            ],
          ]),
        const Divider(),
        Wrap(spacing: 4, children: [
          if (v.meineDabei.isNotEmpty && !v.verwaist) TextButton.icon(onPressed: () => _formular(alt: v), icon: const Icon(Icons.edit_outlined), label: const Text('Bearbeiten')),
          if (v.istBesitzer) TextButton.icon(onPressed: () => _einladen(v), icon: const Icon(Icons.person_add_alt), label: const Text('Wohnung einladen')),
          for (final w in v.meineEingeladen)
            FilledButton.tonal(
              onPressed: () => _tun(() => widget.api.vxAnnehmen(v.id, w.id), danach: 'Einladung angenommen. Unter „Bearbeiten“ legst du deine Netze ins VXLAN.'),
              child: Text('Einladung für ${w.bezeichnung} annehmen'),
            ),
          for (final w in v.meineAustritt) TextButton(onPressed: () => _austreten(v, w), child: Text('${w.bezeichnung} austreten')),
          if (v.istBesitzer) TextButton.icon(onPressed: () => _loeschen(v), icon: const Icon(Icons.delete_outline), label: const Text('Löschen')),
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
class VxlanFormularSeite extends StatefulWidget {
  const VxlanFormularSeite({super.key, required this.api, required this.wohnung, this.alt});
  final IspApi api;
  final int wohnung;
  final Vxlan? alt;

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
  bool _arbeitet = false;
  String? _nameFehler, _vniFehler, _portFehler, _mtuFehler, _netzFehler, _fehler;

  bool get _neu => widget.alt == null;

  /// Besitzerin aendert direkt; eine Teilnehmerin stellt einen Antrag und setzt nur ihre Netze.
  bool get _besitz => _neu || (widget.alt!.istBesitzer && widget.alt!.besitzerWohnung == widget.wohnung);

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
        _quelle = ips.contains(a?.quelle) ? a!.quelle : (f.quellen.where((q) => q['vorgabe'] == true).firstOrNull?['ip'] as String? ?? ips.firstOrNull);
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
      if (innen == null) netzFehler = 'Lage innen: leer für ungetaggt oder eine Zahl von 1 bis 4094.';
      netze.add({'antrag_id': e.key, 'innen': innen == null || innen == 'untagged' ? 'untagged' : int.parse(innen)});
    }
    if (netze.map((n) => '${n['innen']}').toSet().length != netze.length) netzFehler = 'Jede Lage innen gibt es im VXLAN nur einmal.';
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
    if (!_schleifeOk) return setState(() => _fehler = 'Bitte den Hinweis zur Schleife bestätigen.');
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
    try {
      var meldung = 'Das VXLAN ist gespeichert.';
      if (_neu) {
        await widget.api.vxAnlegen({'wohnung_id': widget.wohnung, ...felder, 'netze': netze});
        meldung = 'Das VXLAN ist angelegt. Gegenstellen in fremden Adressblöcken warten auf die Zustimmung der Wohnung oder der Technik.';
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
          final wartet = await widget.api.vxAendern(a.id, {if (!_besitz) 'wohnung_id': widget.wohnung, ...felder});
          if (wartet) meldung = 'Dein Änderungsantrag ist bei der Besitzerin. Deine Netze sind gespeichert.';
        }
        await widget.api.vxNetze(a.id, widget.wohnung, netze);
      }
      if (mounted) Navigator.of(context).pop(meldung);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = fehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _f;
    final farben = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const rahmen = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: Text(_neu ? 'VXLAN anlegen' : 'VXLAN bearbeiten')),
      body: _ladeFehler != null
          ? FehlerAnzeige(text: fehlerText(_ladeFehler!), nochmals: _laden)
          : f == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (f.hinweis != null) ...[Hinweis(f.hinweis!), const SizedBox(height: 12)],
                    if (!_besitz) ...[
                      const Hinweis('Die Einstellungen des VXLANs bestimmt die Besitzerin. Änderst du sie hier, geht ein Antrag an sie; deine Netze setzt du direkt.'),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _name,
                      maxLength: 32,
                      decoration: InputDecoration(labelText: 'Name (freiwillig)', hintText: 'z. B. Juro', errorText: _nameFehler, errorMaxLines: 2, border: rahmen),
                    ),
                    Text('Netze im VXLAN', style: t.titleSmall),
                    Text('Ein Netz im VXLAN verliert Gateway, DHCP und NAT des Routers und bekommt sie beim Herausnehmen zurück.', style: t.bodySmall),
                    if (f.netze.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Diese Einheit hat noch kein eigenes Netz.', style: t.bodySmall)),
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
                    if (f.quellen.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _quelle,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Quelle (Adresse des Routers für dieses VXLAN)', border: rahmen),
                        items: [
                          for (final q in f.quellen)
                            DropdownMenuItem(value: '${q['ip']}', child: Text('${q['ip']}${q['hinweis'] != null ? ' – ${q['hinweis']}' : ''}', overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: _arbeitet ? null : (v) => setState(() => _quelle = v),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text('Gegenstellen', style: t.titleSmall),
                    Text(
                        'Die Router am anderen Ende, mit ihrer Adresse im Rosenweg-Netz. Liegt eine Adresse im Block einer anderen Wohnung, muss diese zustimmen; '
                        'ausserhalb aller Wohnungsblöcke entscheidet die Technik (sie wird dann Besitzerin).',
                        style: t.bodySmall),
                    if (f.vorschlaege.isNotEmpty) Text('Vorschläge: ${f.vorschlaege.map((v) => '${v['adresse']}${v['bezeichnung'] != null ? ' (${v['bezeichnung']})' : ''}').join(', ')}', style: t.bodySmall),
                    for (final (i, g) in _gs.indexed) ...[
                      const SizedBox(height: 8),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(children: [
                            TextField(
                              controller: g.adresse,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(labelText: 'Adresse ${i + 1}', hintText: '100.64.x.x', errorText: g.adresseFehler, errorMaxLines: 2, border: rahmen),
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
                          tooltip: 'Gegenstelle entfernen',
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
                        TextField(controller: _vni, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'VNI (Nummer des VXLANs)', errorText: _vniFehler, border: rahmen)),
                        const SizedBox(height: 12),
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: TextField(controller: _port, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'UDP-Port', errorText: _portFehler, errorMaxLines: 2, border: rahmen))),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: _mtu, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'MTU', errorText: _mtuFehler, errorMaxLines: 2, border: rahmen))),
                        ]),
                        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('MAC-Lernen'), value: _lernen, onChanged: _arbeitet ? null : (v) => setState(() => _lernen = v)),
                      ],
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _schleifeOk,
                      onChanged: _arbeitet ? null : (v) => setState(() => _schleifeOk = v ?? false),
                      title: Text('${f.schleifeHinweis} Ich habe das geprüft.'.trim()),
                    ),
                    if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: farben.error))),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : (_neu ? 'VXLAN anlegen' : 'Speichern'))),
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
            ? 'hängt schon am VXLAN ${anderes['name'] ?? anderes['vni']}'
            : pf
                ? 'hat Portweiterleitungen – zuerst diese löschen'
                : (n['kind'] == 'subnet' ? 'Netz mit Router und DHCP' : 'nur VLAN')),
      ),
      if (c != null)
        Padding(
          padding: const EdgeInsets.only(left: 40, bottom: 8),
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Lage innen', helperText: 'Leer = ungetaggt, sonst VLAN-Nummer 1–4094', border: rahmen),
          ),
        ),
    ]);
  }
}
