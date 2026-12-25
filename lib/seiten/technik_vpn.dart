// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_ports.dart' show tkFehlerText, tkZeit;
import '../daten_technik_vpn.dart';
import '../dienste.dart';
import '../qr_bild.dart';
import 'technik_liste.dart';
import 'technik_senden.dart';
import '../texte.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Reiter «VPN-Konten» der Technik: WireGuard-Konten aller – anlegen (auch fuer andere), umbenennen,
/// sperren, loeschen, Konfiguration und QR-Code abrufen, Zugaenge ohne Wohnsitz pruefen, ISP-Protokoll.
///
/// Die Konfiguration enthaelt den privaten Schluessel: sie wird nur auf ausdruecklichen Tipp geholt, nur
/// im offenen Dialog gehalten (Bildschirmschutz an) und nie gespeichert oder protokolliert.
class TkVpnSeite extends StatefulWidget {
  const TkVpnSeite({super.key, required this.api, required this.dienste, required this.fehlerAnzeige});
  final IspApi api;
  final Dienste dienste;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  @override
  State<TkVpnSeite> createState() => _TkVpnSeiteState();
}

class _TkVpnSeiteState extends State<TkVpnSeite> {
  List<TkVpnKonto>? _konten;
  Object? _fehler;

  /// Ergebnis von «Zugänge ohne Wohnsitz prüfen» (nur solange die Seite offen ist).
  TkVpnWohnsitz? _wohnsitz;
  String? _wohnsitzFehler;
  bool _wohnsitzLaedt = false;

  /// ISP-Protokoll: null = zugeklappt.
  List<TkProtokollZeile>? _protokoll;
  String? _protokollFehler;
  bool _protokollOffen = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final k = await widget.api.tkVpnKonten();
      if (mounted) setState(() => _konten = k);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  String _wer(TkVpnKonto k) => '${k.email ?? '?'}${k.bezeichnung != null ? ' · ${k.bezeichnung}' : ''}${k.ip != null ? ' · ${k.ip}' : ''}';

