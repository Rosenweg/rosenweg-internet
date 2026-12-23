// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_ap.dart';
import '../daten_technik_ports.dart' show tkFehlerText, tkZeit;
import '../dienste.dart';
import 'technik_berichte.dart' show TkNurTechnikFehler;
import 'technik_senden.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

String _zeit(String? iso) => iso == null ? '–' : tkZeit(iso);

/// Reiter «Access Points» der Technik (accesspoints.html): Access Points anlegen, Einmal-Code ausstellen,
/// Updates steuern, sperren, entfernen. Der Server gibt das nur der Gruppe Technik.
class TkAccessPointsSeite extends StatefulWidget {
  const TkAccessPointsSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<TkAccessPointsSeite> createState() => _TkAccessPointsSeiteState();
}

class _TkAccessPointsSeiteState extends State<TkAccessPointsSeite> {
  List<TkAccessPoint>? _liste;
  TkAbbilder? _abbilder;
  Object? _fehler;

  final _name = TextEditingController();
  final _anschluss = TextEditingController(text: 'eth0');
  String _modus = 'tunnel';
  String? _eingabe;
  bool _legtAn = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _name.dispose();
    _anschluss.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await widget.api.tkAccessPoints();
      if (!mounted) return;
      setState(() {
        _liste = r.liste;
        _abbilder = r.abbilder;
      });
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  /// Der Code steht nur in diesem Dialog, hinter dem Schirmschutz; die App bewahrt ihn nicht auf.
  Future<void> _codeZeigen(TkApCode c) => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text('Einmal-Code für «${c.name}»'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Geheim(
              schutz: widget.dienste.schutz,
              kind: SelectableText(c.code, key: const ValueKey('ap-code'), style: _fest.merge(Theme.of(context).textTheme.headlineSmall).copyWith(letterSpacing: 2)),
            ),
            const SizedBox(height: 12),
            Text('Gültig bis ${_zeit(c.gueltigBis)}, nur einmal verwendbar. Auf dem Access Point in der Oberfläche unter «Am Rosenweg anmelden» eingeben. Der Code wird hier nicht noch einmal angezeigt.'),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Schliessen'))],
        ),
      );

  Future<T?> _aktion<T extends Object>(TkAccessPoint a, {required String titel, required List<String> folgen, required String ja, required Future<T> Function() aktion}) async {
    T? wert;
    try {
      final r = await heikleAktion<T>(context, titel: titel, zusammenfassung: '${a.name} · ${a.modusText} · ${a.standText}', folgen: folgen, ja: ja, gefaehrlich: true, aktion: (_) => aktion());
      if (r.abgebrochen) return null;
      wert = r.wert;
    } catch (e) {
      if (mounted) zeigeMeldung(context, tkFehlerText(e), fehler: true);
    }
    if (mounted) await _laden();
    return wert;
  }

  Future<void> _neuerCode(TkAccessPoint a) async {
    final c = await _aktion<TkApCode>(a,
        titel: 'Neuen Einmal-Code für «${a.name}» ausstellen?',
        folgen: const ['Meldet sich das Gerät damit an, werden sein bisheriger Tunnel und sein bisheriges Token ungültig.', 'Ein früher ausgestellter, noch offener Code gilt nicht mehr.'],
        ja: 'Code ausstellen',
        aktion: () => widget.api.tkApCode(a.id));
    if (c != null && mounted) await _codeZeigen(c);
  }

  Future<void> _sperren(TkAccessPoint a) async {
    final r = await _aktion<({bool tunnelEntfernt, String hinweis})>(a,
        titel: '«${a.name}» sperren?',
        folgen: const ['Das Gerät bekommt keine Passwörter mehr, sein Tunnel wird entfernt.', 'Die Passwörter, die es schon kennt, bleiben gültig, bis sie in UniFi geändert werden.', 'Entsperren geht nicht – das Gerät müsste neu angelegt werden.'],
        ja: 'Sperren',
        aktion: () => widget.api.tkApSperren(a.id));
    if (r == null || !mounted) return;
    zeigeMeldung(context, r.tunnelEntfernt ? '«${a.name}» ist gesperrt. ${r.hinweis}'.trim() : '«${a.name}» ist gesperrt, aber der Tunnel konnte nicht entfernt werden – bitte später «Entfernen» versuchen.', fehler: !r.tunnelEntfernt);
  }

  Future<void> _aktualisieren(TkAccessPoint a) async {
    final ok = await _aktion<bool>(a, titel: 'Abbild auf «${a.name}» jetzt einspielen?', folgen: const ['Der Access Point startet dabei neu und ist ein paar Minuten weg – sein WLAN fällt solange aus.'], ja: 'Jetzt einspielen', aktion: () async {
      await widget.api.tkApAktualisieren(a.id);
      return true;
    });
    if (ok == true && mounted) zeigeMeldung(context, '«${a.name}» holt das Abbild beim nächsten Abgleich.');
  }

  Future<void> _entfernen(TkAccessPoint a) async {
    final ok = await _aktion<bool>(a, titel: '«${a.name}» endgültig aus der Liste entfernen?', folgen: const ['Der Eintrag wird gelöscht, samt Tunnel, reservierter Adresse und Namen im DNS.', 'Das lässt sich nicht zurückholen.'], ja: 'Entfernen', aktion: () async {
      await widget.api.tkApEntfernen(a.id);
      return true;
    });
    if (ok == true && mounted) zeigeMeldung(context, '«${a.name}» ist entfernt.');
  }

  /// Update-Art und Vorkoster wirken erst beim nächsten nächtlichen Lauf – wie im Web ohne Rückfrage.
  Future<void> _einstellen(TkAccessPoint a, {String? updateModus, bool? vorkoster}) async {
    try {
      await tkSenden(context, () => widget.api.tkApEinstellen(a.id, updateModus: updateModus, vorkoster: vorkoster));
    } on BestaetigungPerEmail catch (e) {
      if (mounted) await zeigeEmailBestaetigung(context, e);
    } catch (e) {
      if (mounted) zeigeMeldung(context, tkFehlerText(e), fehler: true);
    }
    if (mounted) await _laden();
  }

  Future<void> _anlegen() async {
    final name = _name.text.trim();
    final pruefung = !tkApNameOk(name)
        ? 'Name: 3 bis 60 Zeichen'
        : (_modus == 'siedlung' && !tkApAnschlussOk(_anschluss.text) ? 'Für die Siedlung braucht es den Anschluss, z. B. «eth0»' : null);
    if (pruefung != null) {
      setState(() => _eingabe = pruefung);
      return;
    }
    setState(() {
      _eingabe = null;
      _legtAn = true;
    });
    TkApCode? code;
    try {
      code = await tkSenden(context, () => widget.api.tkApAnlegen(name: name, modus: _modus, anschluss: _anschluss.text));
      _name.clear();
    } on BestaetigungPerEmail catch (e) {
      if (mounted) await zeigeEmailBestaetigung(context, e);
    } catch (e) {
      if (mounted) setState(() => _eingabe = tkFehlerText(e));
    }
    if (!mounted) return;
    setState(() => _legtAn = false);
    if (code != null) await _codeZeigen(code);
    if (mounted) await _laden();
  }

  Widget _abbilderKarte(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final a = _abbilder;
    final lauf = a?.laufNeuestes;
    final frei = a?.zuletztFreigegeben;
    return Card(
      key: const ValueKey('ap-abbilder'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Abbild (OpenWrt) und Updates', style: t.titleSmall),
          const SizedBox(height: 6),
          if (a == null)
            const Text('–')
          else ...[
            Text('Neuestes Abbild: ${tkAbbildKurz(a.neuestes)}'),
            if (a.neuestes == null)
              const Text('Keine Abbilder gefunden (GitHub nicht erreichbar?).')
            else if (lauf == null)
              const Align(alignment: Alignment.centerLeft, child: StatusSchild('noch nicht beim Vorkoster', art: StatusArt.grau))
            else if (lauf.freigegeben != null)
              Text('freigegeben am ${_zeit(lauf.freigegeben)} – geht an alle Access Points mit «Automatisch»')
            else
              Text('beim Vorkoster seit ${_zeit(lauf.ersteMeldung)}, Freigabe in etwa ${a.freigabeInStunden(DateTime.now()) ?? 0} h (letzte Meldung ${_zeit(lauf.letzteMeldung)})'),
            if (frei != null) Text('Zuletzt freigegeben: ${tkAbbildKurz(frei.kennung)}'),
          ],
          const SizedBox(height: 6),
          Text(
              'Updates laufen nachts zwischen 3 und 5 Uhr. Der Vorkoster bekommt jedes neue Abbild zuerst; die anderen erst, wenn er damit 24 Stunden ohne Unterbruch lief. '
              '«Halten» stoppt die Updates für einen Access Point, «Jetzt» spielt sein Abbild sofort ein.',
              style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Widget _karte(BuildContext context, TkAccessPoint a) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Card(
      key: ValueKey('ap-${a.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(a.name, style: t.titleSmall),
            StatusSchild(a.standText, art: switch (a.status) { 'aktiv' => StatusArt.gut, 'wartet' => StatusArt.warn, 'gesperrt' => StatusArt.schlecht, _ => StatusArt.grau }),
          ]),
          if (a.dnsName != null) Text(a.dnsName!, style: _fest.merge(t.bodySmall)),
          if (a.adresse != null) Text('${a.adresse} (VLAN 9${a.reserviert ? ', reserviert' : ''})', style: _fest.merge(t.bodySmall)),
          Text('angelegt ${_zeit(a.erstellt)}${a.erstelltVon != null ? ' von ${a.erstelltVon}' : ''}', style: grau),
          const SizedBox(height: 4),
          Text('Betriebsart: ${a.modusText}${a.anschluss != null ? ' · Anschluss ${a.anschluss}' : ''}'),
          if (a.codeOffenBis != null) Text('Code offen bis ${_zeit(a.codeOffenBis)}', style: grau),
          Text('Netze: ${a.netzeText}'),
          Text('Letzter Abgleich: ${_zeit(a.letzterAbgleich)}${a.letzteIp != null ? ' von ${a.letzteIp}' : ''}'),
          if (a.aktiv) ...[
            Text('Abbild: ${a.abbild != null ? tkAbbildKurz(a.abbild) : 'nicht gemeldet'}'),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('ap-update-${a.id}-${a.updateModus}'),
                  initialValue: a.updateModus,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: 'Update-Art', border: _rahmen, isDense: true),
                  items: [for (final e in tkApUpdateWahl.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                  onChanged: (v) => v == null || v == a.updateModus ? null : _einstellen(a, updateModus: v),
                ),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Checkbox(key: ValueKey('ap-vorkoster-${a.id}'), value: a.vorkoster, onChanged: (v) => _einstellen(a, vorkoster: v ?? false)),
                const Text('Vorkoster'),
              ]),
              if (a.updateJetzt) Text('Update angefordert', style: t.bodySmall?.copyWith(color: f.tertiary)) else OutlinedButton(onPressed: () => _aktualisieren(a), child: const Text('Jetzt')),
            ]),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              if (a.gesperrt)
                TextButton(onPressed: () => _entfernen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text('Entfernen'))
              else ...[
                TextButton(onPressed: () => _neuerCode(a), child: const Text('Neuer Code')),
                TextButton(onPressed: () => _sperren(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text('Sperren')),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final liste = _liste;
    if (_fehler != null) return ListView(padding: const EdgeInsets.all(16), children: [TkNurTechnikFehler(fehler: _fehler!, nochmals: _laden)]);
    if (liste == null) return const LadeAnzeige();
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        _abbilderKarte(context),
        const SizedBox(height: 12),
        Text('Angemeldete und wartende Access Points', style: t.titleMedium),
        const SizedBox(height: 6),
        if (liste.isEmpty) Text('Noch keine Access Points.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final a in liste) _karte(context, a),
        const SizedBox(height: 16),
        Text('Neuen Access Point anlegen', style: t.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 260,
            child: TextField(key: const ValueKey('ap-name'), controller: _name, maxLength: 60, decoration: const InputDecoration(labelText: 'Name', hintText: 'z. B. Keller Haus 9', border: _rahmen, isDense: true, counterText: '')),
          ),
          SizedBox(
            width: 320,
            child: DropdownButtonFormField<String>(
              key: const ValueKey('ap-modus'),
              initialValue: _modus,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Betriebsart', border: _rahmen, isDense: true),
              items: [for (final e in tkApModusWahl.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _modus = v ?? _modus),
            ),
          ),
          if (_modus == 'siedlung')
            SizedBox(
              width: 220,
              child: TextField(key: const ValueKey('ap-anschluss'), controller: _anschluss, maxLength: 15, autocorrect: false, decoration: const InputDecoration(labelText: 'Anschluss mit den VLANs', border: _rahmen, isDense: true, counterText: '')),
            ),
          FilledButton(onPressed: _legtAn ? null : _anlegen, child: const Text('Anlegen und Code zeigen')),
        ]),
        if (_eingabe != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_eingabe!, style: TextStyle(color: f.error))),
        const SizedBox(height: 8),
        Text('Ein angemeldeter Access Point kennt alle WLAN-Passwörter seiner Netze. Geht er verloren: sofort sperren – und die Passwörter in UniFi ändern, denn die bisherigen bleiben gültig.',
            style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
      ]),
    );
  }
}

