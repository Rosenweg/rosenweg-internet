// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_vxlan.dart';
import '../dienste.dart';
import '../qr_bild.dart';
import 'anschluss.dart';
import '../texte.dart';

/// Eigene Netze: die Netzwerk-Antraege der Person und was daraus geworden ist. Ein eigenes Netz
/// ist vom Hausnetz getrennt (eigenes VLAN, auf Wunsch mit Router/DHCP von Rosenweg und eigenem
/// WLAN-Passwort). Das ist NICHT der Anschluss (Dose der Wohnung, siehe anschluss.dart).
/// Die Technik genehmigt jeden Antrag; die Regeln prueft der Server.
class EigeneNetzeTeil extends StatelessWidget {
  const EigeneNetzeTeil({super.key, required this.api, required this.dienste, required this.antraege, required this.geaendert, this.neu});
  final IspApi api;
  final Dienste dienste;
  final List<NetzAntrag> antraege;
  final Future<void> Function() geaendert;

  /// Neuer Antrag: die Seite entscheidet (Einfach: geführter Weg, Experte: volles Formular); ohne
  /// Angabe das volle Formular.
  final Future<void> Function()? neu;

  Future<void> _formular(BuildContext context, [NetzAntrag? alt]) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => NetzAntragSeite(api: api, alt: alt)));
    if (ok != true) return;
    await geaendert();
    if (context.mounted) zeigeMeldung(context, alt == null ? 'Dein Antrag ist bei der Technik. Sie bewilligt ihn und richtet das Netz ein.' : 'Der Antrag ist geändert.');
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: 'Eigene Netze',
      symbol: Icons.hub_outlined,
      erklaerung: 'Ein eigenes Netz ist vom Hausnetz getrennt und nur für deine Geräte da, z. B. für Smart-Home-Geräte oder ein Büro. '
          'Du beantragst es hier, die Technik bewilligt es und richtet es ein. '
          'Eine einzelne feste Adresse für ein Gerät brauchst du dafür nicht: dafür trägst du das Gerät in der Übersicht beim Anschluss ein.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (antraege.isEmpty) Text('Noch kein eigenes Netz.', style: TextStyle(color: f.onSurfaceVariant)),
        for (final a in antraege) NetzKarte(antrag: a, api: api, dienste: dienste, geaendert: geaendert, aendern: () => _formular(context, a)),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: neu ?? () => _formular(context), icon: const Icon(Icons.add), label: const Text('Netz beantragen')),
      ]),
    );
  }
}

class NetzKarte extends StatefulWidget {
  const NetzKarte({super.key, required this.antrag, required this.api, required this.dienste, required this.geaendert, required this.aendern});
  final NetzAntrag antrag;
  final IspApi api;
  final Dienste dienste;
  final Future<void> Function() geaendert;
  final VoidCallback aendern;

  @override
  State<NetzKarte> createState() => _NetzKarteState();
}

class _NetzKarteState extends State<NetzKarte> {
  bool _zeigen = false;
  bool _qr = false;

