// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import '../qr_bild.dart';
import 'anschluss.dart';

/// Eigene Netze: die Netzwerk-Antraege der Person und was daraus geworden ist. Ein eigenes Netz
/// ist vom Hausnetz getrennt (eigenes VLAN, auf Wunsch mit Router/DHCP von Rosenweg und eigenem
/// WLAN-Passwort). Das ist NICHT der Anschluss (Dose der Wohnung, siehe anschluss.dart).
/// Die Technik genehmigt jeden Antrag; die Regeln prueft der Server.
class EigeneNetzeTeil extends StatelessWidget {
  const EigeneNetzeTeil({super.key, required this.api, required this.dienste, required this.antraege, required this.geaendert});
  final IspApi api;
  final Dienste dienste;
  final List<NetzAntrag> antraege;
  final Future<void> Function() geaendert;

  Future<void> _formular(BuildContext context, [NetzAntrag? alt]) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => NetzAntragSeite(api: api, alt: alt)));
    if (ok != true) return;
    await geaendert();
    if (context.mounted) zeigeMeldung(context, alt == null ? 'Dein Antrag ist bei der Technik. Sie genehmigt ihn und teilt das VLAN zu.' : 'Der Antrag ist geändert.');
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: 'Eigene Netze',
      symbol: Icons.hub_outlined,
      erklaerung: 'Ein eigenes Netz ist vom Hausnetz getrennt und nur für deine Geräte da, z. B. für Smart-Home-Geräte oder ein Büro. '
          'Du beantragst es hier, die Technik genehmigt es und richtet es ein. '
          'Eine einzelne feste Adresse für ein Gerät brauchst du dafür nicht: die reservierst du in der Übersicht unter „Mein Anschluss“.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (antraege.isEmpty) Text('Keine Netzwerk-Anträge.', style: TextStyle(color: f.onSurfaceVariant)),
        for (final a in antraege) NetzKarte(antrag: a, api: api, dienste: dienste, geaendert: geaendert, aendern: () => _formular(context, a)),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: () => _formular(context), icon: const Icon(Icons.add), label: const Text('Netz beantragen')),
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
        ? ('Aus dem Netz austragen?', 'Du nutzt „${a.titel}“ dann nicht mehr mit. Das Netz selbst bleibt bestehen.', 'Austragen')
        : a.laeuft
            ? ('Netz löschen?', '„${a.titel}“ wird abgebaut. Alle Geräte in diesem Netz verlieren die Verbindung, auch die der Mitnutzer.', 'Netz löschen')
            : ('Antrag zurückziehen?', '„${a.titel}“ wird gelöscht.', 'Zurückziehen');
    final ok = await frage(context, titel, text, ja: ja, gefaehrlich: true);
    if (!ok || !mounted) return;
    try {
      await widget.api.netzLoeschen(a.id);
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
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

  void _einstellungen() {
    final e = widget.antrag.einstellungen ?? const <String, dynamic>{};
    final zeilen = <(String, Object?)>[
      ('IP-Bereich', e['dhcp_von'] != null && e['dhcp_bis'] != null ? '${e['dhcp_von']} – ${e['dhcp_bis']}' : null),
      ('Netz', e['subnet']),
      ('Subnetzmaske', e['maske']),
      ('Gateway', e['gateway']),
      ('DNS', (e['dns'] as List?)?.join(', ')),
      ('VLAN', e['vlan']),
      ('IPv6-Präfix', e['ipv6_praefix']),
      ('IPv6-Gateway', e['ipv6_gateway']),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Werte deines Netzes'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Per DHCP (IPv4) und SLAAC (IPv6) bekommen die Geräte diese Werte automatisch.'),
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
        if (a.vxlanText != null) Text('VXLAN: ${a.vxlanText}. Der Router macht hier kein Gateway und kein DHCP.', style: t.bodySmall),
        if (a.subnet && !a.vxlan && a.status != 'rejected') Text('VRF: ${a.vrfName ?? 'eigenes (für sich allein)'}', style: t.bodySmall),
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
              label: Text(!a.eigentuemer ? 'Austragen' : (a.laeuft ? 'Netz löschen' : 'Zurückziehen')),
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
          _fehler = fehlerText(e);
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
  late bool _subnet = widget.alt?.subnet ?? true;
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
      }
    } catch (e) {
      if (mounted) setState(() => _ladeFehler = e);
    }
  }

  Future<void> _senden() async {
    final name = _name.text.trim(), zweck = _zweck.text.trim();
    final falsch = <String>[];
    final mit = mitnutzerAusText(_mit.text, ungueltig: falsch);
    setState(() {
      _nameFehler = netzNameFehler(name);
      _zweckFehler = zweck.isEmpty ? 'Bitte kurz sagen, wofür das Netz gebraucht wird.' : (zweck.length > 2000 ? 'Höchstens 2000 Zeichen.' : null);
      _mitFehler = falsch.isEmpty ? null : 'Keine E-Mail-Adresse: ${falsch.join(', ')}';
      _fehler = null;
    });
    if (_nameFehler != null || _zweckFehler != null || _mitFehler != null) return;
    final felder = <String, dynamic>{
      'gewuenschter_name': name.isEmpty ? null : name,
      'zweck': zweck,
      'gewuenschte_groesse': _groesse.isEmpty ? null : _groesse,
      'geraete_anzahl': int.tryParse(_anzahl.text.trim()),
      'internet_zugriff': _internet,
      'kind': _subnet ? 'subnet' : 'vlan',
      'with_wlan': _wlan,
      'mitnutzer_emails': mit,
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
          _fehler = fehlerText(e);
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
                      const Hinweis('Für dich ist keine Einheit im Rosenweg erfasst, zu der ein Netz gehören könnte. Bitte bei der Verwaltung melden.')
                    else ...[
                      const Hinweis('Die Technik genehmigt den Antrag und teilt die VLAN-Nummer zu (nach Haus, z. B. 901–999 für Rosenweg 9). '
                          'Bis dahin kannst du ihn ändern oder zurückziehen.'),
                      const SizedBox(height: 12),
                      if (neu) ...[
                        DropdownButtonFormField<int>(
                          initialValue: _wohnung,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Gehört zu', border: rahmen),
                          items: [for (final x in e) DropdownMenuItem(value: x.wohnungId, child: Text(x.name, overflow: TextOverflow.ellipsis))],
                          onChanged: _arbeitet ? null : (v) => setState(() => _wohnung = v),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Text('Art', style: Theme.of(context).textTheme.titleSmall),
                      RadioGroup<bool>(
                        groupValue: _subnet,
                        onChanged: (v) => setState(() => _subnet = v ?? true),
                        child: const Column(children: [
                          RadioListTile<bool>(
                            contentPadding: EdgeInsets.zero,
                            value: true,
                            title: Text('Netz mit Router und DHCP'),
                            subtitle: Text('Rosenweg betreibt Router und Adressvergabe. Du steckst nur Geräte ein.'),
                          ),
                          RadioListTile<bool>(
                            contentPadding: EdgeInsets.zero,
                            value: false,
                            title: Text('Nur VLAN'),
                            subtitle: Text('Du bekommst nur das abgetrennte Netz. Router und Adressvergabe machst du selbst.'),
                          ),
                        ]),
                      ),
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
                          helperText: 'E-Mail-Adressen anderer Bewohner, mit Komma getrennt. Mitnutzer sehen das Netz samt WLAN-Passwort und können sich austragen.',
                          helperMaxLines: 3,
                          errorText: _mitFehler,
                          errorMaxLines: 3,
                          border: rahmen,
                        ),
                      ),
                      if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _arbeitet || (neu && _wohnung == null) ? null : _senden, child: Text(_arbeitet ? 'Sende …' : (neu ? 'Antrag stellen' : 'Speichern'))),
                    ],
                  ]),
                ),
    );
  }
}
