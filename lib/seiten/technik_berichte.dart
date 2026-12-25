// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_berichte.dart';
import '../daten_technik_ports.dart' show tkFehlerText, tkZeit;
import '../dienste.dart';
import '../texte.dart';
import 'technik_senden.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Fehler einer Liste als ruhiger Hinweis in der Seite – für Reiter, die der Server nur der Gruppe Technik gibt.
class TkNurTechnikFehler extends StatelessWidget {
  const TkNurTechnikFehler({super.key, required this.fehler, required this.nochmals});
  final Object fehler;
  final VoidCallback nochmals;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Hinweis(fehler is KeineBerechtigung ? 'Keine Berechtigung: Dieser Bereich ist nur für die Technik.' : 'Das liess sich nicht laden (${tkFehlerText(fehler)}).', art: HinweisArt.fehler),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: nochmals, icon: const Icon(Icons.refresh), label: const Text('Nochmals versuchen')),
      ]);
}

/// Reiter «Problemmeldungen» der Technik: Berichte aus «Problem melden» der Apps. Die Liste zeigt nur
/// die Kurzform; Bericht und Log kommen erst auf Tipp, stehen hinter dem Schirmschutz und werden nicht aufbewahrt.
class TkProblemSeite extends StatefulWidget {
  const TkProblemSeite({super.key, required this.api, required this.dienste, this.offen});
  final IspApi api;
  final Dienste dienste;

  /// Zahl der offenen Meldungen ueber alle Apps (Zaehler am Reiter).
  final ValueChanged<int>? offen;

  @override
  State<TkProblemSeite> createState() => _TkProblemSeiteState();
}

class _TkProblemSeiteState extends State<TkProblemSeite> {
  List<TkProblem>? _liste;
  List<TkProblemPaket> _pakete = const [];
  int _offen = 0;
  String _status = 'offen';
  String _paket = '';
  Object? _fehler;

