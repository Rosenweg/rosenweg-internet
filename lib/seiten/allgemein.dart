// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_allgemein.dart';
import 'anschluss.dart' show zeigeEinrichtungsAngaben;
import '../texte.dart';

/// Abschnitt «Gerät an einem allgemeinen Anschluss» am Ende der Übersicht (Thema Anschluss).
/// Laedt selbst. Kennt der Server die Funktion noch nicht (oder gibt es weder Anschluss noch
/// Eintrag), bleibt der Abschnitt weg. [anschluesse] liefert die freien Adressen der Wohnung;
/// [geaendert] laedt die Übersicht neu (eine zurueckgegebene Adresse wird dort wieder frei).
class AllgemeinTeil extends StatefulWidget {
  const AllgemeinTeil({super.key, required this.api, required this.anschluesse, required this.geaendert});
  final IspApi api;
  final List<Anschluss> anschluesse;
  final Future<void> Function() geaendert;

  @override
  State<AllgemeinTeil> createState() => _AllgemeinTeilState();
}

class _AllgemeinTeilState extends State<AllgemeinTeil> {
  AllgDaten? _daten;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    try {
      final d = await widget.api.allgemein();
      if (mounted) setState(() => _daten = d);
    } catch (_) {
      // Server ohne diese Funktion oder nicht erreichbar: Abschnitt weglassen, der Rest der Übersicht bleibt.
      if (mounted) setState(() => _daten = null);
    }
  }

  Future<void> _neu() async {
    final d = _daten;
    if (d == null) return;
    final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AllgemeinAntragSeite(api: widget.api, daten: d, anschluesse: widget.anschluesse)));
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Ihr Antrag ist bei der Technik. Erst wenn sie ihn bewilligt, ist das Gerät eingetragen.');
  }

  Future<void> _entfernen(AllgAntrag a) async {
    final (titel, text, ja) = switch (a.status) {
      'aktiv' => ('Gerät entfernen?', 'Die Adresse ${a.ip} von „${a.bezeichnung}“ wird wieder frei.', Tun.geraetEntfernen),
      'beantragt' => ('Antrag zurückziehen?', 'Der Antrag für „${a.bezeichnung}“ wird gelöscht.', 'Zurückziehen'),
      _ => ('Eintrag löschen?', '„${a.bezeichnung}“ verschwindet aus der Liste.', Tun.loeschen),
    };
    final ok = await frage(context, titel, text, ja: ja, gefaehrlich: true);
    if (!ok || !mounted) return;
    try {
      await widget.api.allgEntfernen(a.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
    if (a.status == 'aktiv') await widget.geaendert();
  }

  @override
  Widget build(BuildContext context) {
    final d = _daten;
    if (d == null || d.leer) return const SizedBox.shrink();
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: 'Gerät an einem allgemeinen Anschluss',
      symbol: Icons.settings_ethernet,
      erklaerung: 'Steht ein eigenes Gerät an einer Netzwerkdose, die nicht zu Ihrer Wohnung gehört '
          '(zum Beispiel ein Access Point im Keller)? Melden Sie es hier an. Es bekommt eine feste Adresse aus dem '
          'Bereich Ihrer Wohnung, sobald die Technik den Antrag bewilligt hat.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (d.antraege.isEmpty) Text('Kein Gerät eingetragen.', style: TextStyle(color: f.onSurfaceVariant)),
        for (final a in d.antraege) _AllgKarte(antrag: a, entfernen: () => _entfernen(a)),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: d.anschluesse.isEmpty ? null : _neu, icon: const Icon(Icons.add), label: const Text('Gerät dort eintragen')),
      ]),
    );
  }
}

class _AllgKarte extends StatelessWidget {
  const _AllgKarte({required this.antrag, required this.entfernen});
  final AllgAntrag antrag;
  final VoidCallback entfernen;

  @override
  Widget build(BuildContext context) {
    final a = antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final farbe = switch (a.status) { 'aktiv' => Colors.green.shade700, 'abgelehnt' => f.error, 'entzogen' => f.onSurfaceVariant, _ => f.tertiary };
    final knopf = switch (a.status) { 'aktiv' => Tun.geraetEntfernen, 'beantragt' => Tun.zurueckziehen, _ => Tun.loeschen };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.bezeichnung, style: t.titleSmall),
        Text(a.statusText, style: TextStyle(color: farbe, fontWeight: FontWeight.w600)),
        Text(a.wo, style: t.bodySmall),
        Row(children: [
          Expanded(child: Text('${a.ip} · ${a.mac}', style: t.bodySmall?.copyWith(fontFamily: 'monospace'))),
          if (a.angaben != null)
            IconButton(
              tooltip: 'Angaben für eine feste Einrichtung',
              onPressed: () => zeigeEinrichtungsAngaben(context, a.ip, a.angaben),
              icon: const Icon(Icons.info_outline),
            ),
        ]),
        if (a.grund != null) Text('Grund: ${a.grund}', style: TextStyle(color: a.status == 'abgelehnt' ? f.error : f.onSurfaceVariant)),
        TextButton.icon(onPressed: entfernen, icon: const Icon(Icons.delete_outline), label: Text(knopf)),
      ]),
    );
  }
}

