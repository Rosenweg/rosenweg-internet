// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_erschliessung.dart';
import '../texte.dart';

/// Abschnitt «Anschluss beantragen (Erschliessung)» in der Übersicht, beim Anschluss
/// (Thema Anschluss, kein Netzwerk-Antrag). Laedt selbst. Kennt der Server die Funktion noch
/// nicht, oder gibt es weder ein Objekt ohne Anschluss noch einen eigenen Antrag, bleibt der
/// Abschnitt weg. Den Anschluss legt weiterhin nur die Technik an.
class ErschliessungTeil extends StatefulWidget {
  const ErschliessungTeil({super.key, required this.api});
  final IspApi api;

  @override
  State<ErschliessungTeil> createState() => _ErschliessungTeilState();
}

class _ErschliessungTeilState extends State<ErschliessungTeil> {
  ErschlDaten? _daten;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    try {
      final d = await widget.api.erschliessung();
      if (mounted) setState(() => _daten = d);
    } catch (_) {
      // Server ohne diese Funktion oder nicht erreichbar: Abschnitt weglassen, der Rest der Übersicht bleibt.
      if (mounted) setState(() => _daten = null);
    }
  }

  Future<void> _neu() async {
    final d = _daten;
    if (d == null) return;
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ErschliessungAntragSeite(api: widget.api, daten: d)));
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Dein Antrag ist bei der Technik.');
  }

  Future<void> _entfernen(ErschlAntrag a) async {
    final ok = a.offen
        ? await frage(context, 'Antrag zurückziehen?', 'Der Antrag für „${a.objekt}“ wird zurückgezogen.', ja: 'Zurückziehen', gefaehrlich: true)
        : await frage(context, 'Eintrag löschen?', 'Der Antrag für „${a.objekt}“ verschwindet aus der Liste.', ja: Tun.loeschen, gefaehrlich: true);
    if (!ok || !mounted) return;
    try {
      await widget.api.erschlEntfernen(a.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
  }

  @override
  Widget build(BuildContext context) {
    final d = _daten;
    if (d == null || d.leer) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Abschnitt(
        titel: 'Anschluss beantragen (Erschliessung)',
        symbol: Icons.cable_outlined,
        erklaerung: 'Hat deine Wohnung oder dein Raum noch keinen Anschluss? Dann kannst du ihn hier beantragen (Erschliessung). '
            'Die Technik legt den Anschluss an.',
        kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final a in d.antraege) _ErschlKarte(antrag: a, entfernen: () => _entfernen(a)),
          if (d.beantragbar) FilledButton.icon(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('Erschliessung beantragen')),
        ]),
      ),
    );
  }
}

class _ErschlKarte extends StatelessWidget {
  const _ErschlKarte({required this.antrag, required this.entfernen});
  final ErschlAntrag antrag;
  final VoidCallback entfernen;

  @override
  Widget build(BuildContext context) {
    final a = antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final farbe = switch (a.status) { 'erledigt' => Colors.green.shade700, 'abgelehnt' => f.error, 'zurueckgezogen' => f.onSurfaceVariant, _ => f.tertiary };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.objekt, style: t.titleSmall),
        Text(a.statusText, style: TextStyle(color: farbe, fontWeight: FontWeight.w600)),
        Text('Gewünscht: ${a.artText}', style: t.bodySmall),
        if (a.bemerkung != null) Text(a.bemerkung!, style: t.bodySmall),
        if (a.grund != null) Text('Grund: ${a.grund}', style: TextStyle(color: f.error)),
        TextButton.icon(onPressed: entfernen, icon: const Icon(Icons.delete_outline), label: Text(a.offen ? Tun.zurueckziehen : Tun.loeschen)),
      ]),
    );
  }
}

/// Erschliessung beantragen. Ergebnis true, wenn der Antrag gestellt ist.
class ErschliessungAntragSeite extends StatefulWidget {
  const ErschliessungAntragSeite({super.key, required this.api, required this.daten});
  final IspApi api;
  final ErschlDaten daten;

  @override
  State<ErschliessungAntragSeite> createState() => _ErschliessungAntragSeiteState();
}

class _ErschliessungAntragSeiteState extends State<ErschliessungAntragSeite> {
  final _bemerkung = TextEditingController();
  late int _objekt = widget.daten.objekte.first.id;
  String? _art;
  bool _gelesen = false;
  bool _arbeitet = false;
  bool _geprueft = false;
  String? _fehler;

  @override
  void dispose() {
    _bemerkung.dispose();
    super.dispose();
  }

  Future<void> _senden() async {
    setState(() => _geprueft = true);
    final art = _art;
    if (art == null || !_gelesen || erschlBemerkungFehler(_bemerkung.text) != null) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await widget.api.erschlBeantragen(objekt: _objekt, art: art, bemerkung: _bemerkung.text, kostenGelesen: _gelesen);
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
    final d = widget.daten;
    const rahmen = OutlineInputBorder();
    const abstand = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: const Text('Erschliessung beantragen')),
      body: RosenwegInhalt(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<int>(
            initialValue: _objekt,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Wohnung oder Raum', border: rahmen),
            items: [for (final o in d.objekte) DropdownMenuItem(value: o.id, child: Text(o.bezeichnung, overflow: TextOverflow.ellipsis))],
            onChanged: _arbeitet ? null : (v) => setState(() => _objekt = v ?? _objekt),
          ),
          abstand,
          DropdownButtonFormField<String>(
            initialValue: _art,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Gewünschte Art des Anschlusses',
              errorText: _geprueft && _art == null ? 'Gewünschte Art des Anschlusses wählen' : null,
              border: rahmen,
            ),
            items: [for (final a in d.arten) DropdownMenuItem(value: a.wert, child: Text(a.text))],
            onChanged: _arbeitet ? null : (v) => setState(() => _art = v),
          ),
          abstand,
          TextField(
            controller: _bemerkung,
            enabled: !_arbeitet,
            maxLength: 1000,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: 'Bemerkung (freiwillig)',
              hintText: 'z. B. wo die Dose hin soll',
              errorText: _geprueft ? erschlBemerkungFehler(_bemerkung.text) : null,
              border: rahmen,
            ),
            onChanged: (_) => setState(() {}),
          ),
          abstand,
          Hinweis(d.kostenHinweis ?? '', art: HinweisArt.warnung),
          CheckboxListTile(
            value: _gelesen,
            onChanged: _arbeitet ? null : (v) => setState(() => _gelesen = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Ich habe den Hinweis zu den Kosten gelesen.'),
            subtitle: _geprueft && !_gelesen ? Text('Bitte den Hinweis zu den Kosten bestätigen', style: TextStyle(color: f.error)) : null,
          ),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Beantragen')),
          ),
        ]),
      ),
    );
  }
}