  Future<void> _loeschen() async {
    final a = widget.antrag;
    final (titel, text, ja) = !a.eigentuemer
        ? ('Netz nicht mehr mitnutzen?', 'Du nutzt „${a.titel}“ dann nicht mehr mit. Das Netz selbst bleibt bestehen.', 'Nicht mehr mitnutzen')
        : a.laeuft
            ? ('Netz löschen?', '„${a.titel}“ wird abgebaut. Alle Geräte in diesem Netz verlieren die Verbindung, auch die der Mitnutzer.', 'Netz löschen')
            : ('Antrag zurückziehen?', '„${a.titel}“ wird gelöscht.', 'Zurückziehen');
    final ok = await frage(context, titel, text, ja: ja, gefaehrlich: true);
    if (!ok || !mounted) return;
    try {
      await widget.api.netzLoeschen(a.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await widget.geaendert();
  }

  Future<void> _passwort() async {
    final neu = await showDialog<String>(context: context, builder: (_) => WlanPasswortDialog(api: widget.api, antrag: widget.antrag));
    if (neu == null || !mounted) return;
    await widget.geaendert();
    if (mounted) {
      setState(() => _zeigen = true);
      zeigeMeldung(context, 'Das WLAN-Passwort ist geändert. Alle Geräte in diesem Netz brauchen jetzt das neue.');
    }
  }

  Future<void> _vrf() async {
    final a = widget.antrag;
    final wahl = await showDialog<({int? vrf})>(context: context, builder: (_) => VrfDialog(api: widget.api, antrag: a));
    if (wahl == null || !mounted || wahl.vrf == a.vrfId) return;
    try {
      final meldung = await widget.api.netzVrfSetzen(a.id, wahl.vrf);
      if (mounted) zeigeMeldung(context, meldung == null ? 'Die Netz-Gruppe ist geändert.' : 'Gespeichert, aber der Router meldet: $meldung', fehler: meldung != null);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await widget.geaendert();
  }

  void _einstellungen() {
    final e = widget.antrag.einstellungen ?? const <String, dynamic>{};
    final zeilen = <(String, Object?)>[
      ('IP-Bereich', e['dhcp_von'] != null && e['dhcp_bis'] != null ? '${e['dhcp_von']} – ${e['dhcp_bis']}' : null),
      ('Netz', e['subnet']),
      ('Subnetzmaske', e['maske']),
      ('Gateway', e['gateway']),
      ('DNS', (e['dns'] as List?)?.join(', ')),
      ('VLAN', e['vlan']),
      ('IPv6-Netz', e['ipv6_praefix']),
      ('IPv6-Gateway', e['ipv6_gateway']),
      // nur gesetzt, wenn der Router den DNS wirklich im Router Advertisement ankündigt
      ('IPv6-DNS', (e['ipv6_dns'] as List?)?.join(', ')),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Werte deines Netzes'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Die Geräte bekommen diese Werte von selbst (DHCP und SLAAC).'),
            const SizedBox(height: 12),
            for (final (n, w) in zeilen)
              if (w != null && '$w'.isNotEmpty) AngabeZeile(n, '$w'),
          ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Schliessen'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final farbe = switch (a.status) { 'deployed' => Colors.green.shade700, 'rejected' => f.error, _ => f.tertiary };
    final pw = a.wlanPasswort;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.titel, style: t.titleSmall),
              Text(a.statusText, style: TextStyle(color: farbe, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (a.einstellungen != null) IconButton(tooltip: 'Werte deines Netzes', onPressed: _einstellungen, icon: const Icon(Icons.info_outline)),
        ]),
        Text(
            [
              a.artText,
              if (a.vlan != null) 'VLAN ${a.vlan}',
              ?a.subnetV4,
              ?a.wohnung,
              if (!a.eigentuemer && a.mitnutzer) 'du nutzt es mit',
            ].join(' · '),
            style: t.bodySmall),
        if (a.zweck.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.zweck)),
        if (a.ablehnungGrund != null) Text('Ablehnung: ${a.ablehnungGrund}', style: TextStyle(color: f.error)),
        if (a.mitnutzerEmails.isNotEmpty) Text('Mitnutzer: ${a.mitnutzerEmails.join(', ')}', style: t.bodySmall),
        if (a.vxlanText != null) Text('Verbunden über ${a.vxlanText} (VXLAN). Rosenweg stellt hier keinen Router und vergibt keine Adressen.', style: t.bodySmall),
        if (a.vrfZeigen)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Netz-Gruppe (VRF): ${a.vrfName ?? 'für sich allein'}', style: t.bodySmall),
            if (a.vrfWaehlbar) TextButton(onPressed: _vrf, child: const Text('Netz-Gruppe ändern')),
            if (a.status == 'deployed' && !a.routerNeu) Text('(wirkt, sobald dein Haus auf den neuen Router umgestellt ist)', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          ]),
        if (a.wlanSichtbar) ...[
          const Divider(),
          if (pw == null)
            Text('WLAN „Rosenweg“: noch kein Passwort hinterlegt.', style: t.bodySmall)
          else ...[
            Row(children: [
              Expanded(
                child: _zeigen
                    ? Geheim(schutz: widget.dienste.schutz, kind: SelectableText(pw, style: const TextStyle(fontFamily: 'monospace')))
                    : const Text('WLAN „Rosenweg“ · Passwort ••••••••••'),
              ),
              TextButton(onPressed: () => setState(() => _zeigen = !_zeigen), child: Text(_zeigen ? 'Verbergen' : 'Zeigen')),
            ]),
            if (_qr)
              Geheim(
                schutz: widget.dienste.schutz,
                kind: Center(
                  child: Column(children: [
                    QrBild(data: wlanQrText('Rosenweg', pw), groesse: 200, beschreibung: 'QR-Code zum Verbinden mit dem Netz ${a.titel}'),
                    Text('Mit der Kamera scannen. Das Gerät landet mit diesem Passwort in deinem Netz.', style: t.bodySmall),
                  ]),
                ),
              ),
          ],
          Wrap(spacing: 4, children: [
            if (pw != null) ...[
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: pw));
                  if (context.mounted) zeigeMeldung(context, 'Kopiert.');
                },
                child: const Text('Kopieren'),
              ),
              TextButton(onPressed: () => setState(() => _qr = !_qr), child: Text(_qr ? 'QR-Code verbergen' : 'QR-Code')),
            ],
            if (a.wlanAenderbar) TextButton(onPressed: _passwort, child: const Text('WLAN-Passwort ändern')),
          ]),
        ],
        Wrap(spacing: 4, children: [
          if (a.eigentuemer && a.status == 'pending') TextButton.icon(onPressed: widget.aendern, icon: const Icon(Icons.edit_outlined), label: const Text('Ändern')),
          if (a.eigentuemer || a.mitnutzer)
            TextButton.icon(
              onPressed: _loeschen,
              icon: const Icon(Icons.delete_outline),
              label: Text(!a.eigentuemer ? 'Nicht mehr mitnutzen' : (a.laeuft ? 'Netz löschen' : 'Zurückziehen')),
            ),
        ]),
        if (a.eigentuemer && a.status != 'pending' && a.status != 'rejected')
          Text('Ändern geht nur, solange die Technik noch nicht entschieden hat. Danach bitte bei der Technik melden.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
      ]),
    );
  }
}

