// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_meldungen.dart';
import '../daten_technik_ports.dart' show tkZeit;
import '../texte.dart';
import 'technik_senden.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Reiter «Wartungen» der Technik: geplante Wartungen ankuendigen, Stoerungen melden. Speichern und
/// «senden» verschicken E-Mail bzw. WhatsApp an Bewohner – darum fragt hier alles nach und sagt, wer es bekommt.
class TkWartungSeite extends StatefulWidget {
  const TkWartungSeite({super.key, required this.api, required this.fehlerAnzeige, this.laufend});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  /// Zahl der laufenden Wartungen (Zaehler am Reiter).
  final ValueChanged<int>? laufend;

  @override
  State<TkWartungSeite> createState() => _TkWartungSeiteState();
}

class _TkWartungSeiteState extends State<TkWartungSeite> {
  List<TkWartung>? _liste;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final l = await widget.api.tkWartungen();
      if (!mounted) return;
      setState(() => _liste = l);
      widget.laufend?.call(l.where((m) => m.status == 'active').length);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<T?> _aktion<T extends Object>({required String titel, required String zusammenfassung, required List<String> folgen, required Future<T> Function() aktion, required String ja, bool gefaehrlich = true}) async {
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

  /// [vorlage]: Vorbelegung fuer «Spontan-Störung» (ohne Nummer = neu).
  Future<void> _dialog({TkWartung? alt, TkWartung? vorlage}) async {
    final formular = GlobalKey<_WartungFormularState>();
    final ok = await zeigeFormularDialog(
      context,
      titel: alt == null ? 'Wartung anlegen' : 'Wartung bearbeiten',
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        // Was das Speichern bei den Bewohnern ausloest, steht vorher da
        final folge = s.folge(alt);
        if (folge != null) {
          final ja = await frage(context, 'Wartung speichern?', folge, ja: Tun.speichern);
          if (!ja) throw ApiFehler(400, 'Nicht gespeichert.');
        }
        if (!mounted) return;
        try {
          await tkSenden(context, () => widget.api.tkWartungSpeichern(alt?.id, s.felder));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _WartungFormular(key: formular, wartung: alt ?? vorlage),
    );
    if (ok == true) await _laden();
  }

  Future<void> _senden(TkWartung m, String art, String name) async {
    final e = await _aktion<({int email, int whatsapp})>(
        titel: 'Meldung «$name» jetzt senden?',
        zusammenfassung: '${m.titel} · ${m.bereich}',
        folgen: [
          if (m.benachrichtigt) 'Geht sofort hinaus über: ${m.kanaele}.' else 'Für diese Wartung ist kein Kanal gewählt – es geht nichts hinaus, nur der Vermerk «gesendet» wird gesetzt.',
          if (m.email) 'E-Mail an alle Bewohner im Bereich (${m.bereich}).',
          if (m.whatsapp) 'WhatsApp an die Personen mit aktivem Anschluss.',
          'Zurückholen lässt sich eine verschickte Meldung nicht.',
        ],
        ja: 'Senden',
        aktion: () => widget.api.tkWartungSenden(m.id, art));
    if (e != null && mounted) zeigeMeldung(context, 'Gesendet – E-Mail: ${e.email}, WhatsApp: ${e.whatsapp}');
  }

  Future<void> _loeschen(TkWartung m) => _aktion<bool>(
      titel: 'Wartung löschen?',
      zusammenfassung: '${m.titel} · ${tkWartungStatus[m.status] ?? m.status}',
      folgen: const ['Der Eintrag verschwindet für alle – auch der Hinweis in der Übersicht der Bewohner.', 'Bereits verschickte Meldungen bleiben verschickt; eine Absage wird nicht gesendet.'],
      ja: Tun.loeschen,
      aktion: () async {
        await widget.api.tkWartungLoeschen(m.id);
        return true;
      });

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final liste = _liste;
    if (liste == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Erklaerung('Hier kündigst du geplante Wartungen an und meldest Störungen. '
            'Die E-Mail geht an alle Bewohner im Bereich, WhatsApp nur an Personen mit aktivem Anschluss. '
            'Updates der UniFi-Geräte erkennt und meldet das System von selbst.'),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _dialog, icon: const Icon(Icons.add), label: const Text('Wartung anlegen')),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: f.error, foregroundColor: f.onError),
              onPressed: () => _dialog(vorlage: TkWartung(id: 0, titel: 'Spontan-Störung', schwere: 'critical', start: DateTime.now(), vorlaufMin: 0)),
              icon: const Icon(Icons.warning_amber),
              label: const Text('Spontan-Störung'),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        if (liste.isEmpty) Text('Keine Wartungen erfasst.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final m in liste)
          Card(
            key: ValueKey('wartung-${m.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.titel, style: t.titleSmall),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  StatusSchild(tkWartungStatus[m.status] ?? m.status, art: switch (m.status) { 'active' => StatusArt.schlecht, 'planned' => StatusArt.warn, 'completed' => StatusArt.gut, _ => StatusArt.grau }),
                  StatusSchild(tkWartungSchwere[m.schwere] ?? m.schwere, art: switch (m.schwere) { 'critical' => StatusArt.schlecht, 'warning' => StatusArt.warn, _ => StatusArt.info }),
                  if (m.unifiAuto) const StatusSchild('UniFi-Auto', art: StatusArt.info),
                ]),
                Text(m.bereich, style: grau),
                Text('${m.start != null ? tkZeit(m.start!.toIso8601String()) : '—'} › ${m.ende != null ? tkZeit(m.ende!.toIso8601String()) : '—'}', style: t.bodySmall),
                if (m.beschreibung != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(m.beschreibung!)),
                const SizedBox(height: 4),
                Text('Kanäle: ${m.benachrichtigt ? m.kanaele : '—'} · gesendet: ${m.gesendet.isEmpty ? 'noch nichts' : m.gesendet}', style: grau),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                    TextButton(onPressed: () => _dialog(alt: m), child: const Text('Bearbeiten')),
                    TextButton(onPressed: () => _senden(m, 'pre', 'Vorab'), child: const Text('Vorab senden')),
                    TextButton(onPressed: () => _senden(m, 'start', 'Start'), child: const Text('Start senden')),
                    TextButton(onPressed: () => _senden(m, 'end', 'Ende'), child: const Text('Ende senden')),
                    TextButton(onPressed: () => _loeschen(m), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Felder einer Wartung, wie im Web.
class _WartungFormular extends StatefulWidget {
  const _WartungFormular({super.key, this.wartung});
  final TkWartung? wartung;

  @override
  State<_WartungFormular> createState() => _WartungFormularState();
}

class _WartungFormularState extends State<_WartungFormular> {
  late final TkWartung? _m = widget.wartung;
  late final _titel = TextEditingController(text: _m?.titel ?? '');
  late final _text = TextEditingController(text: _m?.beschreibung ?? '');
  late final _vorlauf = TextEditingController(text: '${_m?.vorlaufMin ?? 60}');
  late final _start = TextEditingController(text: tkZeitEingabe(_m?.start));
  late final _ende = TextEditingController(text: tkZeitEingabe(_m?.ende));
  late String _schwere = tkWartungSchwere.containsKey(_m?.schwere) ? _m!.schwere : 'info';
  late String _status = tkWartungStatus.containsKey(_m?.status) ? _m!.status : 'planned';
  late bool _alle = _m?.alle ?? false;
  late final Set<int> _haeuser = {...?_m?.haeuser};
  late bool _email = _m?.email ?? true;
  late bool _whatsapp = _m?.whatsapp ?? false;

  String? pruefen() {
    if (_titel.text.trim().isEmpty) return 'Titel ist Pflicht';
    if (!tkZeitLesbar(_start.text) || !tkZeitLesbar(_ende.text)) return 'Start und Ende als TT.MM.JJJJ HH:MM angeben (oder leer lassen).';
    return null;
  }

  String get _bereich => _alle ? 'alle Häuser' : (_haeuser.isEmpty ? 'alle' : 'Häuser: ${(_haeuser.toList()..sort()).map((h) => 'RW$h').join(', ')}');

  /// Was das Speichern ausloest; null = nichts geht an Bewohner.
  String? folge(TkWartung? alt) {
    if (!_email && !_whatsapp) return null;
    final kanaele = [if (_email) 'E-Mail an alle Bewohner', if (_whatsapp) 'WhatsApp an Personen mit aktivem Anschluss'].join(' und ');
    final wechsel = alt == null || alt.status != _status;
    final jetzt = wechsel && _status == 'active'
        ? 'Mit dem Status «${tkWartungStatus['active']}» geht die Start-Meldung sofort hinaus.'
        : wechsel && _status == 'completed' && alt != null
            ? 'Mit dem Status «${tkWartungStatus['completed']}» geht die Ende-Meldung sofort hinaus.'
            : 'Der Server verschickt die Meldungen zur gegebenen Zeit selbst (Vorab ${int.tryParse(_vorlauf.text.trim()) ?? 0} Minuten vor dem Start, dann bei Start und Ende).';
    return 'Bereich: $_bereich\nKanäle: $kanaele\n\n$jetzt';
  }

  /// Koerper wie das Web ihn schickt.
  Map<String, dynamic> get felder => {
        'title': _titel.text.trim(),
        'description': _text.text.trim().isEmpty ? null : _text.text.trim(),
        'severity': _schwere,
        'status': _status,
        'start_at': tkZeitLesen(_start.text)?.toUtc().toIso8601String(),
        'end_at': tkZeitLesen(_ende.text)?.toUtc().toIso8601String(),
        'notify_lead_time_minutes': int.tryParse(_vorlauf.text.trim()) ?? 0,
        'notify_email': _email,
        'notify_whatsapp': _whatsapp,
        'scope': _alle ? {'all': true} : {'houses': _haeuser.toList()..sort()},
      };

  @override
  void dispose() {
    for (final c in [_titel, _text, _vorlauf, _start, _ende]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _waehlen(TextEditingController c) async {
    final jetzt = tkZeitLesen(c.text) ?? DateTime.now();
    final tag = await showDatePicker(context: context, initialDate: jetzt, firstDate: DateTime(jetzt.year - 1), lastDate: DateTime(jetzt.year + 3));
    if (tag == null || !mounted) return;
    final zeit = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(jetzt));
    if (zeit == null || !mounted) return;
    setState(() => c.text = tkZeitEingabe(DateTime(tag.year, tag.month, tag.day, zeit.hour, zeit.minute)));
  }

  Widget _zeit(String key, TextEditingController c, String label) => TextField(
        key: ValueKey(key),
        controller: c,
        autocorrect: false,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(
          labelText: label,
          hintText: 'TT.MM.JJJJ HH:MM',
          border: _rahmen,
          suffixIcon: IconButton(tooltip: '$label wählen', onPressed: () => _waehlen(c), icon: const Icon(Icons.event)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(key: const ValueKey('mt-title'), controller: _titel, decoration: const InputDecoration(labelText: 'Titel *', border: _rahmen)),
      const SizedBox(height: 12),
      TextField(key: const ValueKey('mt-desc'), controller: _text, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'Beschreibung', border: _rahmen)),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('mt-sev'),
        initialValue: _schwere,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Schweregrad', border: _rahmen),
        items: [for (final e in tkWartungSchwere.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => setState(() => _schwere = v ?? _schwere),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('mt-status'),
        initialValue: _status,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Status', border: _rahmen),
        items: [for (final e in tkWartungStatus.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => setState(() => _status = v ?? _status),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('mt-lead'),
        controller: _vorlauf,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Vorlauf (Minuten)', helperText: 'So lange vor dem Start geht die Vorab-Meldung hinaus.', border: _rahmen),
      ),
      const SizedBox(height: 12),
      _zeit('mt-start', _start, 'Start'),
      const SizedBox(height: 12),
      _zeit('mt-end', _ende, 'Ende'),
      const SizedBox(height: 12),
      Text('Bereich: betroffene Häuser', style: t.titleSmall),
      CheckboxListTile(
        key: const ValueKey('mt-all'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _alle,
        onChanged: (v) => setState(() => _alle = v ?? false),
        title: const Text('alle Häuser (überschreibt die Einzelauswahl)'),
      ),
      Wrap(spacing: 6, runSpacing: 4, children: [
        for (final h in tkWartungHaeuser)
          FilterChip(
            key: ValueKey('mt-haus-$h'),
            label: Text('RW$h'),
            selected: _haeuser.contains(h),
            onSelected: _alle ? null : (an) => setState(() => an ? _haeuser.add(h) : _haeuser.remove(h)),
          ),
      ]),
      const SizedBox(height: 8),
      Text('Benachrichtigen', style: t.titleSmall),
      CheckboxListTile(
        key: const ValueKey('mt-em'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _email,
        onChanged: (v) => setState(() => _email = v ?? false),
        title: const Text('E-Mail an alle Bewohner im Bereich'),
      ),
      CheckboxListTile(
        key: const ValueKey('mt-wa'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _whatsapp,
        onChanged: (v) => setState(() => _whatsapp = v ?? false),
        title: const Text('WhatsApp an Personen mit aktivem Anschluss'),
      ),
    ]);
  }
}

/// Reiter «Host-Meldungen» der Technik: System- und Cron-Meldungen der Proxmox-Hosts (statt E-Mail).
class TkHostMeldungenSeite extends StatefulWidget {
  const TkHostMeldungenSeite({super.key, required this.api, required this.fehlerAnzeige, this.ungelesen});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  /// Zahl der ungelesenen Meldungen (Zaehler am Reiter).
  final ValueChanged<int>? ungelesen;

  @override
  State<TkHostMeldungenSeite> createState() => _TkHostMeldungenSeiteState();
}

class _TkHostMeldungenSeiteState extends State<TkHostMeldungenSeite> {
  List<TkHostMeldung>? _liste;
  int _ungelesen = 0;
  final _offen = <int>{};
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await widget.api.tkHostMeldungen();
      if (!mounted) return;
      setState(() {
        _liste = r.liste;
        _ungelesen = r.ungelesen;
      });
      widget.ungelesen?.call(r.ungelesen);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _tun(Future<void> Function() aktion) async {
    try {
      await tkSenden(context, aktion);
    } on BestaetigungPerEmail catch (e) {
      if (mounted) await zeigeEmailBestaetigung(context, e);
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
    }
    if (mounted) await _laden();
  }

  Future<void> _loeschen(TkHostMeldung m) async {
    final ja = await frage(context, 'Meldung löschen?', '${m.host} · ${m.betreff}\n\nDie Meldung wird für alle gelöscht und lässt sich nicht zurückholen.', ja: Tun.loeschen, gefaehrlich: true);
    if (!ja || !mounted) return;
    await _tun(() => widget.api.tkHostMeldungLoeschen(m.id));
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final liste = _liste;
    if (liste == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('System- und Cron-Meldungen der Proxmox-Hosts (statt E-Mail). ${liste.length} gesamt, $_ungelesen ungelesen', style: t.bodySmall),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: _laden, icon: const Icon(Icons.refresh), label: const Text('Aktualisieren')),
            FilledButton(onPressed: _ungelesen == 0 ? null : () => _tun(() => widget.api.tkHostMeldungGelesen()), child: const Text('Alle gelesen')),
          ]),
        ),
        const SizedBox(height: 8),
        if (liste.isEmpty) Text('Keine Meldungen.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final m in liste)
          Card(
            key: ValueKey('hostmeldung-${m.id}'),
            color: m.gelesen ? null : f.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(m.host, style: _fest.merge(t.bodySmall)),
                  StatusSchild(tkHostSchwere[m.schwere] ?? m.schwere, art: switch (m.schwere) { 'error' => StatusArt.schlecht, 'warning' => StatusArt.warn, _ => StatusArt.grau }),
                  if (!m.gelesen) const StatusSchild('neu', art: StatusArt.info),
                ]),
                Text(m.betreff, style: t.titleSmall),
                Text(m.empfangen != null ? tkZeit(m.empfangen) : '—', style: grau),
                if (m.text != null && _offen.contains(m.id))
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(8),
                    color: f.surfaceContainerHighest,
                    child: SelectableText(m.text!, style: _fest.merge(t.bodySmall)),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                    if (m.text != null) TextButton(onPressed: () => setState(() => _offen.contains(m.id) ? _offen.remove(m.id) : _offen.add(m.id)), child: Text(_offen.contains(m.id) ? 'Details schliessen' : 'Details')),
                    if (!m.gelesen) TextButton(onPressed: () => _tun(() => widget.api.tkHostMeldungGelesen(m.id)), child: const Text('Gelesen')),
                    TextButton(onPressed: () => _loeschen(m), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
