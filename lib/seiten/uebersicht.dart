// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../abfrage.dart';
import '../app.dart';
import '../daten.dart';
import '../dienste.dart';
import '../speedtest.dart';
import '../stoerung.dart';

/// Zustand des eigenen Anschlusses, bekannte Stoerungen im Haus, "Stoerung melden"
/// (Rosenweg Reparatur) und der Speedtest ins Haus.
class UebersichtSeite extends StatefulWidget {
  const UebersichtSeite({super.key, required this.api, required this.dienste, this.meldungen = false});
  final IspApi api;
  final Dienste dienste;

  /// Am Computer nach dem Laden benachrichtigen (dort gibt es keine Abfrage
  /// des Systems); false in Tests, in der Attrappe und auf geteilten Telefonen.
  final bool meldungen;

  @override
  State<UebersichtSeite> createState() => _UebersichtSeiteState();
}

class _UebersichtSeiteState extends State<UebersichtSeite> {
  List<Anschluss>? _anschluesse;
  Lage? _lage;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    neueDaten.addListener(_laden);
    _laden();
  }

  @override
  void dispose() {
    neueDaten.removeListener(_laden);
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await Future.wait<Object>([widget.api.lage(), widget.api.anschluesse()]);
      if (!mounted) return;
      setState(() {
        _lage = r[0] as Lage;
        _anschluesse = r[1] as List<Anschluss>;
      });
      if (widget.meldungen && !HintergrundAbfrage.vomSystem) {
        await wartungenMelden(await AppSpeicher.app('hintergrund'), (r[0] as Lage).wartungen);
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _melden() async {
    final laufend = [for (final w in _lage?.wartungen ?? const <Wartung>[]) if (w.laeuft) w.titel];
    if (laufend.isNotEmpty) {
      final trotzdem = await frage(context, 'Das ist schon bekannt',
          'Im Haus läuft gerade: ${laufend.join(', ')}.\nMöchtest du trotzdem eine Störung melden?',
          ja: 'Trotzdem melden');
      if (!trotzdem || !mounted) return;
    }
    final a = _anschluesse?.isNotEmpty == true ? _anschluesse!.first : null;
    final ok = await widget.dienste.oeffnen(stoerungsUri(anschluss: a, messung: widget.dienste.letzteMessung.value));
    if (!ok && mounted) zeigeMeldung(context, 'Rosenweg Reparatur liess sich nicht öffnen. Bitte auf pwa.rosenweg4303.ch/reparatur melden.', fehler: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final lage = _lage, anschluesse = _anschluesse;
    if (lage == null || anschluesse == null) return const LadeAnzeige();
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _LageKarte(lage: lage),
          const SizedBox(height: 8),
          if (anschluesse.isEmpty)
            const Abschnitt(
              titel: 'Mein Anschluss',
              symbol: Icons.router_outlined,
              kind: Text('Für dich ist kein Anschluss erfasst. Den gibt es für Bewohner ab dem Einzug. '
                  'Fehlt er trotzdem, melde dich bei der Technik.'),
            ),
          for (final a in anschluesse) ...[
            _AnschlussKarte(anschluss: a, api: widget.api, geaendert: _laden),
            const SizedBox(height: 8),
          ],
          Abschnitt(
            titel: 'Störung melden',
            symbol: Icons.report_problem_outlined,
            erklaerung: 'Geht das Internet nicht? Zuerst oben nachsehen, ob die Störung im Haus schon bekannt ist.',
            kind: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _melden,
                icon: const Icon(Icons.build_outlined),
                label: const Text('Störung melden'),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _SpeedtestKarte(dienste: widget.dienste),
        ],
      ),
    );
  }
}