/// WLAN-Passwort des eigenen Netzes: Vorgabe ist ein zufaelliges vom Server; ein eigenes geht auch.
/// Ergebnis: das neue Passwort.
class WlanPasswortDialog extends StatefulWidget {
  const WlanPasswortDialog({super.key, required this.api, required this.antrag});
  final IspApi api;
  final NetzAntrag antrag;

  @override
  State<WlanPasswortDialog> createState() => _WlanPasswortDialogState();
}

class _WlanPasswortDialogState extends State<WlanPasswortDialog> {
  final _c = TextEditingController();
  bool _eigenes = false;
  bool _arbeitet = false;
  String? _fehler;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _setzen() async {
    final pw = _eigenes ? _c.text : null;
    if (pw != null) {
      final f = wlanPasswortFehler(pw);
      if (f != null) return setState(() => _fehler = f);
    }
    setState(() {
      _fehler = null;
      _arbeitet = true;
    });
    try {
      final neu = await widget.api.netzWlanPasswort(widget.antrag.id, passwort: pw);
      if (mounted) Navigator.pop(context, neu ?? pw ?? '');
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = fehlerSatz(e).satz;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('WLAN-Passwort ändern'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Netz „${widget.antrag.titel}“ im WLAN „Rosenweg“.'),
          const SizedBox(height: 8),
          Text('Alle Geräte in diesem Netz müssen danach das neue Passwort eingeben.', style: TextStyle(color: f.error)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Eigenes Passwort wählen'),
            subtitle: const Text('Aus: Rosenweg würfelt ein sicheres Passwort.'),
            value: _eigenes,
            onChanged: _arbeitet ? null : (v) => setState(() => _eigenes = v),
          ),
          if (_eigenes)
            TextField(
              controller: _c,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 63,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: const InputDecoration(labelText: 'Neues Passwort', helperText: '8–63 Zeichen, keine Umlaute', border: OutlineInputBorder()),
            ),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(onPressed: _arbeitet ? null : _setzen, child: Text(_eigenes ? 'Passwort setzen' : 'Zufälliges Passwort setzen')),
      ],
    );
  }
}

/// Netz beantragen oder einen offenen Antrag aendern ([alt]). Arten hier: nur VLAN oder Netz mit
/// Router und DHCP; VXLAN und die VRF-Wahl sind Expertenfunktionen (eigene Welle).
class NetzAntragSeite extends StatefulWidget {
  const NetzAntragSeite({super.key, required this.api, this.alt});
  final IspApi api;
  final NetzAntrag? alt;