  Future<void> _neu() async {
    final formular = GlobalKey<_NeuFormularState>();
    TkVpnNeu? neu;
    final ok = await zeigeFormularDialog(
      context,
      titel: 'Neues VPN-Konto',
      speichernText: 'Erzeugen',
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        try {
          neu = await tkSenden(context, () => widget.api.tkVpnAnlegen(name: s.name, bezeichnung: s.bezeichnung, email: s.email));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _NeuFormular(key: formular),
    );
    if (ok != true || !mounted) return;
    final n = neu;
    if (n != null) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _KonfigDialog(
          titel: 'VPN-Konto erstellt – IP ${n.konto.ip ?? '?'} (VLAN ${n.konto.vlan ?? '—'})',
          konfig: n.konfig,
          dateiName: tkVpnDateiName(bezeichnung: n.konto.bezeichnung, ip: n.konto.ip, id: n.konto.id),
          dienste: widget.dienste,
          neu: true,
        ),
      );
    }
    if (mounted) await _laden();
  }

  /// «.conf» und «QR» des Webs in einem: erst Rueckfrage (der Abruf wird protokolliert), dann holen und zeigen.
  Future<void> _konfiguration(TkVpnKonto k) async {
    final ja = await frage(
        context,
        'Konfiguration abrufen?',
        '${_wer(k)}\n\nDie Konfiguration und der QR-Code enthalten den privaten Schlüssel dieses VPN-Kontos. '
            'Bei fremden Konten wird der Abruf protokolliert.',
        ja: 'Abrufen');
    if (!ja || !mounted) return;
    final String konfig;
    try {
      konfig = await tkSenden(context, () => widget.api.tkVpnKonfiguration(k.id));
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _KonfigDialog(
        titel: 'VPN-Konto – IP ${k.ip ?? '?'} (VLAN ${k.vlan ?? '—'})',
        konfig: konfig,
        dateiName: tkVpnDateiName(bezeichnung: k.bezeichnung, ip: k.ip, id: k.id),
        dienste: widget.dienste,
      ),
    );
  }

  Future<void> _umbenennen(TkVpnKonto k) async {
    final feld = TextEditingController(text: k.bezeichnung ?? '');
    final ok = await zeigeFormularDialog(
      context,
      titel: 'Bezeichnung ändern',
      onSpeichern: () async {
        try {
          await tkSenden(context, () => widget.api.tkVpnUmbenennen(k.id, feld.text.trim()));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: TextField(
        key: const ValueKey('vpn-neuer-name'),
        controller: feld,
        autofocus: true,
        maxLength: 500,
        decoration: InputDecoration(labelText: 'Bezeichnung für dieses VPN-Konto (wofür ist es?)', helperText: k.email, border: _rahmen),
      ),
    );
    // Der Regler wird nicht von Hand entsorgt: der Dialog zeichnet beim Schliessen noch damit.
    if (ok == true && mounted) await _laden();
  }

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden.
  Future<void> _aktion({
    required String titel,
    required TkVpnKonto konto,
    required List<String> folgen,
    required Future<void> Function(String? grund) aktion,
    required String ja,
    String? grundLabel,
  }) async {
    try {
      final r = await heikleAktion<bool>(context, titel: titel, zusammenfassung: _wer(konto), folgen: folgen, ja: ja, gefaehrlich: true, grundLabel: grundLabel, aktion: (grund) async {
        await aktion(grund);
        return true;
      });
      if (r.abgebrochen) return;
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
    }
    if (mounted) await _laden();
  }

  Future<void> _sperren(TkVpnKonto k) => _aktion(
      titel: 'VPN-Zugang sperren?',
      konto: k,
      folgen: const [
        'Der Zugang (Peer) wird auf dem VPN-Server gelöscht – das Gerät kommt sofort nicht mehr ins Hausnetz.',
        'Der Eintrag bleibt als Nachweis stehen. Aufheben lässt sich die Sperre nicht; es braucht ein neues VPN-Konto.',
        'Die Sperre steht im ISP-Protokoll.',
      ],
      ja: Tun.sperren,
      grundLabel: 'Grund (z. B. kein Wohnsitz mehr)',
      aktion: (grund) => widget.api.tkVpnSperren(k.id, (grund ?? '').trim()));

  Future<void> _loeschen(TkVpnKonto k) => _aktion(
      titel: 'VPN-Konto löschen?',
      konto: k,
      folgen: const ['Der Zugang (Peer) wird sofort auf dem VPN-Server gelöscht.', 'Der Eintrag verschwindet ganz – auch als Nachweis.'],
      ja: Tun.loeschen,
      aktion: (_) => widget.api.tkVpnLoeschen(k.id));

  Future<void> _wohnsitzPruefen() async {
    setState(() {
      _wohnsitzLaedt = true;
      _wohnsitzFehler = null;
    });
    try {
      final w = await widget.api.tkVpnWohnsitz();
      if (mounted) setState(() => _wohnsitz = w);
    } catch (e) {
      if (mounted) {
        setState(() {
          _wohnsitz = null;
          _wohnsitzFehler = tkFehlerText(e);
        });
      }
    } finally {
      if (mounted) setState(() => _wohnsitzLaedt = false);
    }
  }

  Future<void> _protokollZeigen() async {
    setState(() {
      _protokollOffen = true;
      _protokoll = null;
      _protokollFehler = null;
    });
    try {
      final p = await widget.api.tkIspProtokoll();
      if (mounted) setState(() => _protokoll = p);
    } catch (e) {
      if (mounted) setState(() => _protokollFehler = tkFehlerText(e));
    }
  }

  /// Stand als Wort fuer Tabelle, Suche und Filter.
  /// Dasselbe Wort wie in der Karte.
  static String _stand(TkVpnKonto k) => k.zustand;

  /// Die Karte eines VPN-Kontos mit allen Angaben und Knoepfen – in der Liste (schmal) und neben der Tabelle dieselbe.
  Widget _karte(TkVpnKonto k) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Card(
      key: ValueKey('vpn-${k.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(k.email ?? '?', style: t.titleSmall)),
            Tooltip(message: k.gesperrtGrund ?? '', child: StatusSchild(k.zustand, art: k.aktiv && !k.gesperrt ? StatusArt.gut : StatusArt.schlecht)),
          ]),
          Row(children: [
            Flexible(child: Text(k.bezeichnung ?? '—', style: k.bezeichnung == null ? TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic) : null)),
            IconButton(tooltip: 'Bezeichnung ändern', visualDensity: VisualDensity.compact, onPressed: () => _umbenennen(k), icon: const Icon(Icons.edit_outlined, size: 18)),
          ]),
          SelectableText('Heim-VLAN ${k.vlan ?? '—'} · IP ${k.ip ?? '—'}', style: _fest.merge(t.bodySmall)),
          if (k.schluessel == 'geraet')
            Text('Schlüssel: nur auf dem Gerät', style: t.bodySmall?.copyWith(color: RosenwegFarben.gut))
          else if (k.schluessel == 'server')
            Text('Schlüssel: Rückfall – der private Schlüssel liegt auf dem Server', style: t.bodySmall?.copyWith(color: f.tertiary)),
          if (k.gesperrt && k.gesperrtGrund != null) Text('Grund der Sperre: ${k.gesperrtGrund}', style: t.bodySmall),
          Text('Zuletzt verbunden (Handshake): ${k.letzterKontakt != null ? tkZeit(k.letzterKontakt) : '—'}', style: grau),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              if (k.abrufbar)
                Tooltip(
                  message: 'Konfiguration und QR-Code – bei fremden Konten wird das protokolliert',
                  child: TextButton(onPressed: () => _konfiguration(k), child: const Text('Konfiguration / QR')),
                ),
              if (!k.gesperrt) Tooltip(message: 'Der Zugang geht nicht mehr, der Eintrag bleibt', child: TextButton(onPressed: () => _sperren(k), child: const Text(Tun.sperren))),
              TextButton(onPressed: () => _loeschen(k), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final liste = _konten;
    if (liste == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final w = _wohnsitz;
    final p = _protokoll;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Erklaerung('Mit einem VPN-Konto (WireGuard) kommt ein Gerät von aussen ins Hausnetz der Person. '
            'Welches Hausnetz das ist (Heim-VLAN), steht in der Objektverwaltung bei der Wohnung der Person.'),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('VPN-Konto anlegen'))),
        const SizedBox(height: 8),
        TkListe<TkVpnKonto>(
          name: 'vpn',
          eintraege: liste,
          schluessel: (k) => k.id,
          leerText: 'Keine VPN-Konten.',
          suchText: (k) => '#${k.id} ${k.email ?? ''} ${k.bezeichnung ?? ''} ${k.ip ?? ''} VLAN ${k.vlan ?? ''} ${_stand(k)} ${k.gesperrtGrund ?? ''}',
          filter: [
            TkListenFilter(id: 'laeuft', titel: 'Aktiv', passt: (k) => k.aktiv && !k.gesperrt),
            TkListenFilter(id: 'gesperrt', titel: Stand.gesperrt, passt: (k) => k.gesperrt),
            TkListenFilter(id: 'nie', titel: 'Nie verbunden', passt: (k) => k.letzterKontakt == null),
          ],
          sortWert: {'zuletzt': (k) => k.letzterKontakt},
          spalten: [
            ListenSpalte(id: 'nr', titel: 'Nr.', text: (k) => '${k.id}', breite: 56, sortierbar: true),
            ListenSpalte(id: 'wer', titel: 'Person', text: (k) => k.email ?? '', flex: 4, sortierbar: true),
            ListenSpalte(id: 'name', titel: 'Bezeichnung', text: (k) => k.bezeichnung ?? '', flex: 3, sortierbar: true),
            ListenSpalte(id: 'vlan', titel: 'Heim-VLAN', text: (k) => '${k.vlan ?? ''}', breite: 84, sortierbar: true),
            ListenSpalte(id: 'ip', titel: 'IP', text: (k) => k.ip ?? '', flex: 3),
            ListenSpalte(id: 'zuletzt', titel: 'Zuletzt verbunden', text: (k) => k.letzterKontakt != null ? tkZeit(k.letzterKontakt) : '', flex: 3, sortierbar: true),
            ListenSpalte(
                id: 'stand',
                titel: 'Stand',
                breite: 96,
                sortierbar: true,
                text: _stand,
                zelle: (_, k) => Align(alignment: Alignment.centerLeft, child: StatusSchild(_stand(k), art: k.aktiv && !k.gesperrt ? StatusArt.gut : StatusArt.schlecht))),
          ],
          karte: (context, k) => _karte(k),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 4, children: [
          TextButton.icon(onPressed: _wohnsitzLaedt ? null : _wohnsitzPruefen, icon: const Icon(Icons.person_search_outlined, size: 18), label: const Text('Zugänge ohne Wohnsitz prüfen')),
          TextButton.icon(onPressed: _protokollZeigen, icon: const Icon(Icons.history, size: 18), label: const Text('Protokoll: Änderungen, angesehene Passwörter und Konfigurationen')),
        ]),
        if (_wohnsitzLaedt) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
        if (_wohnsitzFehler != null) Text(_wohnsitzFehler!, style: t.bodySmall?.copyWith(color: f.error)),
        if (w != null)
          Card(
            key: const ValueKey('vpn-wohnsitz'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${w.wohnen} Zugänge gehören Bewohnern. Beim Auszug sperrt der tägliche Abgleich ${w.automatisch ? 'selbst' : 'nicht (VPN_AUSZUG_SPERREN=aus)'}.', style: t.bodySmall),
                if (w.faellig.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Wird beim nächsten Abgleich gesperrt (${w.faellig.length}):', style: t.labelLarge),
                  for (final z in w.faellig) Text('• ${z.text}', style: t.bodySmall),
                ],
                const SizedBox(height: 8),
                Text('Ohne Wohnsitz, nur gemeldet (${w.melden.length}):${w.melden.isEmpty ? ' keine' : ''}', style: t.labelLarge),
                for (final z in w.melden) Text('• ${z.text}', style: t.bodySmall),
                if (w.melden.isNotEmpty) Text('Diese sperrt niemand von selbst. Sperren in der Liste oben.', style: grau),
              ]),
            ),
          ),
        if (_protokollOffen)
          Card(
            key: const ValueKey('isp-protokoll'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('ISP-Protokoll (letzte 100 Einträge)', style: t.titleSmall)),
                  TextButton(onPressed: () => setState(() => _protokollOffen = false), child: const Text(Tun.schliessen)),
                ]),
                if (_protokollFehler != null)
                  Text(_protokollFehler!, style: t.bodySmall?.copyWith(color: f.error))
                else if (p == null)
                  const LinearProgressIndicator()
                else if (p.isEmpty)
                  Text('Noch keine Einträge.', style: grau)
                else
                  for (final e in p) ...[
                    const Divider(height: 12),
                    Text('${e.zeit != null ? tkZeit(e.zeit) : '—'} · ${e.wer} (${e.art})', style: grau),
                    Text([e.aktion, ?e.ziel, ?e.detail].join(' · '), style: t.bodySmall),
                  ],
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Konfiguration eines VPN-Kontos: QR-Code, Datei, Zwischenablage, Text. Enthaelt den privaten Schluessel –
/// lebt nur in diesem Dialog, der Bildschirmschutz ist an.
class _KonfigDialog extends StatefulWidget {
  const _KonfigDialog({required this.titel, required this.konfig, required this.dateiName, required this.dienste, this.neu = false});
  final String titel;
  final String konfig;
  final String dateiName;
  final Dienste dienste;
  final bool neu;