String _wann(DateTime? t) => t == null
    ? ''
    : '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}. ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _LageKarte extends StatelessWidget {
  const _LageKarte({required this.lage});
  final Lage lage;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final haus = lage.haeuser.isEmpty ? '' : (lage.haeuser.length == 1 ? ' in Rosenweg ${lage.haeuser.first}' : ' im Rosenweg');
    final stoerung = lage.internet == false;
    final ruhig = lage.wartungen.isEmpty && !stoerung;
    return Abschnitt(
      titel: 'Lage$haus',
      symbol: ruhig ? Icons.check_circle_outline : Icons.warning_amber_outlined,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (ruhig) const Text('Keine Störung und keine Wartung bekannt.'),
        if (stoerung)
          Text('Das Netz meldet gerade ein Problem. Die Technik weiss davon.',
              style: TextStyle(color: f.error, fontWeight: FontWeight.w600)),
        for (final w in lage.wartungen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(w.laeuft ? Icons.build_circle : Icons.event, size: 20, color: w.schwere == 'critical' ? f.error : f.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(w.titel, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(w.laeuft
                      ? 'läuft jetzt${w.bis != null ? ', voraussichtlich bis ${_wann(w.bis)}' : ''}'
                      : 'geplant${w.von != null ? ' ab ${_wann(w.von)}' : ''}'),
                  if (w.text != null) Text(w.text!, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _AnschlussKarte extends StatelessWidget {
  const _AnschlussKarte({required this.anschluss, required this.api, required this.geaendert});
  final Anschluss anschluss;
  final IspApi api;
  final Future<void> Function() geaendert;

  @override
  Widget build(BuildContext context) {
    final a = anschluss;
    final f = Theme.of(context).colorScheme;
    final farbe = switch (a.zustand) { 'aktiv' => Colors.green.shade700, 'fehler' => f.error, _ => f.onSurfaceVariant };
    final s = a.statisch;
    return Abschnitt(
      titel: 'Mein Anschluss',
      symbol: Icons.router_outlined,
      erklaerung: 'Die Netzwerkdose deiner Wohnung und das Gerät, das daran hängt (meist dein Router).',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.circle, size: 14, color: farbe),
          title: Text(a.zustandText),
          subtitle: a.grund == null ? null : Text(a.grund!),
        ),
        _Zeile('Wohnung', a.name),
        if (a.bandbreite != null) _Zeile('Geschwindigkeit', a.bandbreite!),
        if (a.netz != null) _Zeile('Netz', a.netz!),
        if (a.schalter != null) _Zeile('Anschlusspunkt', '${a.schalter}${a.port != null ? ', Port ${a.port}' : ''}'),
        _Zeile('Geräte-MAC', a.mac ?? 'nicht hinterlegt'),
        if (s != null)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Angaben für eine feste Adresse'),
            children: [
              _Zeile('IP-Adresse', '${s['ip'] ?? a.reserviertIp ?? '–'}'),
              _Zeile('Maske', '${s['maske'] ?? '–'}'),
              _Zeile('Gateway', '${s['gateway'] ?? '–'}'),
              _Zeile('DNS', (s['dns'] as List?)?.join(', ') ?? '–'),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _macAendern(context),
            icon: const Icon(Icons.edit_outlined),
            label: Text(a.mac == null ? 'Geräte-MAC eintragen' : 'Router gewechselt? MAC ändern'),
          ),
        ),
      ]),
    );
  }

  Future<void> _macAendern(BuildContext context) async {
    final mac = await showDialog<String>(context: context, builder: (_) => _MacDialog(alt: anschluss.mac));
    if (mac == null || !context.mounted) return;
    try {
      await api.macSetzen(anschluss.id, mac);
      if (context.mounted) zeigeMeldung(context, 'Die MAC ist geändert. Der Anschluss braucht kurz, bis er das neue Gerät kennt.');
      await geaendert();
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }
}

/// 12 Hex-Zeichen, auch mit : - . oder Leerzeichen; Ergebnis `94:2a:6f:1c:3b:af`, sonst null.
String? macNormal(String eingabe) {
  final h = eingabe.toLowerCase().replaceAll(RegExp(r'[\s:.\-]'), '');
  if (!RegExp(r'^[0-9a-f]{12}$').hasMatch(h)) return null;
  return [for (var i = 0; i < 12; i += 2) h.substring(i, i + 2)].join(':');
}

/// Fehlertext zur Eingabe oder null, wenn sie passt (dieselben Regeln wie die API).
String? macFehler(String eingabe) {
  final m = macNormal(eingabe);
  if (m == null) return 'Das sind keine 12 Zeichen 0–9 und a–f. Beispiel: 94:2a:6f:1c:3b:af';
  if (m == '00:00:00:00:00:00' || m == 'ff:ff:ff:ff:ff:ff') return 'Das ist keine Geräte-Adresse.';
  if (int.parse(m.substring(0, 2), radix: 16) & 1 == 1) return 'Das ist eine Gruppen-Adresse (zweites Zeichen ungerade), keine Geräte-MAC.';
  return null;
}

class _MacDialog extends StatefulWidget {
  const _MacDialog({this.alt});
  final String? alt;

  @override
  State<_MacDialog> createState() => _MacDialogState();
}

class _MacDialogState extends State<_MacDialog> {
  late final _c = TextEditingController(text: widget.alt ?? '');
  String? _fehler;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _weiter() {
    final f = macFehler(_c.text);
    if (f != null) return setState(() => _fehler = f);
    Navigator.pop(context, macNormal(_c.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Geräte-MAC'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Die MAC-Adresse ist die Kennung deines Geräts. '
              'Sie steht auf dem Router (Aufkleber) oder in seinen Einstellungen. '
              'Mit einem neuen Router trägst du hier die neue ein.'),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            autocorrect: false,
            decoration: InputDecoration(labelText: 'MAC-Adresse', hintText: '94:2a:6f:1c:3b:af', errorText: _fehler, border: const OutlineInputBorder()),
            onSubmitted: (_) => _weiter(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          FilledButton(onPressed: _weiter, child: const Text('Speichern')),
        ],
      );
}

class _Zeile extends StatelessWidget {
  const _Zeile(this.name, this.wert);
  final String name;
  final String wert;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(name, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: SelectableText(wert)),
        ]),
      );
}