  @override
  State<NetzAntragSeite> createState() => _NetzAntragSeiteState();
}

class _NetzAntragSeiteState extends State<NetzAntragSeite> {
  late final _name = TextEditingController(text: widget.alt?.name ?? '');
  late final _zweck = TextEditingController(text: widget.alt?.zweck ?? '');
  late final _anzahl = TextEditingController(text: widget.alt?.geraete?.toString() ?? '');
  late final _mit = TextEditingController(text: widget.alt?.mitnutzerEmails.join(', ') ?? '');
  late String _art = widget.alt == null || widget.alt!.subnet ? 'subnet' : 'vlan'; // 'subnet' | 'vlan' | 'vxlan' (nur neu)
  bool get _subnet => _art == 'subnet';
  List<Vrf> _vrfs = const [];
  int? _vrf;
  List<Vxlan> _vxlans = const [];
  int? _vxlan;
  String _schleife = '';
  bool _schleifeOk = false;
  final _innen = TextEditingController();
  String? _innenFehler;
  late bool _wlan = widget.alt?.mitWlan ?? false;
  late bool _internet = widget.alt?.internet ?? true;
  late String _groesse = const ['/29', '/28', '/27', '/24'].contains(widget.alt?.groesse) ? widget.alt!.groesse! : '';
  List<VpnOption>? _einheiten;
  int? _wohnung;
  Object? _ladeFehler;
  String? _nameFehler, _zweckFehler, _mitFehler, _fehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    if (widget.alt == null) {
      _laden();
    } else {
      _einheiten = const [];
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _zweck.dispose();
    _anzahl.dispose();
    _innen.dispose();
    _mit.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _ladeFehler = null);
    try {
      // Wie im Web: je Einheit ein Eintrag (eine Einheit kann mehrere VLANs haben).
      final ids = <int>{};
      final o = [for (final x in await widget.api.vpnOptionen()) if (x.wohnungId != null && ids.add(x.wohnungId!)) x];
      if (mounted) {
        setState(() {
          _einheiten = o;
          _wohnung = o.firstOrNull?.wohnungId;
        });
        await _wohnungGewaehlt();
      }
    } catch (e) {
      if (mounted) setState(() => _ladeFehler = e);
    }
  }

  /// VRFs und VXLANs haengen an der Einheit: nach jeder Wahl neu holen.
  Future<void> _wohnungGewaehlt() async {
    final w = _wohnung;
    if (w == null) return;
    try {
      final (vrfs, vx) = await (widget.api.vrfs(w), widget.api.vxlans(wohnung: w)).wait;
      if (!mounted || _wohnung != w) return;
      setState(() {
        _vrfs = vrfs;
        _vrf = null;
        _vxlans = [for (final v in vx.vxlans) if (v.meineDabei.contains(w)) v];
        _vxlan = _vxlans.firstOrNull?.id;
        _schleife = vx.schleifeHinweis;
        if (_vxlans.isEmpty && _art == 'vxlan') _art = 'subnet';
      });
    } catch (e) {
      if (mounted) setState(() => _fehler = fehlerSatz(e).satz);
    }
  }

  Future<void> _neuesVrf() async {
    final name = await showDialog<String>(context: context, builder: (_) => const VrfNameDialog());
    if (name == null || !mounted) return;
    try {
      final v = await widget.api.vrfAnlegen(_wohnung!, name);
      if (mounted) {
        setState(() {
          _vrfs = [..._vrfs, v];
          _vrf = v.id;
        });
      }
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
  }

  Future<void> _senden() async {
    final name = _name.text.trim(), zweck = _zweck.text.trim();
    final neuAntrag = widget.alt == null;
    final falsch = <String>[];
    final mit = mitnutzerAusText(_mit.text, ungueltig: falsch);
    setState(() {
      _nameFehler = netzNameFehler(name);
      _zweckFehler = zweck.isEmpty ? 'Bitte kurz sagen, wofür das Netz gebraucht wird.' : (zweck.length > 2000 ? 'Höchstens 2000 Zeichen.' : null);
      _mitFehler = falsch.isEmpty ? null : 'Keine E-Mail-Adresse: ${falsch.join(', ')}';
      _fehler = null;
      _innenFehler = _art == 'vxlan' && vxlanInnenWert(_innen.text) == null ? 'Leer lassen (ungetaggt) oder eine VLAN-Nummer von 1 bis 4094.' : null;
    });
    if (_nameFehler != null || _zweckFehler != null || _mitFehler != null || _innenFehler != null) return;
    if (_art == 'vxlan' && !_schleifeOk) return setState(() => _fehler = 'Bitte den Hinweis zur Schleife bestätigen.');
    final felder = <String, dynamic>{
      'gewuenschter_name': name.isEmpty ? null : name,
      'zweck': zweck,
      'gewuenschte_groesse': _groesse.isEmpty ? null : _groesse,
      'geraete_anzahl': int.tryParse(_anzahl.text.trim()),
      'internet_zugriff': _internet,
      'kind': _subnet ? 'subnet' : 'vlan',
      'with_wlan': _wlan,
      'mitnutzer_emails': mit,
      if (neuAntrag && _subnet && _vrf != null) 'vrf_id': _vrf,
      if (_art == 'vxlan') ...{'art': 'vxlan', 'vxlan_id': _vxlan, 'vxlan_innen': vxlanInnenWert(_innen.text), 'schleife_bestaetigt': true},
    };
    setState(() => _arbeitet = true);
    try {
      if (widget.alt == null) {
        await widget.api.netzBeantragen({'wohnung_id': _wohnung, ...felder});
      } else {
        await widget.api.netzAendern(widget.alt!.id, felder);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = fehlerSatz(e).satz;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final neu = widget.alt == null;
    final e = _einheiten;
    final f = Theme.of(context).colorScheme;
    const rahmen = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: Text(neu ? 'Netz beantragen' : 'Antrag ändern')),
      body: _ladeFehler != null
          ? FehlerAnzeige(text: fehlerText(_ladeFehler!), nochmals: _laden)
          : e == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (neu && e.isEmpty)
                      const Erklaerung('Für dich ist keine Wohnung im Rosenweg erfasst, zu der ein Netz gehören könnte. Bitte bei der Verwaltung melden.')
                    else ...[
                      const Erklaerung('Die Technik bewilligt den Antrag und teilt die Nummer des Netzes zu (VLAN, nach Haus, z. B. 901–999 für Rosenweg 9). '
                          'Bis dahin kannst du ihn ändern oder zurückziehen.'),
                      const SizedBox(height: 12),
                      if (neu) ...[
                        DropdownButtonFormField<int>(
                          initialValue: _wohnung,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: Wort.wohnung, border: rahmen),
                          items: [for (final x in e) DropdownMenuItem(value: x.wohnungId, child: Text(x.name, overflow: TextOverflow.ellipsis))],
                          onChanged: _arbeitet
                              ? null
                              : (v) {
                                  setState(() => _wohnung = v);
                                  _wohnungGewaehlt();
                                },
                        ),
                        const SizedBox(height: 12),
                      ],
                      Text('Art', style: Theme.of(context).textTheme.titleSmall),
                      RadioGroup<String>(
                        groupValue: _art,
                        onChanged: (v) => setState(() => _art = v ?? 'subnet'),
                        child: Column(children: [
                          const RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: 'subnet',
                            title: Text('Fertiges Netz (empfohlen)'),
                            subtitle: Text('Rosenweg stellt Router und Adressvergabe (DHCP). Du steckst nur Geräte ein.'),
                          ),
                          const RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: 'vlan',
                            title: Text('Nur das abgetrennte Netz (nur VLAN)'),
                            subtitle: Text('Du bekommst nur das abgetrennte Netz. Router und Adressvergabe machst du selbst.'),
                          ),
                          if (neu && _vxlans.isNotEmpty)
                            const RadioListTile<String>(
                              contentPadding: EdgeInsets.zero,
                              value: 'vxlan',
                              title: Text('Netz mit einer anderen Wohnung verbinden (VXLAN)'),
                              subtitle: Text('Das Netz wird mit Netzen an anderen Orten verbunden. Rosenweg stellt hier keinen Router und vergibt keine Adressen.'),
                            ),
                        ]),
                      ),
                      if (neu && _subnet) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          key: ValueKey('vrf-$_vrf-${_vrfs.length}'),
                          initialValue: _vrf ?? 0,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: '${Wort.netzeReden} (${Wort.netzeRedenFach})',
                            helperText: 'Netze in derselben Gruppe erreichen sich gegenseitig, Netze in verschiedenen Gruppen nicht. „Für sich allein“ = dieses Netz sieht keine anderen.',
                            helperMaxLines: 3,
                            border: rahmen,
                          ),
                          items: [
                            const DropdownMenuItem(value: 0, child: Text('Für sich allein')),
                            for (final v in _vrfs) DropdownMenuItem(value: v.id, child: Text('${v.name} · ${v.netze} ${v.netze == 1 ? 'Netz' : 'Netze'}', overflow: TextOverflow.ellipsis)),
                            const DropdownMenuItem(value: -1, child: Text('Neue Gruppe anlegen …')),
                          ],
                          onChanged: _arbeitet
                              ? null
                              : (v) {
                                  if (v == -1) {
                                    setState(() {}); // Auswahl zuruecksetzen, bis das neue VRF da ist
                                    _neuesVrf();
                                  } else {
                                    setState(() => _vrf = v == 0 ? null : v);
                                  }
                                },
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (_art == 'vxlan') ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          initialValue: _vxlan,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Verbindung (VXLAN)', border: rahmen),
                          items: [for (final v in _vxlans) DropdownMenuItem(value: v.id, child: Text('${v.titel} (VNI ${v.vni})', overflow: TextOverflow.ellipsis))],
                          onChanged: _arbeitet ? null : (v) => setState(() => _vxlan = v),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _innen,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Nummer des Netzes in der Verbindung (innere VLAN-Nummer)',
                            helperText: 'Leer = ohne Nummer (ungetaggt). Sonst 1–4094; jede Nummer gibt es in der Verbindung nur einmal.',
                            errorText: _innenFehler,
                            border: rahmen,
                          ),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _schleifeOk,
                          onChanged: _arbeitet ? null : (v) => setState(() => _schleifeOk = v ?? false),
                          title: Text('$_schleife Ich habe das geprüft.'.trim()),
                        ),
                      ],
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Eigenes WLAN-Passwort für dieses Netz'),
                        subtitle: const Text('Geräte, die sich im WLAN „Rosenweg“ mit diesem Passwort anmelden, landen in deinem Netz. Aus: nur per Kabel.'),
                        value: _wlan,
                        onChanged: _arbeitet ? null : (v) => setState(() => _wlan = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Zugriff ins Internet'),
                        value: _internet,
                        onChanged: _arbeitet ? null : (v) => setState(() => _internet = v),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _name,
                        maxLength: 32,
                        decoration: InputDecoration(labelText: 'Wunsch-Name (freiwillig)', hintText: 'z. B. Smart-Home', errorText: _nameFehler, errorMaxLines: 2, border: rahmen),
                      ),
                      TextField(
                        controller: _zweck,
                        minLines: 2,
                        maxLines: 5,
                        decoration: InputDecoration(labelText: 'Zweck', hintText: 'Wofür wird das Netz gebraucht?', errorText: _zweckFehler, border: rahmen),
                      ),
                      const SizedBox(height: 12),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _groesse,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Grösse', border: rahmen),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('egal')),
                              DropdownMenuItem(value: '/29', child: Text('bis 6 Geräte')),
                              DropdownMenuItem(value: '/28', child: Text('bis 14 Geräte')),
                              DropdownMenuItem(value: '/27', child: Text('bis 30 Geräte')),
                              DropdownMenuItem(value: '/24', child: Text('bis 254 Geräte')),
                            ],
                            onChanged: _arbeitet ? null : (v) => setState(() => _groesse = v ?? ''),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _anzahl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Anzahl Geräte', border: rahmen),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _mit,
                        autocorrect: false,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Mitnutzer (freiwillig)',
                          hintText: 'name@beispiel.ch, …',
                          helperText: 'E-Mail-Adressen anderer Bewohner, mit Komma getrennt. Mitnutzer sehen das Netz samt WLAN-Passwort und können das Mitnutzen selbst beenden.',
                          helperMaxLines: 3,
                          errorText: _mitFehler,
                          errorMaxLines: 3,
                          border: rahmen,
                        ),
                      ),
                      if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _arbeitet || (neu && _wohnung == null) ? null : _senden, child: Text(_arbeitet ? 'Sende …' : (neu ? Tun.beantragen : Tun.speichern))),
                    ],
                  ]),
                ),
    );
  }
}