  /// Aufgeklappte Berichte: null = laedt noch. Nur solange die Seite steht.
  final _berichte = <int, TkProblemBericht?>{};
  final _berichtFehler = <int, String>{};

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await widget.api.tkProblemmeldungen(status: _status, paket: _paket);
      if (!mounted) return;
      setState(() {
        _liste = r.meldungen;
        _pakete = r.pakete;
        _offen = r.offen;
        // die gewaehlte App bleibt waehlbar, auch wenn sie keine Meldungen mehr hat
        final da = {for (final m in r.meldungen) m.id};
        _berichte.removeWhere((id, _) => !da.contains(id));
        _berichtFehler.removeWhere((id, _) => !da.contains(id));
      });
      widget.offen?.call(r.offen);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _bericht(TkProblem m) async {
    if (_berichte.containsKey(m.id) || _berichtFehler.containsKey(m.id)) {
      setState(() {
        _berichte.remove(m.id);
        _berichtFehler.remove(m.id);
      });
      return;
    }
    setState(() => _berichte[m.id] = null);
    try {
      final b = await widget.api.tkProblemBericht(m.id);
      if (mounted && _berichte.containsKey(m.id)) setState(() => _berichte[m.id] = b);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _berichte.remove(m.id);
        _berichtFehler[m.id] = 'Der Bericht liess sich nicht lesen (${tkFehlerText(e)}).';
      });
    }
  }

  Future<void> _erledigt(TkProblem m) async {
    try {
      await tkSenden(context, () => widget.api.tkProblemErledigt(m.id, m.offen));
    } on BestaetigungPerEmail catch (e) {
      if (mounted) await zeigeEmailBestaetigung(context, e);
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e, was: 'Das liess sich nicht speichern');
    }
    if (mounted) await _laden();
  }

  Widget _berichtAnsicht(BuildContext context, TkProblem m, TkProblemBericht b) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Widget kasten(String text, {bool dunkel = false}) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(maxHeight: 320),
          color: dunkel ? const Color(0xFF0F172A) : f.surfaceContainerHighest,
          child: SingleChildScrollView(child: SelectableText(text, style: _fest.merge(t.bodySmall).copyWith(color: dunkel ? const Color(0xFFF1F5F9) : null))),
        );
    return Geheim(
      schutz: widget.dienste.schutz,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 6),
        Text(['IP ${b.ip ?? '—'}', if (b.personEmail != null) b.personEmail!, if (b.erledigtVon != null) 'erledigt von ${b.erledigtVon}'].join(' · '), style: t.bodySmall),
        kasten(const JsonEncoder.withIndent('  ').convert(b.kopf)),
        if (b.beschreibung != null) ...[
          const SizedBox(height: 6),
          Text('Beschreibung:', style: t.bodySmall),
          kasten(b.beschreibung!),
        ],
        const SizedBox(height: 6),
        Text(b.log == null ? 'Log: keines' : 'Log (${b.log!.length} Zeichen)', style: t.bodySmall),
        if (b.log != null) kasten(b.log!, dunkel: true),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final liste = _liste;
    if (_fehler == null && liste == null) return const LadeAnzeige();
    final pakete = [..._pakete];
    if (_paket.isNotEmpty && !pakete.any((p) => p.paket == _paket)) pakete.add((paket: _paket, anzahl: 0, offen: 0));
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Berichte aus «Problem melden» der Apps (auch ohne Anmeldung). Nur für Technik, nach 90 Tagen gelöscht. · $_offen offen', style: t.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 320,
            child: DropdownButtonFormField<String>(
              key: ValueKey('pm-paket-${pakete.map((p) => '${p.paket}:${p.offen}:${p.anzahl}').join(',')}'),
              initialValue: _paket,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'App', border: _rahmen, isDense: true),
              items: [
                const DropdownMenuItem(value: '', child: Text('alle Apps')),
                for (final p in pakete) DropdownMenuItem(value: p.paket, child: Text('${p.paket} (${p.offen} offen / ${p.anzahl})', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) {
                setState(() => _paket = v ?? '');
                _laden();
              },
            ),
          ),
          SizedBox(
            width: 160,
            child: DropdownButtonFormField<String>(
              key: const ValueKey('pm-status'),
              initialValue: _status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Status', border: _rahmen, isDense: true),
              items: [for (final e in tkProblemStatus.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) {
                setState(() => _status = v ?? _status);
                _laden();
              },
            ),
          ),
          OutlinedButton.icon(onPressed: _laden, icon: const Icon(Icons.refresh), label: const Text('Aktualisieren')),
        ]),
        const SizedBox(height: 12),
        if (_fehler != null)
          TkNurTechnikFehler(fehler: _fehler!, nochmals: _laden)
        else if (liste!.isEmpty)
          Text('Keine Meldungen.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic))
        else
          for (final m in liste)
            Card(
              key: ValueKey('problem-${m.id}'),
              color: m.offen ? f.tertiaryContainer.withValues(alpha: 0.35) : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('#${m.id}', style: _fest.merge(t.bodySmall)),
                    Text(m.paket, style: t.titleSmall),
                    StatusSchild(m.person, art: m.personEmail != null ? StatusArt.gut : StatusArt.grau),
                    if (!m.offen) StatusSchild('erledigt ${tkZeit(m.erledigt)}', art: StatusArt.gut),
                  ]),
                  Text('${m.version ?? '?'} · ${m.plattform ?? ''} · ${m.geraet ?? ''}', style: grau),
                  Text(tkZeit(m.erstellt), style: grau),
                  if (m.beschreibung != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(m.beschreibung!)),
                  if (_berichte.containsKey(m.id) && _berichte[m.id] == null) const Padding(padding: EdgeInsets.only(top: 6), child: Text('lade…')),
                  if (_berichte[m.id] != null) _berichtAnsicht(context, m, _berichte[m.id]!),
                  if (_berichtFehler[m.id] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_berichtFehler[m.id]!, style: TextStyle(color: f.error))),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                      TextButton(onPressed: () => _bericht(m), child: Text(_berichte.containsKey(m.id) || _berichtFehler.containsKey(m.id) ? 'Bericht schliessen' : 'Bericht und Log')),
                      TextButton(onPressed: () => _erledigt(m), child: Text(m.offen ? 'erledigt' : 'wieder offen')),
                    ]),
                  ),
                ]),
              ),
            ),
      ]),
    );
  }
}

