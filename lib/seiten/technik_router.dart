// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_router.dart';
import 'technik_senden.dart';
import '../texte.dart';

const _rahmen = OutlineInputBorder();

/// «1 eigenes Netz» / «3 eigene Netze».
String _netze(int n) => n == 1 ? '1 eigenes Netz' : '$n eigene Netze';

/// Zweck eines Präfixes im Verzeichnis (Wert der API) als Wort; Unbekanntes bleibt stehen.
String _zweck(String roh) => switch (roh) {
      'rk' => 'Kooperation',
      'usernetz-router' => 'Router für eigene Netze',
      'client-router' => 'eigener Router',
      _ => roh,
    };
const _fest = TextStyle(fontFamily: 'monospace');

/// Reiter «Router-LXCs» der Technik: Usernetz-Router je Client-VLAN hinterlegen, aendern, loeschen,
/// fehlende Router-CTs ueber die PVE-API anlegen (mit Rueckfrage – das wirkt im Cluster), und das
/// IPv6-Verzeichnis lesen.
class TkRouterSeite extends StatefulWidget {
  const TkRouterSeite({super.key, required this.api, required this.fehlerAnzeige});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  @override
  State<TkRouterSeite> createState() => _TkRouterSeiteState();
}

class _TkRouterSeiteState extends State<TkRouterSeite> {
  List<TkRouterEintrag>? _router;
  String? _pveFehler;
  List<TkV6Praefix>? _v6;
  bool _v6Fehlt = false;
  Object? _fehler;