/// VRF eines Netzes waehlen: eigenes (fuer sich allein), ein vorhandenes oder ein neues.
/// Ergebnis: Record mit der Nummer (null = eigenes); kein Ergebnis bei Abbruch.
class VrfDialog extends StatefulWidget {
  const VrfDialog({super.key, required this.api, required this.antrag});
  final IspApi api;
  final NetzAntrag antrag;

  @override
  State<VrfDialog> createState() => _VrfDialogState();
}

class _VrfDialogState extends State<VrfDialog> {
  List<Vrf>? _vrfs;
  late int? _wahl = widget.antrag.vrfId;
  String? _fehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    try {
      final v = await widget.api.vrfs(widget.antrag.wohnungId!);
      if (mounted) setState(() => _vrfs = v);
    } catch (e) {
      if (mounted) {
        setState(() {
          _vrfs = const [];
          _fehler = fehlerSatz(e).satz;
        });
      }
    }
  }

  Future<void> _neu() async {
    final name = await showDialog<String>(context: context, builder: (_) => const VrfNameDialog());
    if (name == null || !mounted) return;
    setState(() => _arbeitet = true);
    try {
      final v = await widget.api.vrfAnlegen(widget.antrag.wohnungId!, name);
      if (mounted) {
        setState(() {
          _vrfs = [...?_vrfs, v];
          _wahl = v.id;
          _fehler = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = fehlerSatz(e).satz);
    }
    if (mounted) setState(() => _arbeitet = false);
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final v = _vrfs;
    return AlertDialog(
      title: Text('Netz-Gruppe für „${widget.antrag.titel}“'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Netze in derselben Gruppe erreichen sich gegenseitig, Netze in verschiedenen Gruppen nicht. „Für sich allein“ = dieses Netz sieht keine anderen.'),
          if (widget.antrag.status == 'deployed')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Beim Wechsel sind bestehende Verbindungen des Netzes kurz unterbrochen.', style: TextStyle(color: f.error)),
            ),
          const SizedBox(height: 8),
          if (v == null)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else
            RadioGroup<int>(
              groupValue: _wahl ?? 0,
              onChanged: (x) => setState(() => _wahl = x == 0 ? null : x),
              child: Column(children: [
                const RadioListTile<int>(contentPadding: EdgeInsets.zero, value: 0, title: Text('Für sich allein')),
                for (final x in v)
                  RadioListTile<int>(contentPadding: EdgeInsets.zero, value: x.id, title: Text(x.name), subtitle: Text('${x.netze} ${x.netze == 1 ? 'Netz' : 'Netze'}')),
              ]),
            ),
          TextButton.icon(onPressed: _arbeitet || v == null ? null : _neu, icon: const Icon(Icons.add), label: const Text('Neue Gruppe anlegen')),
          if (_fehler != null) Text(_fehler!, style: TextStyle(color: f.error)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(onPressed: v == null || _arbeitet ? null : () => Navigator.pop(context, (vrf: _wahl)), child: const Text('Speichern')),
      ],
    );
  }
}

/// Fragt den Namen eines neuen VRF ab (Regel des Servers).
class VrfNameDialog extends StatefulWidget {
  const VrfNameDialog({super.key});

  @override
  State<VrfNameDialog> createState() => _VrfNameDialogState();
}

class _VrfNameDialogState extends State<VrfNameDialog> {
  final _c = TextEditingController();
  String? _fehler;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Neue Netz-Gruppe'),
        content: TextField(
          controller: _c,
          autofocus: true,
          maxLength: 32,
          decoration: InputDecoration(labelText: 'Name der Gruppe', hintText: 'z. B. Heimnetz oder IoT', errorText: _fehler, errorMaxLines: 2, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () {
              final n = _c.text.trim();
              final f = fachNameFehler(n);
              if (f != null) return setState(() => _fehler = f);
              Navigator.pop(context, n);
            },
            child: const Text('Anlegen'),
          ),
        ],
      );
}
