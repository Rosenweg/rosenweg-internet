// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import 'anschluss.dart' show AngabeZeile;
import '../texte.dart';

/// IPv6 fuer den eigenen Router: ein eigenes /60 (16 Netze zu /64), fest an den Router hinter
/// dem Anschluss geroutet. Beantragen fuer ein Geraet mit reservierter Adresse (oder den Router
/// am Anschluss); die Technik bestaetigt. Die Regeln prueft der Server.
class V6Teil extends StatelessWidget {
  const V6Teil({super.key, required this.api, required this.daten, required this.geaendert});
  final IspApi api;
  final V6Daten daten;
  final Future<void> Function() geaendert;

  Future<void> _neu(BuildContext context) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => V6Dialog(api: api, daten: daten));
    if (ok != true) return;
    await geaendert();
    if (context.mounted) zeigeMeldung(context, 'Ihr Antrag ist bei der Technik. Sie bewilligt ihn und teilt die Netze zu.');
  }

  Future<void> _zurueck(BuildContext context, V6Antrag a) async {
    final ok = await frage(context, 'Antrag zurückziehen?', 'Der Antrag für „${a.titel}“ wird gelöscht.', ja: 'Zurückziehen', gefaehrlich: true);
    if (!ok || !context.mounted) return;
    try {
      await api.v6Zurueckziehen(a.id);
    } catch (e) {
      if (context.mounted) zeigeFehler(context, e);
    }
    await geaendert();
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final frei = daten.geraete.any((g) => !daten.vergeben(g));
    return Abschnitt(
      titel: mitFach(Wort.v6Router, Wort.v6RouterFach),
      symbol: Icons.router_outlined,
      erklaerung: 'Betreiben Sie hinter Ihrem Anschluss einen eigenen Router, bekommt er eigene IPv6-Netze: 16 Stück, fest für ihn '
          '(Fachwort: ein /60, das sind 16 Netze zu /64). Die Technik bewilligt jeden Antrag. '
          'Ohne eigenen Router brauchen Sie das nicht: Ihre Geräte haben IPv6 schon vom Hausnetz.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (daten.antraege.isEmpty) Text('Keine Anträge.', style: TextStyle(color: f.onSurfaceVariant)),
        for (final a in daten.antraege) _V6Karte(antrag: a, zurueck: () => _zurueck(context, a)),
        const SizedBox(height: 8),
        if (daten.geraete.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Zuerst in der Übersicht beim Anschluss den Router eintragen (MAC-Adresse seines WAN-Anschlusses).',
                style: TextStyle(color: f.onSurfaceVariant)),
          ),
        FilledButton.icon(onPressed: frei ? () => _neu(context) : null, icon: const Icon(Icons.add), label: const Text('IPv6-Netze beantragen')),
      ]),
    );
  }
}

class _V6Karte extends StatelessWidget {
  const _V6Karte({required this.antrag, required this.zurueck});
  final V6Antrag antrag;
  final VoidCallback zurueck;

  @override
  Widget build(BuildContext context) {
    final a = antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const fest = TextStyle(fontFamily: 'monospace');
    final farbe = switch (a.status) { 'aktiv' => Colors.green.shade700, 'abgelehnt' => f.error, 'entzogen' => f.onSurfaceVariant, _ => f.tertiary };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.titel, style: t.titleSmall),
        Text(a.statusText, style: TextStyle(color: farbe, fontWeight: FontWeight.w600)),
        Text([a.wohnung ?? 'Anschluss', ?a.ip, a.mac].join(' · '), style: t.bodySmall),
        if (a.ablehnungGrund != null) Text('Ablehnung: ${a.ablehnungGrund}', style: TextStyle(color: f.error)),
        if (a.praefix != null) ...[
          const SizedBox(height: 4),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
            const Text('Ihre Netze (Präfix):'),
            SelectableText(a.praefix!, style: fest.copyWith(fontWeight: FontWeight.w600)),
          ]),
          if (a.praefixe64.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text('Die ${a.praefixe64.length} Netze (/64) daraus', style: t.bodyMedium),
                children: [for (final p in a.praefixe64) SelectableText(p, style: fest)],
              ),
            ),
          if (a.wanZeilen.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 4),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('WAN Ihres Routers (Hausnetz)', style: t.labelLarge),
                for (final (name, wert) in a.wanZeilen) AngabeZeile(name, wert),
                const SizedBox(height: 4),
                Text(
                    [
                      if (a.wan?['adresse'] != null) 'An die «Adresse des Routers» ist Ihr Präfix geroutet – sie muss so bleiben.',
                      if (a.wan?['gateway'] != null) 'Per SLAAC kommen Gateway und DNS von selbst; eintragen müssen Sie sie nur bei einem von Hand eingerichteten WAN.',
                    ].join(' '),
                    style: t.bodySmall),
              ]),
            ),
          for (final h in a.hinweise)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('•  '),
                Expanded(child: Text(h, style: t.bodySmall)),
              ]),
            ),
        ],
        if (a.status == 'beantragt')
          TextButton.icon(onPressed: zurueck, icon: const Icon(Icons.delete_outline), label: const Text('Zurückziehen'))
        else if (a.status == 'aktiv')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Brauchen Sie die Netze nicht mehr? Bitte der Technik melden.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          ),
      ]),
    );
  }
}

/// Router waehlen und beantragen. Ergebnis true, wenn der Antrag gestellt ist.
class V6Dialog extends StatefulWidget {
  const V6Dialog({super.key, required this.api, required this.daten});
  final IspApi api;
  final V6Daten daten;

  @override
  State<V6Dialog> createState() => _V6DialogState();
}

class _V6DialogState extends State<V6Dialog> {
  late final List<V6Geraet> _wahl = [for (final g in widget.daten.geraete) if (!widget.daten.vergeben(g)) g];
  late V6Geraet? _geraet = _wahl.firstOrNull;
  bool _arbeitet = false;
  String? _fehler;

  Future<void> _senden() async {
    final g = _geraet;
    if (g == null) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await widget.api.v6Beantragen(g);
      if (mounted) Navigator.pop(context, true);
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
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('IPv6-Netze beantragen'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Der Router bekommt 16 Netze (ein /60) aus dem Bereich Ihres Hauses, fest für ihn. '
              'Wählen Sie den Router, den Sie beim Anschluss eingetragen haben.'),
          const SizedBox(height: 12),
          DropdownButtonFormField<V6Geraet>(
            initialValue: _geraet,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Router', border: OutlineInputBorder()),
            items: [
              for (final g in _wahl)
                DropdownMenuItem(value: g, child: Text('${g.bezeichnung ?? g.ip} – ${g.ip} (${g.anschlussName})', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: _arbeitet ? null : (v) => setState(() => _geraet = v),
          ),
          const SizedBox(height: 8),
          Text('Der Router muss sein WAN per IPv6 (SLAAC) im Hausnetz beziehen, mit fester Adresse (EUI-64, keine Privacy-Adresse).', style: t.bodySmall),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(onPressed: _arbeitet || _geraet == null ? null : _senden, child: const Text('Beantragen')),
      ],
    );
  }
}