/// Reiter «Zugriffsprotokoll» der Technik: wer auf den Fileservern und in Nextcloud Dateien angelegt,
/// geaendert, umbenannt oder geloescht hat, samt Zeitleiste je Person. Der Server haelt jede Suche fest:
/// geladen wird beim Oeffnen des Reiters, danach nur auf «Suchen», «Weitere laden» oder Tipp auf eine Person.
class TkZugriffeSeite extends StatefulWidget {
  const TkZugriffeSeite({super.key, required this.api, required this.dienste, this.heute});
  final IspApi api;
  final Dienste dienste;

  /// Tests: fester Tag statt der Uhr.
  final DateTime? heute;

  @override
  State<TkZugriffeSeite> createState() => _TkZugriffeSeiteState();
}

class _TkZugriffeSeiteState extends State<TkZugriffeSeite> {
  final _von = TextEditingController();
  final _bis = TextEditingController();
  final _person = TextEditingController();
  final _pfad = TextEditingController();
  final _server = TextEditingController();
  String _quelle = '';
  String _aktion = '';

  /// Filter der letzten Suche (gilt fuer «Weitere laden» und die Zeitleiste).
  TkZugriffFilter _filter = const TkZugriffFilter();
  final _zeilen = <TkZugriff>[];
  String? _weiter;
  String? _info;
  String? _eingabe;
  Object? _fehler;
  bool _laedt = false;
  int _lauf = 0;

  bool _zlOffen = false;
  bool _zlLaedt = false;
  TkZeitleiste? _zl;
  Object? _zlFehler;