  /// Laeuft gerade ein Anlegen ueber die PVE-API (dauert je CT bis zu einer Minute)?
  bool _legtAn = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await widget.api.tkRouterListe();
      if (!mounted) return;
      setState(() {
        _router = r.liste;
        _pveFehler = r.pveFehler;
      });
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
      return;
    }
    // Das Verzeichnis ist nur Anzeige: laedt es nicht, bleibt die Router-Liste stehen (wie im Web)
    try {
      final v = await widget.api.tkV6Verzeichnis();
      if (mounted) {
        setState(() {
          _v6 = v;
          _v6Fehlt = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _v6Fehlt = true);
    }
  }

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden. Liefert das Ergebnis
  /// der Aktion oder null (abgebrochen, Fehler, wartet auf die Bestaetigung per E-Mail).
  Future<T?> _aktion<T extends Object>({
    required String titel,
    required String zusammenfassung,
    required List<String> folgen,
    required Future<T> Function() aktion,
    required String ja,
    bool gefaehrlich = true,
  }) async {
    T? wert;
    try {
      final r = await heikleAktion<T>(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, ja: ja, gefaehrlich: gefaehrlich, aktion: (_) => aktion());
      if (r.abgebrochen) return null;
      wert = r.wert;
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
    }
    if (mounted) await _laden();
    return wert;
  }

  Future<void> _dialog([TkRouterEintrag? r]) async {
    final formular = GlobalKey<_RouterFormularState>();
    final ok = await zeigeFormularDialog(
      context,
      titel: mitFachImmer(r == null ? 'Router für eigene Netze anlegen' : 'Router für eigene Netze bearbeiten', 'Usernetz-Router'),
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        try {
          await tkSenden(context, () => widget.api.tkRouterSpeichern(r?.id, s.felder));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _RouterFormular(key: formular, router: r),
    );
    if (ok == true) await _laden();
  }

  Future<void> _loeschen(TkRouterEintrag r) => _aktion<bool>(
      titel: 'Router-Eintrag löschen?',
      zusammenfassung: 'Client-VLAN ${r.clientVlan ?? '?'} · ${r.geraet}${r.bezeichnung != null ? ' · ${r.bezeichnung}' : ''}',
      folgen: const [
        'Nur der Eintrag im Portal wird gelöscht – der Router selbst (CT bzw. RouterOS-Gerät) wird nicht angefasst.',
        'Geht nur, wenn kein bewilligtes oder laufendes eigenes Netz mehr auf ihn zeigt.',
      ],
      ja: Tun.loeschen,
      aktion: () async {
        await widget.api.tkRouterLoeschen(r.id);
        return true;
      });

  Future<void> _anlegen({TkRouterEintrag? einer}) async {
    final e = await _aktion<TkBootstrap>(
        titel: einer == null ? 'Fehlende Router-CTs anlegen?' : 'Router-CT anlegen?',
        zusammenfassung: einer == null ? 'Alle aktiven Router-CTs anlegen, die im Cluster noch fehlen.' : 'CT ${einer.lxc ?? '?'} für Client-VLAN ${einer.clientVlan ?? '?'}',
        folgen: const [
          'Der CT wird über die PVE-API im Cluster angelegt und gestartet (Debian 13). Das dauert je CT etwa 30 bis 60 Sekunden.',
          'Bestehende CTs werden nicht verändert.',
          'Danach muss das Init-Script von Hand auf den PVE-Hosts laufen – es steht im Ergebnis.',
        ],
        ja: Tun.anlegen,
        gefaehrlich: false,
        // Der Laufbalken zeigt nur das Anlegen selbst, nicht schon die Rückfrage
        aktion: () async {
          if (mounted) setState(() => _legtAn = true);
          try {
            return await (einer == null ? widget.api.tkRouterBootstrapAlle() : widget.api.tkRouterBootstrap(einer.id));
          } finally {
            if (mounted) setState(() => _legtAn = false);
          }
        });
    if (!mounted) return;
    if (e != null) await showDialog<void>(context: context, builder: (_) => _BootstrapDialog(ergebnis: e));
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final liste = _router;
    if (liste == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final v6 = _v6;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Erklaerung('Je offiziellem Client-VLAN (z. B. 9, 99, 139) gibt es einen Router: einen Router-CT auf Proxmox oder ein MikroTik-Gerät (RouterOS). '
            'Er ist Gateway und DHCP für alle eigenen Netze in diesem VLAN. '
            'Hier hinterlegen Sie die Geräte von Hand. Die Netze selbst entstehen, wenn ein Antrag eingerichtet wird.'),
        const SizedBox(height: 8),
        if (_legtAn) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            Tooltip(
              message: 'Alle fehlenden CTs anlegen und starten',
              child: OutlinedButton.icon(onPressed: _legtAn ? null : _anlegen, icon: const Icon(Icons.rocket_launch_outlined), label: const Text('Fehlende anlegen')),
            ),
            FilledButton.icon(onPressed: _dialog, icon: const Icon(Icons.add), label: const Text('Router erfassen')),
          ]),
        ),
        const SizedBox(height: 8),
        if (_pveFehler != null) ...[
          Hinweis('Der PVE-Cluster liess sich nicht abfragen ($_pveFehler). Darum fehlen Ort und Zustand der Router-CTs.', art: HinweisArt.warnung),
          const SizedBox(height: 8),
        ],
        if (liste.isEmpty) Text('Noch keine Router hinterlegt.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final r in liste)
          Card(
            key: ValueKey('router-${r.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text('Client-VLAN ${r.clientVlan ?? '?'} · ${r.bezeichnung ?? '—'}', style: t.titleSmall)),
                  StatusSchild(r.aktiv ? 'aktiv' : 'nicht aktiv', art: r.aktiv ? StatusArt.gut : StatusArt.grau),
                ]),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  SelectableText(r.geraet, style: _fest.merge(t.bodyMedium)),
                  if (!r.routeros && r.liveNode != null) Text(r.liveNode!, style: t.bodySmall),
                  if (r.zustandText != null)
                    StatusSchild(r.zustandText!, art: switch (r.liveStatus) { 'running' => StatusArt.gut, 'stopped' => StatusArt.grau, _ => StatusArt.schlecht }),
                  if (r.routeros && r.liveUsernetze != null) Text('${_netze(r.liveUsernetze!)} eingerichtet', style: grau),
                ]),
                if (r.liveFehler != null) Text('Fehler: ${r.liveFehler}', style: t.bodySmall?.copyWith(color: f.error)),
                SelectableText('Mgmt-IP ${r.mgmtIp ?? '—'} · Upstream-GW ${r.upstreamGateway ?? '—'}', style: _fest.merge(t.bodySmall)),
                Text(['${r.antraege} ${r.antraege == 1 ? 'Antrag' : 'Anträge'}', if (r.pveHost != null) 'PVE-Host ${r.pveHost}'].join(' · '), style: grau),
                if (r.notizen != null) Text(r.notizen!, style: grau),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                    if (r.anlegbar)
                      Tooltip(message: 'CT über die PVE-API anlegen und starten', child: TextButton(onPressed: _legtAn ? null : () => _anlegen(einer: r), child: const Text(Tun.anlegen))),
                    TextButton(onPressed: () => _dialog(r), child: const Text('Bearbeiten')),
                    TextButton(onPressed: () => _loeschen(r), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
                  ]),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 24),
        Text('IPv6-Verzeichnis 2a02:16a:1400:f000::/52', style: t.titleSmall),
        const SizedBox(height: 4),
        Text(
            'f000 RK · f010–f180 Router für eigene Netze je Haus (f<HH>0, je eigenem Netz ein /64) · f190–f1f0 Reserve Häuser · f200–fff0 eigene Router der Wohnungen, '
            'je Haus ein Block f2xx…ffxx (Reiter «IPv6 für eigene Router»). Einträge entstehen beim Einrichten bzw. Bewilligen. Die UDM routet jedes /60 statisch '
            'an den Router bzw. an die WAN-Adresse des eigenen Routers.',
            style: grau),
        const SizedBox(height: 8),
        if (_v6Fehlt)
          Text('Das Verzeichnis liess sich nicht laden.', style: t.bodySmall?.copyWith(color: f.error))
        else if (v6 == null)
          const LinearProgressIndicator()
        else if (v6.isEmpty)
          Text('Noch keine Präfixe vergeben.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic))
        else
          for (final p in v6)
            Card(
              key: ValueKey('v6p-${p.praefix}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SelectableText(p.praefix, style: _fest.merge(t.bodyMedium)),
                  Text(['${_zweck(p.zweck)}${p.rk ? ' (RK)' : ''}', p.router ?? '—', _netze(p.usernetze)].join(' · '), style: t.bodySmall),
                  if (p.bemerkung != null) Text(p.bemerkung!, style: t.bodySmall),
                  if (p.erstellt.isNotEmpty) Text(p.erstellt, style: grau),
                ]),
              ),
            ),
      ]),
    );
  }
}