  @override
  State<_KonfigDialog> createState() => _KonfigDialogState();
}

class _KonfigDialogState extends State<_KonfigDialog> {
  bool _text = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final konfig = widget.konfig;
    return AlertDialog(
      title: Text(widget.titel),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Geheim(
            schutz: widget.dienste.schutz,
            kind: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Hinweis(
                  'Die Konfiguration enthält den privaten Schlüssel des Geräts. Sicher aufbewahren oder sofort in die WireGuard-App importieren.'
                  '${widget.neu ? ' Sie ist auch später über «Konfiguration / QR» wieder abrufbar.' : ''}',
                  art: HinweisArt.warnung),
              const SizedBox(height: 12),
              Center(child: QrBild(data: konfig, groesse: 240, beschreibung: 'QR-Code des VPN-Kontos')),
              const SizedBox(height: 4),
              Text('In der WireGuard-App: «Aus QR-Code hinzufügen»', style: t.bodySmall, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 4, children: [
                FilledButton.tonalIcon(
                  onPressed: () => dateiSpeichern(context, DateiDaten(name: widget.dateiName, bytes: Uint8List.fromList(utf8.encode(konfig)), typ: 'text/plain')),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Als Datei sichern'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: konfig));
                    if (context.mounted) zeigeMeldung(context, 'Konfiguration kopiert. Sie enthält den privaten Schlüssel.');
                  },
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('In Zwischenablage'),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _text = !_text),
                  icon: Icon(_text ? Icons.visibility_off_outlined : Icons.article_outlined),
                  label: Text(_text ? 'Text verbergen' : 'Text zeigen'),
                ),
              ]),
              if (_text) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(konfig, style: _fest.merge(t.bodySmall))),
              const SizedBox(height: 8),
              Text('Unter Linux: Datei sichern, dann «nmcli connection import type wireguard file ${widget.dateiName}» – oder Einstellungen › Netzwerk › VPN › «+» › «Aus Datei importieren…».',
                  style: t.bodySmall),
            ]),
          ),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text(Tun.schliessen))],
    );
  }
}