class _SpeedtestKarte extends StatefulWidget {
  const _SpeedtestKarte({required this.dienste});
  final Dienste dienste;

  @override
  State<_SpeedtestKarte> createState() => _SpeedtestKarteState();
}

class _SpeedtestKarteState extends State<_SpeedtestKarte> {
  bool _laeuft = false;
  bool _abbrechen = false;
  String _phase = '';
  double? _wert;
  String? _fehler;

  Future<void> _start() async {
    setState(() {
      _laeuft = true;
      _abbrechen = false;
      _fehler = null;
      _phase = 'Ping';
      _wert = null;
    });
    try {
      final m = await widget.dienste.speedtest.messen(
        stand: (p, w) {
          if (mounted) {
            setState(() {
              _phase = p;
              _wert = w;
            });
          }
        },
        abbrechen: () => _abbrechen || !mounted,
      );
      widget.dienste.letzteMessung.value = m;
    } on SpeedtestFehler catch (e) {
      if (mounted) setState(() => _fehler = e.text);
    } finally {
      if (mounted) setState(() => _laeuft = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Abschnitt(
      titel: 'Geschwindigkeit',
      symbol: Icons.speed_outlined,
      erklaerung: 'Misst bis zum Server im Rosenweg-Netz, nicht bis ins Internet.',
      kind: ValueListenableBuilder<Messung?>(
        valueListenable: widget.dienste.letzteMessung,
        builder: (_, m, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_laeuft) ...[
            Text(_wert == null ? '$_phase …' : '$_phase: ${_wert!.toStringAsFixed(0)} Mbit/s'),
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ] else if (m != null) ...[
            Wrap(spacing: 24, runSpacing: 8, children: [
              _Wert('Download', m.downMbps, 'Mbit/s'),
              _Wert('Upload', m.upMbps, 'Mbit/s'),
              _Wert('Ping', m.pingMs, 'ms'),
            ]),
            const SizedBox(height: 8),
            Text('Gemessen ${m.verbindung != null ? 'im ${m.verbindung == 'WLAN' ? 'WLAN' : m.verbindung}' : ''} um ${_wann(m.zeit)}.'
                '${m.verbindung == 'WLAN' ? ' Im WLAN begrenzt oft die Funkstrecke, nicht der Anschluss.' : ''}',
                style: t.bodySmall),
          ],
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (_laeuft)
              OutlinedButton(onPressed: () => setState(() => _abbrechen = true), child: const Text('Abbrechen'))
            else
              FilledButton.tonalIcon(onPressed: _start, icon: const Icon(Icons.play_arrow), label: Text(m == null ? 'Messen' : 'Nochmals messen')),
            TextButton(onPressed: () => widget.dienste.oeffnen(speedtestInternetAdresse), child: const Text('Ins Internet messen (Init7)')),
          ]),
        ]),
      ),
    );
  }
}

class _Wert extends StatelessWidget {
  const _Wert(this.name, this.wert, this.einheit);
  final String name;
  final double? wert;
  final String einheit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final text = wert == null ? '–' : (wert! < 10 ? wert!.toStringAsFixed(1) : wert!.toStringAsFixed(0));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, style: t.bodySmall),
      Text.rich(TextSpan(children: [
        TextSpan(text: text.replaceAll('.', ','), style: t.headlineSmall),
        TextSpan(text: ' $einheit', style: t.bodySmall),
      ])),
    ]);
  }
}