  DateTime get _heute => widget.heute ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _leeren();
  }

  @override
  void dispose() {
    for (final c in [_von, _bis, _person, _pfad, _server]) {
      c.dispose();
    }
    super.dispose();
  }

  void _leeren() {
    final h = _heute;
    _bis.text = tkTagEingabe(h);
    _von.text = tkTagEingabe(DateTime(h.year, h.month, h.day - 7));
    _person.clear();
    _pfad.clear();
    _server.clear();
    _quelle = '';
    _aktion = '';
    _suchen();
  }

  Future<void> _suchen() async {
    final von = tkTagLesen(_von.text);
    final bis = tkTagLesen(_bis.text);
    if ((_von.text.trim().isNotEmpty && von == null) || (_bis.text.trim().isNotEmpty && bis == null)) {
      setState(() => _eingabe = 'Von und Bis als TT.MM.JJJJ angeben (oder leer lassen).');
      return;
    }
    _filter = TkZugriffFilter(von: von, bis: bis, quelle: _quelle, aktion: _aktion, person: _person.text, pfad: _pfad.text, server: _server.text);
    _zeilen.clear();
    _weiter = null;
    _eingabe = null;
    await _laden();
  }

  Future<void> _laden() async {
    final lauf = ++_lauf;
    setState(() {
      _laedt = true;
      _fehler = null;
    });
    try {
      final r = await widget.api.tkZugriffe(_filter, weiter: _weiter);
      if (!mounted || lauf != _lauf) return;
      setState(() {
        _zeilen.addAll(r.eintraege);
        _weiter = r.weiter;
        _info = '${_zeilen.length} Einträge${r.weiter != null ? ' (weitere vorhanden)' : ''} · ${tkZeitGenau(r.von)} bis ${tkZeitGenau(r.bis)} · Aufbewahrung ${r.tage} Tage';
        _laedt = false;
      });
    } catch (e) {
      if (!mounted || lauf != _lauf) return;
      setState(() {
        _fehler = e;
        _laedt = false;
      });
    }
  }

  Future<void> _zeitleiste({String? userId, String? person}) async {
    setState(() {
      _zlOffen = true;
      _zlLaedt = true;
      _zl = null;
      _zlFehler = null;
    });
    try {
      final z = await widget.api.tkZeitleiste(userId: userId, person: person, von: _filter.vonIso, bis: _filter.bisIso);
      if (mounted) setState(() => _zl = z);
    } catch (e) {
      if (mounted) setState(() => _zlFehler = e);
    }
    if (mounted) setState(() => _zlLaedt = false);
  }

  Future<void> _tagWaehlen(TextEditingController c) async {
    final h = _heute;
    final start = tkTagLesen(c.text) ?? h;
    final erster = DateTime(h.year, h.month, h.day - 90);
    final tag = await showDatePicker(context: context, initialDate: start.isBefore(erster) || start.isAfter(h) ? h : start, firstDate: erster, lastDate: h);
    if (tag != null && mounted) setState(() => c.text = tkTagEingabe(tag));
  }

  StatusArt _art(String aktion) => switch (aktion) {
        'geloescht' || 'ordner_geloescht' || 'anmeldung_fehlgeschlagen' => StatusArt.schlecht,
        'umbenannt' => StatusArt.warn,
        'angelegt' || 'ordner_angelegt' => StatusArt.gut,
        _ => StatusArt.grau,
      };

  Widget _tag(String key, TextEditingController c, String label) => SizedBox(
        width: 190,
        child: TextField(
          key: ValueKey(key),
          controller: c,
          autocorrect: false,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(labelText: label, hintText: 'TT.MM.JJJJ', border: _rahmen, isDense: true, suffixIcon: IconButton(tooltip: '$label wählen', onPressed: () => _tagWaehlen(c), icon: const Icon(Icons.event))),
        ),
      );

  Widget _text(String key, TextEditingController c, String label, String hinweis, int max) => SizedBox(
        width: 220,
        child: TextField(
          key: ValueKey(key),
          controller: c,
          autocorrect: false,
          maxLength: max,
          onSubmitted: (_) => _suchen(),
          decoration: InputDecoration(labelText: label, hintText: hinweis, border: _rahmen, isDense: true, counterText: ''),
        ),
      );

  Widget _zeitleisteAnsicht(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final z = _zl;
    final schliessen = TextButton(onPressed: () => setState(() => _zlOffen = false), child: const Text(Tun.schliessen));
    return Card(
      key: const ValueKey('zg-zeitleiste'),
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_zlLaedt)
            const Text('Lade Zeitleiste…')
          else if (_zlFehler != null) ...[
            Hinweis(_zlFehler is KeineBerechtigung ? 'Keine Berechtigung: Dieser Bereich ist nur für die Technik.' : 'Die Zeitleiste liess sich nicht laden (${tkFehlerText(_zlFehler!)}).', art: HinweisArt.fehler),
            schliessen,
          ] else if (z != null && z.mehrdeutig) ...[
            const Text('Mehrere Personen passen, bitte wählen:'),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final p in z.personen) ActionChip(key: ValueKey('zg-wahl-${p.id}'), label: Text(p.zusatz.isEmpty ? p.name : '${p.name} · ${p.zusatz}'), onPressed: () => _zeitleiste(userId: p.id)),
            ]),
            schliessen,
          ] else if (z != null) ...[
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Zeitleiste: ${z.name}', style: t.titleSmall),
                  if (z.zusatz.isNotEmpty) Text(z.zusatz, style: grau),
                ]),
              ),
              schliessen,
            ]),
            Text(
                [
                  '${tkZeitGenau(z.von)} bis ${tkZeitGenau(z.bis)}',
                  if (z.anzahl.isNotEmpty) z.anzahl.entries.map((e) => '${e.key}: ${e.value}').join(' · '),
                  if (z.gekuerzt) 'gekürzt auf die neusten 500',
                ].join(' · '),
                style: grau),
            if (z.hinweise.isNotEmpty) Text(z.hinweise.join(', '), style: t.bodySmall?.copyWith(color: f.tertiary)),
            const SizedBox(height: 6),
            if (z.eintraege.isEmpty)
              Text('Keine Einträge in diesem Zeitraum. Einträge werden 90 Tage aufbewahrt.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic))
            else
              for (final (i, e) in z.eintraege.indexed)
                Container(
                  key: ValueKey('zg-zl-$i'),
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: f.outlineVariant, width: 2))),
                  padding: const EdgeInsets.only(left: 10, top: 3, bottom: 3),
                  child: Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(tkZeitGenau(e.zeit), style: grau),
                    Text(tkZugriffQuelle(e.quelle), style: _fest.merge(t.bodySmall)),
                    StatusSchild(tkZugriffAktion(e.aktion), art: _art(e.aktion)),
                    if (e.ziel.isNotEmpty) Text(e.ziel, style: _fest.merge(t.bodySmall)),
                    if (e.detail != null) Text('· ${e.detail}', style: grau),
                  ]),
                ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Geheim(
      schutz: widget.dienste.schutz,
      kind: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
            'Wer hat auf den Fileservern und in Nextcloud Dateien angelegt, geändert, umbenannt oder gelöscht (Samba: nur Änderungen, kein Lesen). '
            'Jede Suche hier wird selbst festgehalten. Einträge werden 90 Tage aufbewahrt.',
            style: t.bodySmall),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _tag('zg-von', _von, 'Von'),
          _tag('zg-bis', _bis, 'Bis'),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<String>(
              key: ValueKey('zg-quelle-$_quelle'),
              initialValue: _quelle,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Quelle', border: _rahmen, isDense: true),
              items: [const DropdownMenuItem(value: '', child: Text('alle')), for (final e in tkZugriffQuellenWahl.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _quelle = v ?? ''),
            ),
          ),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<String>(
              key: ValueKey('zg-aktion-$_aktion'),
              initialValue: _aktion,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Aktion', border: _rahmen, isDense: true),
              items: [const DropdownMenuItem(value: '', child: Text('alle')), for (final e in tkZugriffAktionenWahl.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _aktion = v ?? ''),
            ),
          ),
          _text('zg-person', _person, 'Person', 'Name, Konto, E-Mail', 128),
          _text('zg-pfad', _pfad, 'Pfad (Teilwort)', 'z. B. Protokoll', 200),
          _text('zg-server', _server, 'Server', 'z. B. fs-106', 64),
          FilledButton(onPressed: _suchen, child: const Text('Suchen')),
          OutlinedButton(onPressed: _leeren, child: const Text('Leeren')),
        ]),
        if (_eingabe != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_eingabe!, style: TextStyle(color: f.error))),
        const SizedBox(height: 8),
        if (_info != null && _fehler == null) Text(_info!, style: grau),
        const SizedBox(height: 4),
        if (_fehler != null)
          TkNurTechnikFehler(fehler: _fehler!, nochmals: _laden)
        else if (_zeilen.isEmpty && _laedt)
          const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Lade…')))
        else if (_zeilen.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Keine Einträge für diese Filter. Einträge werden 90 Tage aufbewahrt.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
          )
        else
          for (final (i, z) in _zeilen.indexed)
            Container(
              key: ValueKey('zugriff-$i'),
              color: z.fehler ? f.errorContainer.withValues(alpha: 0.4) : null,
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              foregroundDecoration: BoxDecoration(border: Border(top: BorderSide(color: f.outlineVariant))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(tkZeitGenau(z.zeit), style: grau),
                  Text(tkZugriffQuelle(z.quelle), style: t.bodySmall),
                  Text(z.server, style: _fest.merge(t.bodySmall)),
                  if (z.zeitleisteMoeglich)
                    Tooltip(
                      message: [z.konto, z.personEmail].whereType<String>().join(' · '),
                      child: InkWell(
                        onTap: () => z.userId != null ? _zeitleiste(userId: z.userId) : _zeitleiste(person: z.konto),
                        child: Text(z.person, style: t.bodySmall?.copyWith(color: f.primary, decoration: TextDecoration.underline)),
                      ),
                    )
                  else
                    Text(z.person, style: t.bodySmall),
                  StatusSchild(tkZugriffAktion(z.aktion), art: _art(z.aktion)),
                  if (z.fehler) Text('fehlgeschlagen', style: t.bodySmall?.copyWith(color: f.error)),
                  if (z.anzahl > 1) Text('×${z.anzahl}', style: grau),
                ]),
                if (z.freigabe != null || z.ziel.isNotEmpty) Text([if (z.freigabe != null) z.freigabe!, if (z.ziel.isNotEmpty) z.ziel].join(' · '), style: _fest.merge(t.bodySmall)),
              ]),
            ),
        if (_weiter != null && _fehler == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(child: OutlinedButton(onPressed: _laedt ? null : _laden, child: const Text('Weitere laden'))),
          ),
        if (_zlOffen) _zeitleisteAnsicht(context),
      ]),
    );
  }
}