/// Ergebnis des Anlegens: je CT eine Zeile, dazu das Init-Script fuers Innere der CTs.
class _BootstrapDialog extends StatelessWidget {
  const _BootstrapDialog({required this.ergebnis});
  final TkBootstrap ergebnis;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final e = ergebnis;
    final script = e.script;
    return AlertDialog(
      title: const Text('Ergebnis: Router-CTs anlegen'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e.neu} neu angelegt · ${e.vorhanden} existierten schon · ${e.fehlgeschlagen} fehlgeschlagen', style: t.titleSmall),
            const SizedBox(height: 8),
            for (final z in e.zeilen)
              Text(
                  [
                    '${z.ok ? (z.uebersprungen != null ? 'übersprungen' : 'ok') : 'Fehler'}: CT ${z.lxc}${z.node != null ? ' auf ${z.node}' : ''}${z.hostname != null ? ' (${z.hostname})' : ''}',
                    ?z.uebersprungen,
                    ?z.fehler,
                  ].join(' — '),
                  style: t.bodySmall?.copyWith(color: z.ok ? (z.uebersprungen != null ? f.onSurfaceVariant : RosenwegFarben.gut) : f.error)),
            if (script != null) ...[
              const SizedBox(height: 12),
              Text('Init-Script (apt, dnsmasq, nftables, HA) – auf jedem PVE-Host ausführen:', style: t.labelLarge),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: f.surfaceContainerHighest,
                child: SelectableText(script, style: _fest.merge(t.bodySmall)),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('In die Zwischenablage'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: script));
                    if (context.mounted) zeigeMeldung(context, 'Script kopiert.');
                  },
                ),
              ),
              Text('Hinweis: pct exec geht nur lokal – das Script auf jedem der drei PVE-Hosts ausführen; es überspringt CTs, die nicht dort liegen.', style: t.bodySmall),
            ],
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text(Tun.schliessen))],
    );
  }
}

/// Felder eines Usernetz-Routers, wie im Web. Je nach Geraet zaehlt die LXC-ID oder der Name des RouterOS-Geraets.
class _RouterFormular extends StatefulWidget {
  const _RouterFormular({super.key, this.router});
  final TkRouterEintrag? router;

  @override
  State<_RouterFormular> createState() => _RouterFormularState();
}

class _RouterFormularState extends State<_RouterFormular> {
  late final TkRouterEintrag? _alt = widget.router;
  late String _art = _alt?.art ?? 'lxc';
  late String _pve = tkPveHosts.contains(_alt?.pveHost) ? _alt!.pveHost! : '';
  late bool _aktiv = _alt?.aktiv ?? true;
  late final _vlan = TextEditingController(text: '${_alt?.clientVlan ?? ''}');
  late final _name = TextEditingController(text: _alt?.bezeichnung ?? '');
  late final _ros = TextEditingController(text: _alt?.routerosSwitch ?? '');
  late final _lxc = TextEditingController(text: '${_alt?.lxc ?? ''}');
  late final _mgmt = TextEditingController(text: _alt?.mgmtIp ?? '');
  late final _gw = TextEditingController(text: _alt?.upstreamGateway ?? '');
  late final _notizen = TextEditingController(text: _alt?.notizen ?? '');

