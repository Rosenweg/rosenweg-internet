// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import '../qr_bild.dart';
import '../wireguard.dart';

/// VPN: die VPN-Konten (WireGuard) der Person. Der Schluessel entsteht auf diesem Geraet, an die
/// API geht nur der oeffentliche (Entscheid Stefan 28.11.2026). Die App zeigt QR und Datei
/// zum Import in die WireGuard-App; den Tunnel schaltet die WireGuard-App.
class VpnSeite extends StatefulWidget {
  const VpnSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<VpnSeite> createState() => _VpnSeiteState();
}

class _VpnSeiteState extends State<VpnSeite> {
  List<VpnKonto>? _konten;
  Set<int> _lokal = {};
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final k = await widget.api.vpnKonten();
      final lokal = <int>{};
      for (final v in k) {
        if (await widget.dienste.vpn.konfiguration(v.id) != null) lokal.add(v.id);
      }
      if (mounted) {
        setState(() {
          _konten = k;
          _lokal = lokal;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _neu() async {
    final id = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => VpnNeuSeite(api: widget.api, dienste: widget.dienste)));
    await _laden();
    if (id != null && mounted) _oeffnen(_konten?.where((k) => k.id == id).firstOrNull);
  }

  Future<void> _oeffnen(VpnKonto? k) async {
    if (k == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => VpnKontoSeite(konto: k, api: widget.api, dienste: widget.dienste)));
    await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final konten = _konten;
    if (konten == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _laden,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            const Hinweis('Mit dem VPN bist du unterwegs im Netz deines Hauses, als wärst du zuhause. '
                'Du brauchst dafür die WireGuard-App. Ein VPN-Konto gilt für ein Gerät: lege für jedes Gerät ein eigenes an.'),
            const SizedBox(height: 8),
            if (konten.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Noch kein VPN-Konto. Unten kannst du eines anlegen.'))),
            for (final k in konten)
              Card(
                child: ListTile(
                  leading: Icon(k.gesperrt ? Icons.lock_outline : Icons.vpn_key_outlined, color: k.gesperrt ? f.error : null),
                  title: Text(k.bezeichnung),
                  subtitle: Text([
                    if (k.gesperrt) 'Gesperrt${k.gesperrtGrund != null ? ': ${k.gesperrtGrund}' : ''}' else if (!k.aktiv) 'Ausgeschaltet',
                    if (k.ip != null) k.ip!,
                    _lokal.contains(k.id) ? 'Schlüssel auf diesem Gerät' : 'Schlüssel nicht auf diesem Gerät',
                    if (k.letzterKontakt != null) 'zuletzt verbunden ${_vor(k.letzterKontakt!)}',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _oeffnen(k),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('Neues VPN-Konto')),
    );
  }
}

String _vor(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 2) return 'gerade eben';
  if (d.inHours < 1) return 'vor ${d.inMinutes} Minuten';
  if (d.inDays < 1) return 'vor ${d.inHours} Stunden';
  return 'vor ${d.inDays} Tagen';
}

/// Neues Konto: Name, wohin, Schluessel auf dem Geraet erzeugen, an die API nur den oeffentlichen.
class VpnNeuSeite extends StatefulWidget {
  const VpnNeuSeite({super.key, required this.api, required this.dienste, this.erzeugen});
  final IspApi api;
  final Dienste dienste;

  /// Fuer Tests: fester Schluessel statt Zufall.
  final WgSchluessel Function()? erzeugen;

  @override
  State<VpnNeuSeite> createState() => _VpnNeuSeiteState();
}

class _VpnNeuSeiteState extends State<VpnNeuSeite> {
  final _name = TextEditingController(text: 'Mein Gerät');
  List<VpnOption>? _optionen;
  int? _vlan;
  Object? _fehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final o = await widget.api.vpnOptionen();
      if (mounted) {
        setState(() {
          _optionen = o;
          _vlan = o.isEmpty ? null : o.first.vlan;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _anlegen() async {
    final bez = _name.text.trim();
    if (bez.isEmpty || _vlan == null) return;
    setState(() => _arbeitet = true);
    try {
      final schluessel = (widget.erzeugen ?? wgSchluesselErzeugen)();
      final r = await widget.api.vpnAnlegen(bezeichnung: bez, vlan: _vlan!, oeffentlich: schluessel.oeffentlich);
      final konfig = wgKonfiguration(r.vorlage, schluessel.privat);
      try {
        await widget.dienste.vpn.merken(r.id, konfig);
      } catch (e) {
        Protokoll.schreiben('VPN merken', e);
        if (mounted) zeigeMeldung(context, 'Das VPN-Konto ist angelegt, aber der Schlüssel liess sich auf diesem Gerät nicht speichern. Bitte jetzt gleich importieren.', fehler: true);
      }
      if (mounted) Navigator.of(context).pop(r.id);
    } catch (e) {
      if (mounted) {
        setState(() => _arbeitet = false);
        zeigeMeldung(context, fehlerText(e), fehler: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _optionen;
    return Scaffold(
      appBar: AppBar(title: const Text('Neues VPN-Konto')),
      body: _fehler != null
          ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
          : o == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (o.isEmpty)
                      const Hinweis('Ein VPN-Konto ins Hausnetz gibt es für Bewohner mit einer Wohnung im Rosenweg, ab dem Einzug.')
                    else ...[
                      TextField(
                        controller: _name,
                        maxLength: 60,
                        decoration: const InputDecoration(labelText: 'Name des Geräts', helperText: 'z. B. Handy von Erika, Laptop', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 8),
                      if (o.length > 1)
                        DropdownButtonFormField<int>(
                          initialValue: _vlan,
                          decoration: const InputDecoration(labelText: 'Wohin', border: OutlineInputBorder()),
                          items: [for (final x in o) DropdownMenuItem(value: x.vlan, child: Text(x.name))],
                          onChanged: (v) => setState(() => _vlan = v),
                        )
                      else
                        Text('Ziel: ${o.first.name}'),
                      const SizedBox(height: 12),
                      const Hinweis('Der Schlüssel entsteht auf diesem Gerät und bleibt hier. '
                          'Rosenweg bekommt nur den öffentlichen Teil, mit dem niemand etwas anfangen kann.'),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _arbeitet ? null : _anlegen,
                        icon: _arbeitet ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.vpn_key),
                        label: const Text('VPN-Konto anlegen'),
                      ),
                    ],
                  ]),
                ),
    );
  }
}

/// Ein Konto: QR und Datei zum Import in die WireGuard-App, umbenennen, loeschen.
class VpnKontoSeite extends StatefulWidget {
  const VpnKontoSeite({super.key, required this.konto, required this.api, required this.dienste});
  final VpnKonto konto;
  final IspApi api;
  final Dienste dienste;

  @override
  State<VpnKontoSeite> createState() => _VpnKontoSeiteState();
}

class _VpnKontoSeiteState extends State<VpnKontoSeite> {
  String? _konfig;
  bool _geladen = false;
  bool _text = false;
  late String _name = widget.konto.bezeichnung;

  @override
  void initState() {
    super.initState();
    () async {
      final k = await widget.dienste.vpn.konfiguration(widget.konto.id);
      if (mounted) {
        setState(() {
          _konfig = k;
          _geladen = true;
        });
      }
    }();
  }

  String get _dateiName => 'rosenweg-${_name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')}.conf';

  Future<void> _umbenennen() async {
    final c = TextEditingController(text: _name);
    final neu = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Umbenennen'),
        content: TextField(controller: c, autofocus: true, maxLength: 60, decoration: const InputDecoration(labelText: 'Name des Geräts')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Speichern')),
        ],
      ),
    );
    c.dispose();
    if (neu == null || neu.isEmpty || neu == _name || !mounted) return;
    try {
      await widget.api.vpnUmbenennen(widget.konto.id, neu);
      if (mounted) setState(() => _name = neu);
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _loeschen() async {
    final ja = await frage(context, 'VPN-Konto löschen?',
        'Das VPN-Konto „$_name“ wird bei Rosenweg gelöscht und der Schlüssel auf diesem Gerät entfernt. Das Gerät kommt danach nicht mehr ins Hausnetz.',
        ja: 'Löschen', gefaehrlich: true);
    if (!ja || !mounted) return;
    try {
      await widget.api.vpnLoeschen(widget.konto.id);
      await widget.dienste.vpn.vergessen(widget.konto.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.konto;
    final konfig = _konfig;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(_name), actions: [
        IconButton(tooltip: 'Umbenennen', onPressed: _umbenennen, icon: const Icon(Icons.edit_outlined)),
        IconButton(tooltip: 'Löschen', onPressed: _loeschen, icon: const Icon(Icons.delete_outline)),
      ]),
      body: !_geladen
          ? const LadeAnzeige()
          : RosenwegInhalt(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                if (k.gesperrt)
                  Hinweis('Dieses VPN-Konto ist gesperrt${k.gesperrtGrund != null ? ' (${k.gesperrtGrund})' : ''}. Es kommt nicht mehr ins Hausnetz.')
                else if (konfig == null)
                  const Hinweis('Der Schlüssel dieses VPN-Kontos liegt nicht auf diesem Gerät. Er bleibt dort, wo das Konto angelegt wurde. '
                      'Lege hier ein neues VPN-Konto an, wenn du dieses Gerät verbinden willst.')
                else
                  Geheim(
                    schutz: widget.dienste.schutz,
                    kind: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Center(
                        child: QrBild(data: konfig, groesse: 260, beschreibung: 'QR-Code des VPN-Kontos'),
                      ),
                      const SizedBox(height: 12),
                      Text('Auf dem Handy oder Tablet', style: t.titleSmall),
                      const Text('WireGuard-App öffnen, „+“ antippen, „QR-Code scannen“ und diesen Code scannen.'),
                      const SizedBox(height: 8),
                      Text('Auf dem Computer', style: t.titleSmall),
                      const Text('Die Datei sichern und in der WireGuard-App „Tunnel aus Datei importieren“ wählen. '
                          'Unter Linux: nmcli connection import type wireguard file <Datei>.'),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, children: [
                        FilledButton.tonalIcon(
                          onPressed: () => dateiSpeichern(context, DateiDaten(name: _dateiName, bytes: Uint8List.fromList(utf8.encode(konfig)), typ: 'text/plain')),
                          icon: const Icon(Icons.save_alt),
                          label: const Text('Als Datei sichern'),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _text = !_text),
                          icon: Icon(_text ? Icons.visibility_off_outlined : Icons.article_outlined),
                          label: Text(_text ? 'Text verbergen' : 'Text zeigen'),
                        ),
                      ]),
                      if (_text) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(konfig, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
                      const SizedBox(height: 8),
                      Text('Der QR-Code und die Datei enthalten deinen privaten Schlüssel. Gib sie nicht weiter.', style: t.bodySmall),
                    ]),
                  ),
                const SizedBox(height: 16),
                if (k.ip != null) Text('Adresse im Netz: ${k.ip}', style: t.bodySmall),
                if (k.letzterKontakt != null) Text('Zuletzt verbunden ${_vor(k.letzterKontakt!)}', style: t.bodySmall),
              ]),
            ),
    );
  }
}