/// «Neues VPN-Konto» wie im Web: Geraete-Name, Bezeichnung, E-Mail der Person (leer = man selbst).
class _NeuFormular extends StatefulWidget {
  const _NeuFormular({super.key});

  @override
  State<_NeuFormular> createState() => _NeuFormularState();
}

class _NeuFormularState extends State<_NeuFormular> {
  final _name = TextEditingController();
  final _bez = TextEditingController();
  final _email = TextEditingController();

  String get name => _name.text.trim();
  String? get bezeichnung => _bez.text.trim().isEmpty ? null : _bez.text.trim();
  String? get email => _email.text.trim().isEmpty ? null : _email.text.trim();

  /// Vorpruefung wie der Server; null = in Ordnung.
  String? pruefen() {
    if (name.isEmpty) return 'Geräte-Name fehlt';
    if (!tkVpnNameErlaubt.hasMatch(name)) return 'Name: nur Buchstaben, Ziffern, Leerzeichen und . _ @ - (max. 80)';
    return null;
  }

  @override
  void dispose() {
    _name.dispose();
    _bez.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          key: const ValueKey('vpn-name'),
          controller: _name,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Geräte-Name *', hintText: 'z. B. iPhone privat', helperText: 'Ohne Umlaute und Sonderzeichen.', border: _rahmen),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('vpn-bez'),
          controller: _bez,
          decoration: const InputDecoration(labelText: 'Bezeichnung (wofür ist das VPN-Konto?)', hintText: 'z. B. Homeoffice, Ferienhaus', border: _rahmen),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('vpn-email'),
          controller: _email,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'E-Mail der Person', hintText: 'optional', helperText: 'Leer = du selbst; die Technik darf für andere anlegen.', border: _rahmen),
        ),
        const SizedBox(height: 12),
        Text(
            'Das Hausnetz (Heim-VLAN) steht in der Objektverwaltung bei der Wohnung der Person und wird von selbst gewählt. '
            'Den Schlüssel erzeugt hier der Server; die Konfiguration erscheint gleich danach.',
            style: Theme.of(context).textTheme.bodySmall),
      ]);
}