  bool get _routeros => _art == 'routeros';

  @override
  void dispose() {
    for (final c in [_vlan, _name, _ros, _lxc, _mgmt, _gw, _notizen]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Dieselbe Vorpruefung wie im Web; alles Weitere prueft der Server.
  String? pruefen() {
    final vlan = int.tryParse(_vlan.text.trim()) ?? 0;
    if (_routeros) return vlan == 0 || _ros.text.trim().isEmpty ? 'Client-VLAN-ID und RouterOS-Gerät sind Pflicht.' : null;
    return vlan == 0 || (int.tryParse(_lxc.text.trim()) ?? 0) == 0 ? 'Client-VLAN-ID und LXC-ID sind Pflicht.' : null;
  }

  Map<String, dynamic> get felder {
    String? text(TextEditingController c) => c.text.isEmpty ? null : c.text;
    final lxc = int.tryParse(_lxc.text.trim()) ?? 0;
    return {
      'client_vlan_id': int.tryParse(_vlan.text.trim()),
      'bezeichnung': text(_name),
      'art': _art,
      'routeros_switch': _routeros && _ros.text.trim().isNotEmpty ? _ros.text.trim() : null,
      'lxc_id': _routeros || lxc == 0 ? null : lxc,
      'pve_host': _pve.isEmpty ? null : _pve,
      'mgmt_ip': text(_mgmt),
      'upstream_gateway': text(_gw),
      'notizen': text(_notizen),
      'active': _aktiv,
    };
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          key: const ValueKey('cvr-vlan'),
          controller: _vlan,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Client-VLAN-ID *',
            hintText: 'z. B. 9, 99, 139',
            helperText: 'Offizieller Client-VLAN-Tag (1–4094). Pro VLAN nur ein Router.',
            border: _rahmen,
          ),
        ),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('cvr-name'), controller: _name, decoration: const InputDecoration(labelText: 'Bezeichnung', hintText: 'z. B. RW9 Bewohner-Sammel', border: _rahmen)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('cvr-art'),
          initialValue: _art,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Gerät *', helperText: 'Wechsel nur, wenn kein eigenes Netz mehr darauf läuft (sonst zuerst umziehen).', helperMaxLines: 2, border: _rahmen),
          items: const [
            DropdownMenuItem(value: 'lxc', child: Text('Router-CT (Proxmox, router-api)')),
            DropdownMenuItem(value: 'routeros', child: Text('MikroTik RouterOS (z. B. CRS309)')),
          ],
          onChanged: (v) => setState(() => _art = v ?? 'lxc'),
        ),
        const SizedBox(height: 12),
        if (_routeros)
          TextField(
            key: const ValueKey('cvr-ros'),
            controller: _ros,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'RouterOS-Gerät (Name aus ROUTEROS_SWITCHES) *', hintText: 'z. B. r9-wohnungen', border: _rahmen),
          )
        else
          TextField(
            key: const ValueKey('cvr-lxc'),
            controller: _lxc,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'LXC-ID (Proxmox CT) *', hintText: 'z. B. 290', helperText: 'Sie legen die CT-ID fest.', border: _rahmen),
          ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('cvr-pve'),
          initialValue: _pve,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'PVE-Host', border: _rahmen),
          items: [const DropdownMenuItem(value: '', child: Text('— wählen —')), for (final h in tkPveHosts) DropdownMenuItem(value: h, child: Text(h))],
          onChanged: (v) => setState(() => _pve = v ?? ''),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('cvr-mgmt'),
          controller: _mgmt,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Mgmt-IP', hintText: 'z. B. 100.64.9.1', helperText: 'Muss für SSH und das Einrichten erreichbar sein.', border: _rahmen),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('cvr-gw'),
          controller: _gw,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Upstream-Gateway',
            hintText: 'z. B. 10.0.9.1',
            helperText: 'Default-Route des Routers ins Client-VLAN (typisch UDM-Gateway).',
            helperMaxLines: 2,
            border: _rahmen,
          ),
        ),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('cvr-notes'), controller: _notizen, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notizen', border: _rahmen)),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _aktiv,
          onChanged: (v) => setState(() => _aktiv = v ?? false),
          title: const Text('Aktiv (für neue Anträge verfügbar)'),
        ),
      ]);
}