/// Reiter «WLAN-Passwörter» der Technik (wlan.html, «Alle WLAN-Passwörter (Admin)»): alle Haus-Passwörter und
/// die privaten Netze. Geholt wird erst auf ausdrücklichen Tipp – der Server hält jedes Ansehen im Protokoll fest.
/// Die Liste steht hinter dem Schirmschutz und nur im Zustand der Seite: beim Verlassen des Reiters ist sie weg.
class TkWlanAlleSeite extends StatefulWidget {
  const TkWlanAlleSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<TkWlanAlleSeite> createState() => _TkWlanAlleSeiteState();
}

class _TkWlanAlleSeiteState extends State<TkWlanAlleSeite> {
  List<TkWlanPasswort>? _liste;
  Object? _fehler;
  bool _laedt = false;

  Future<void> _zeigen() async {
    setState(() {
      _laedt = true;
      _fehler = null;
    });
    try {
      final l = await widget.api.tkWlanAlle();
      if (mounted) setState(() => _liste = l);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
    if (mounted) setState(() => _laedt = false);
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final liste = _liste;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Alle WLAN-Passwörter (Admin)', style: t.titleMedium),
      const SizedBox(height: 4),
      Text('Alle Haus-Passwörter und die privaten Netze der Bewohner. Das Ansehen steht im Protokoll (auch mit der Karte).', style: t.bodySmall),
      const SizedBox(height: 10),
      if (liste == null)
        Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _laedt ? null : _zeigen, child: Text(_laedt ? 'Lädt…' : 'Alle Passwörter anzeigen')))
      else
        Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => setState(() => _liste = null), icon: const Icon(Icons.visibility_off_outlined), label: const Text('Verbergen'))),
      if (_fehler != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Hinweis(_fehler is KeineBerechtigung ? 'Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.' : 'Nicht ladbar: ${tkFehlerText(_fehler!)}', art: HinweisArt.fehler),
        ),
      if (liste != null) ...[
        const SizedBox(height: 10),
        if (liste.isEmpty) Text('Keine Passwörter hinterlegt.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        Geheim(
          schutz: widget.dienste.schutz,
          kind: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, p) in liste.indexed)
              Container(
                key: ValueKey('wlanpw-$i'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                foregroundDecoration: BoxDecoration(border: Border(bottom: BorderSide(color: f.outlineVariant))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.netz, style: t.titleSmall),
                      Text('VLAN ${p.vlan}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                      SelectableText(p.passwort, style: _fest.merge(t.bodyMedium)),
                    ]),
                  ),
                  IconButton(
                    tooltip: 'Passwort kopieren',
                    icon: const Icon(Icons.copy_outlined),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: p.passwort));
                      if (context.mounted) zeigeMeldung(context, 'Passwort kopiert.');
                    },
                  ),
                ]),
              ),
          ]),
        ),
      ],
    ]);
  }
}