/// Gerät eintragen. Ergebnis true, wenn der Antrag gestellt ist.
class AllgemeinAntragSeite extends StatefulWidget {
  const AllgemeinAntragSeite({super.key, required this.api, required this.daten, required this.anschluesse});
  final IspApi api;
  final AllgDaten daten;
  final List<Anschluss> anschluesse;

  @override
  State<AllgemeinAntragSeite> createState() => _AllgemeinAntragSeiteState();
}

class _AllgemeinAntragSeiteState extends State<AllgemeinAntragSeite> {
  final _name = TextEditingController();
  final _mac = TextEditingController();
  final _ort = TextEditingController();
  late int _anschluss = widget.daten.anschluesse.first.id;

  /// 0 = «steht nicht in der Liste» (dann Freitext).
  late int _port = widget.daten.ports.firstOrNull?.id ?? 0;
  String? _ip;
  bool _arbeitet = false;
  bool _geprueft = false;
  String? _fehler;

  @override
  void initState() {
    super.initState();
    _ip = _frei.firstOrNull;
  }

  @override
  void dispose() {
    _name.dispose();
    _mac.dispose();
    _ort.dispose();
    super.dispose();
  }

  List<String> get _frei => widget.daten.freieAdressen(widget.anschluesse.where((a) => a.id == _anschluss).firstOrNull);

  Future<void> _senden() async {
    setState(() => _geprueft = true);
    final ip = _ip;
    if (allgNameFehler(_name.text) != null || allgMacFehler(_mac.text) != null || ip == null || (_port == 0 && allgOrtFehler(_ort.text) != null)) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await widget.api.allgBeantragen(anschluss: _anschluss, port: _port == 0 ? null : _port, ort: _ort.text, name: _name.text, mac: _mac.text, ip: ip);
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
    final d = widget.daten;
    final frei = _frei;
    const rahmen = OutlineInputBorder();
    const abstand = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: const Text('Gerät eintragen')),
      body: RosenwegInhalt(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Erklaerung('Die Technik prüft den Antrag. Erst wenn sie ihn bewilligt, bekommt das Gerät seine feste Adresse.'),
          abstand,
          if (d.anschluesse.length > 1) ...[
            DropdownButtonFormField<int>(
              initialValue: _anschluss,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Zu welcher Wohnung gehört das Gerät?', border: rahmen),
              items: [for (final a in d.anschluesse) DropdownMenuItem(value: a.id, child: Text(a.name, overflow: TextOverflow.ellipsis))],
              onChanged: _arbeitet
                  ? null
                  : (v) => setState(() {
                        _anschluss = v ?? _anschluss;
                        _ip = _frei.firstOrNull;
                      }),
            ),
            abstand,
          ],
          DropdownButtonFormField<int>(
            initialValue: _port,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Wo steht es?', border: rahmen),
            items: [
              for (final p in d.ports) DropdownMenuItem(value: p.id, child: Text(p.titel, overflow: TextOverflow.ellipsis)),
              const DropdownMenuItem(value: 0, child: Text('Die Dose steht nicht in der Liste …')),
            ],
            onChanged: _arbeitet ? null : (v) => setState(() => _port = v ?? 0),
          ),
          if (_port == 0) ...[
            abstand,
            TextField(
              controller: _ort,
              enabled: !_arbeitet,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: 'Ort der Dose',
                hintText: 'z. B. Veloraum Haus 11, links',
                helperText: 'Die Technik nimmt die Dose dann in die Liste auf.',
                errorText: _geprueft ? allgOrtFehler(_ort.text) : null,
                border: rahmen,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          abstand,
          TextField(
            controller: _name,
            enabled: !_arbeitet,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: 'Name des Geräts',
              hintText: 'z. B. Access Point Keller',
              errorText: _geprueft ? allgNameFehler(_name.text) : null,
              border: rahmen,
            ),
            onChanged: (_) => setState(() {}),
          ),
          abstand,
          TextField(
            controller: _mac,
            enabled: !_arbeitet,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'MAC-Adresse des Geräts',
              hintText: 'aa:bb:cc:dd:ee:ff',
              helperText: 'Die Kennung des Netzwerkanschlusses; steht meist auf einem Kleber am Gerät.',
              errorText: _geprueft ? allgMacFehler(_mac.text) : null,
              border: rahmen,
            ),
            onChanged: (_) => setState(() {}),
          ),
          abstand,
          if (frei.isEmpty)
            Text('Für diese Wohnung ist keine Adresse mehr frei. Entfernen Sie zuerst im Reiter «Anschluss» ein anderes Gerät.', style: TextStyle(color: f.error))
          else
            DropdownButtonFormField<String>(
              key: ValueKey(_anschluss),
              initialValue: _ip,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Adresse aus dem Bereich Ihrer Wohnung',
                helperText: 'Die Technik kann beim Bewilligen eine andere wählen.',
                border: rahmen,
              ),
              items: [for (final ip in frei) DropdownMenuItem(value: ip, child: Text(ip))],
              onChanged: _arbeitet ? null : (v) => setState(() => _ip = v),
            ),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _arbeitet || frei.isEmpty ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Beantragen')),
          ),
          const SizedBox(height: 8),
          Text('Je Anschluss höchstens ${d.hoechstens} Geräte an allgemeinen Anschlüssen.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
