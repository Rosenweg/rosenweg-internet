// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_berichte.dart' show tkTagEingabe, tkTagLesen, tkZeitGenau;
import '../daten_technik_netz.dart';
import '../daten_technik_ports.dart' show tkFehlerText;
import '../dienste.dart';
import '../texte.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Fehler der drei Admin-Seiten: Der Server verlangt Admin-Rechte (403 «Admin-Rechte erforderlich»).
class _AdminFehler extends StatelessWidget {
  const _AdminFehler({required this.fehler, required this.nochmals});
  final Object fehler;
  final VoidCallback nochmals;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Hinweis(fehler is KeineBerechtigung ? 'Keine Berechtigung: Dieser Bereich braucht Admin-Rechte. (${tkFehlerText(fehler)})' : 'Das liess sich nicht laden (${tkFehlerText(fehler)}).', art: HinweisArt.fehler),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: nochmals, icon: const Icon(Icons.refresh), label: const Text('Nochmals versuchen')),
      ]);
}

Widget _kachel(BuildContext context, String key, String wert, String titel, {Color? farbe}) {
  final f = Theme.of(context).colorScheme;
  final t = Theme.of(context).textTheme;
  return Container(
    key: ValueKey(key),
    width: 150,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(10)),
    child: Column(children: [
      Text(wert, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.bold, color: farbe)),
      Text(titel, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant), textAlign: TextAlign.center),
    ]),
  );
}

/// Reiter «Verbindungsnachweis» (verbindungen.html, FPÜV): Wer war wann mit welchem Gerät verbunden?
/// Nichts wird aufbewahrt; der Bildschirm ist geschützt, solange die Seite offen ist.
class TkVerbindungenSeite extends StatefulWidget {
  const TkVerbindungenSeite({super.key, required this.api, required this.dienste, this.heute});
  final IspApi api;
  final Dienste dienste;

  /// Für Tests: der heutige Tag.
  final DateTime? heute;

  @override
  State<TkVerbindungenSeite> createState() => _TkVerbindungenSeiteState();
}

class _TkVerbindungenSeiteState extends State<TkVerbindungenSeite> {
  final _von = TextEditingController();
  final _bis = TextEditingController();
  final _mac = TextEditingController();
  String _netz = '';
  List<TkNetzStand> _netze = const [];
  List<TkVerbindung>? _zeilen;
  TkVerbindungFilter _filter = const TkVerbindungFilter();
  Object? _fehler;
  String? _eingabe;
  bool _laedt = false;
  int _lauf = 0;

  DateTime get _heute => widget.heute ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    // Wie im Web: die letzten sieben Tage, sofort suchen
    final h = _heute;
    _bis.text = tkTagEingabe(h);
    _von.text = tkTagEingabe(DateTime(h.year, h.month, h.day - 7));
    _netzeLaden();
    _suchen();
  }

  @override
  void dispose() {
    for (final c in [_von, _bis, _mac]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Die Auswahl der Netze; ein Fehler hier zeigt sich bei der Suche selbst.
  Future<void> _netzeLaden() async {
    try {
      final u = await widget.api.tkNetzUebersicht();
      if (mounted) setState(() => _netze = [for (final n in u.netze) if (n.netz.isNotEmpty) n]);
    } catch (_) {}
  }

  Future<void> _suchen() async {
    final von = tkTagLesen(_von.text);
    final bis = tkTagLesen(_bis.text);
    if ((_von.text.trim().isNotEmpty && von == null) || (_bis.text.trim().isNotEmpty && bis == null)) {
      setState(() => _eingabe = 'Von und Bis als TT.MM.JJJJ angeben (oder leer lassen).');
      return;
    }
    final filter = TkVerbindungFilter(von: von, bis: bis, mac: _mac.text, netz: _netz);
    final lauf = ++_lauf;
    setState(() {
      _eingabe = null;
      _fehler = null;
      _laedt = true;
    });
    try {
      final r = await widget.api.tkVerbindungen(filter);
      if (!mounted || lauf != _lauf) return;
      setState(() {
        _filter = filter;
        _zeilen = r.eintraege;
        _laedt = false;
      });
    } catch (e) {
      if (!mounted || lauf != _lauf) return;
      setState(() {
        _zeilen = null;
        _fehler = e;
        _laedt = false;
      });
    }
  }

  Future<void> _tagWaehlen(TextEditingController c) async {
    final h = _heute;
    final start = tkTagLesen(c.text) ?? h;
    final erster = DateTime(2024);
    final tag = await showDatePicker(context: context, initialDate: start.isBefore(erster) || start.isAfter(h) ? h : start, firstDate: erster, lastDate: h);
    if (tag != null && mounted) setState(() => c.text = tkTagEingabe(tag));
  }

  Widget _tag(String key, TextEditingController c, String label) => SizedBox(
        width: 190,
        child: TextField(
          key: ValueKey(key),
          controller: c,
          autocorrect: false,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(labelText: label, hintText: 'TT.MM.JJJJ', border: _rahmen, isDense: true, suffixIcon: IconButton(tooltip: '$label wählen', onPressed: () => _tagWaehlen(c), icon: const Icon(Icons.event_outlined))),
          onSubmitted: (_) => _suchen(),
        ),
      );

  StatusArt _art(String art) => switch (art) {
        'connect' => StatusArt.gut,
        'disconnect' => StatusArt.schlecht,
        'dhcp' => StatusArt.info,
        _ => StatusArt.grau,
      };

  /// Spalten des Exports wie die CSV-Datei im Web.
  static final _spalten = <TabellenSpalte<TkVerbindung>>[
    TabellenSpalte('Zeitpunkt', (e) => e.zeit, breite: 2),
    TabellenSpalte('Event', (e) => e.art),
    TabellenSpalte('MAC', (e) => e.mac, breite: 2),
    TabellenSpalte('IP', (e) => e.ip, breite: 2),
    TabellenSpalte('Hostname', (e) => e.hostname, breite: 2),
    TabellenSpalte('Netzwerk', (e) => e.netz, breite: 2),
    TabellenSpalte('VLAN', (e) => e.vlan),
    TabellenSpalte('AP', (e) => e.ap, breite: 2),
    TabellenSpalte('Kabel', (e) => e.kabel ? 'Ja' : 'Nein'),
  ];

  Widget _zeile(BuildContext context, int i, TkVerbindung e) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final klein = _fest.merge(t.bodySmall);
    return Container(
      key: ValueKey('vb-$i'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      foregroundDecoration: BoxDecoration(border: Border(bottom: BorderSide(color: f.outlineVariant))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(tkZeitGenau(e.zeit), style: klein),
          StatusSchild(e.art.isEmpty ? '?' : e.art, art: _art(e.art)),
          if (e.netz.isNotEmpty) Text(e.netz, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
          if (e.apText.isNotEmpty) Text(e.apText, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        ]),
        Wrap(spacing: 12, runSpacing: 2, children: [
          Text(e.mac, style: klein),
          if (e.ip.isNotEmpty) Text(e.ip, style: klein),
          if (e.hostname.isNotEmpty) Text(e.hostname, style: t.bodySmall),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final zeilen = _zeilen;
    final kopf = <Widget>[
      Text('Verbindungsnachweis (FPÜV)', style: t.titleMedium),
      const SizedBox(height: 4),
      Text('Wer war wann mit welchem Gerät verbunden? Die App bewahrt davon nichts auf.', style: t.bodySmall),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _tag('vb-von', _von, 'Von'),
        _tag('vb-bis', _bis, 'Bis'),
        SizedBox(
          width: 220,
          child: TextField(
            key: const ValueKey('vb-mac'),
            controller: _mac,
            autocorrect: false,
            style: _fest,
            decoration: const InputDecoration(labelText: 'MAC-Adresse', hintText: 'aa:bb:cc:...', border: _rahmen, isDense: true),
            onSubmitted: (_) => _suchen(),
          ),
        ),
        SizedBox(
          width: 240,
          child: DropdownButtonFormField<String>(
            key: ValueKey('vb-netz-${_netze.map((n) => '${n.netz}:${n.clients}').join(',')}'),
            initialValue: _netz,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Netzwerk', border: _rahmen, isDense: true),
            items: [
              const DropdownMenuItem(value: '', child: Text('Alle')),
              for (final n in _netze) DropdownMenuItem(value: n.netz, child: Text('${n.netz} (${n.clients})', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _netz = v ?? ''),
          ),
        ),
        FilledButton.icon(onPressed: _laedt ? null : _suchen, icon: const Icon(Icons.search), label: Text(_laedt ? 'Sucht…' : 'Suchen')),
      ]),
      if (_eingabe != null) Padding(padding: const EdgeInsets.only(top: 8), child: Hinweis(_eingabe!, art: HinweisArt.warnung)),
      const SizedBox(height: 10),
      if (_fehler != null) _AdminFehler(fehler: _fehler!, nochmals: _suchen),
      if (zeilen != null)
        Row(children: [
          Expanded(child: Text('${zeilen.length} Einträge', key: const ValueKey('vb-anzahl'), style: t.bodySmall?.copyWith(color: f.onSurfaceVariant))),
          if (zeilen.isNotEmpty)
            ExportMenue<TkVerbindung>(
              titel: 'Verbindungsnachweis (FPÜV)',
              dateiname: _filter.dateiname,
              spalten: _spalten,
              eintraege: () => zeilen,
              querformat: true,
            ),
        ]),
      if (zeilen != null && zeilen.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('Keine Einträge gefunden.', style: TextStyle(color: f.onSurfaceVariant)))),
    ];
    // Bis 5000 Zeilen: nur bauen, was auf dem Bildschirm steht
    return Geheim(
      schutz: widget.dienste.schutz,
      kind: CustomScrollView(slivers: [
        SliverPadding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), sliver: SliverList.list(children: kopf)),
        if (zeilen != null && zeilen.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverList.builder(itemCount: zeilen.length, itemBuilder: (context, i) => _zeile(context, i, zeilen[i])),
          ),
      ]),
    );
  }
}

/// Reiter «DMARC» (dmarc.html): Berichte der Mail-Anbieter zu SPF, DKIM und DMARC.
class TkDmarcSeite extends StatefulWidget {
  const TkDmarcSeite({super.key, required this.api});
  final IspApi api;

  @override
  State<TkDmarcSeite> createState() => _TkDmarcSeiteState();
}

class _TkDmarcSeiteState extends State<TkDmarcSeite> {
  TkDmarc? _stand;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final s = await widget.api.tkDmarc();
      if (mounted) setState(() => _stand = s);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Widget _dns(BuildContext context, String titel, String wert) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('$titel:', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          SelectableText(wert, style: _fest.merge(Theme.of(context).textTheme.bodySmall)),
        ]),
      );

  StatusArt _ergebnis(String s) => s == 'pass' ? StatusArt.gut : StatusArt.schlecht;

  Widget _bericht(BuildContext context, int i, TkDmarcBericht r) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Card(
      key: ValueKey('dmarc-$i'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.org.isEmpty ? '?' : r.org, style: t.titleSmall),
                Text('${tkDmarcTag(r.beginn)} – ${tkDmarcTag(r.ende)} · Domain: ${r.domain}', style: grau),
                Text('Policy: p=${r.richtlinie} · DKIM=${r.dkim} · SPF=${r.spf}', style: grau),
              ]),
            ),
            StatusSchild(r.allesOk ? 'Alles OK' : 'Probleme', art: r.allesOk ? StatusArt.gut : StatusArt.schlecht),
          ]),
          for (final (n, z) in r.zeilen.indexed)
            Container(
              key: ValueKey('dmarc-$i-$n'),
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: f.outlineVariant))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  SelectableText(z.quellIp, style: _fest.merge(t.bodySmall)),
                  Text('Anzahl ${z.anzahl}', style: t.bodySmall),
                  StatusSchild('DKIM ${z.dkim}', art: _ergebnis(z.dkim)),
                  StatusSchild('SPF ${z.spf}', art: _ergebnis(z.spf)),
                  Text('Behandlung (Disposition): ${z.disposition}', style: t.bodySmall),
                ]),
                for (final d in z.details) Text(d, style: grau),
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
    final s = _stand;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(mitFachImmer('Mail-Berichte anderer Server', 'DMARC'), style: t.titleMedium),
      const SizedBox(height: 4),
      Text('Kommen unsere E-Mails bei anderen als echt an? Geprüft werden SPF, DKIM und DMARC.', style: t.bodySmall),
      const SizedBox(height: 10),
      if (_fehler != null) _AdminFehler(fehler: _fehler!, nochmals: _laden),
      if (s == null && _fehler == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Lade DMARC-Berichte…'))),
      if (s != null) ...[
        Wrap(spacing: 10, runSpacing: 10, children: [
          _kachel(context, 'dmarc-geprueft', '${s.geprueft}', 'E-Mails geprüft'),
          _kachel(context, 'dmarc-bestanden', '${s.bestanden}', 'Bestanden', farbe: Colors.green.shade700),
          _kachel(context, 'dmarc-fehl', '${s.fehlgeschlagen}', 'Fehlgeschlagen', farbe: f.error),
          _kachel(context, 'dmarc-berichte', '${s.berichte}', 'Reports'),
        ]),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('DNS-Einstellungen', style: t.titleSmall),
              _dns(context, 'SPF', 'v=spf1 include:_spf.mx.cloudflare.net include:spf.smtp2go.com ~all'),
              _dns(context, 'DMARC', 'p=quarantine; adkim=s; aspf=s'),
              _dns(context, 'DKIM', 'Cloudflare + SMTP2GO'),
            ]),
          ),
        ),
        if (s.liste.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('Keine DMARC-Berichte gefunden', style: TextStyle(color: f.onSurfaceVariant)))),
        for (final (i, r) in s.liste.indexed) _bericht(context, i, r),
      ],
    ]);
  }
}

/// Reiter «Netzwerk» (netzwerk.html): UniFi-Geräte, aktive Geräte je Netz und die Admin-Dienste.
class TkNetzwerkSeite extends StatefulWidget {
  const TkNetzwerkSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<TkNetzwerkSeite> createState() => _TkNetzwerkSeiteState();
}

class _TkNetzwerkSeiteState extends State<TkNetzwerkSeite> {
  TkNetzUebersicht? _stand;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final s = await widget.api.tkNetzUebersicht();
      if (mounted) setState(() => _stand = s);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _oeffnen(String adresse) async {
    final ok = await widget.dienste.oeffnen(Uri.parse(adresse));
    if (!ok && mounted) zeigeMeldung(context, 'Der Link liess sich nicht öffnen: $adresse');
  }

  /// Adressen aus dem Rosenweg-Netz (100.64.0.0/10) gehen nur im Haus oder per VPN – dazuschreiben,
  /// damit ein Link aus der Web-Version von unterwegs nicht wie eine Stoerung aussieht.
  static bool _nurIntern(String adresse) => RegExp(r'^https?://100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.').hasMatch(adresse);

  Widget _dienst(String key, IconData symbol, String titel, String text, String adresse) => Card(
        key: ValueKey(key),
        margin: EdgeInsets.zero,
        child: ListTile(leading: Icon(symbol), title: Text(titel), subtitle: Text('$text\n$adresse${_nurIntern(adresse) ? ' · nur im Haus oder per VPN' : ''}'), isThreeLine: true, trailing: const Icon(Icons.open_in_new), onTap: () => _oeffnen(adresse)),
      );

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final s = _stand;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Netzwerk', style: t.titleMedium),
      const SizedBox(height: 4),
      Text('UniFi-Geräte, verbundene Geräte und Dienste der Verwaltung', style: t.bodySmall),
      const SizedBox(height: 10),
      if (_fehler != null) _AdminFehler(fehler: _fehler!, nochmals: _laden),
      if (s == null && _fehler == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (s != null) ...[
        // Geräte, Access Points und Switches sind im Web feste Zahlen (es gibt noch keinen Endpunkt dafür)
        Wrap(spacing: 10, runSpacing: 10, children: [
          _kachel(context, 'netz-geraete', '14', 'Geräte'),
          _kachel(context, 'netz-clients', '${s.aktiv}', 'Clients'),
          _kachel(context, 'netz-aps', '6', 'Access Points'),
          _kachel(context, 'netz-switches', '6', 'Switches'),
        ]),
        const SizedBox(height: 16),
        Text('UniFi-Geräte', style: t.titleSmall),
        const SizedBox(height: 4),
        Text('Geräte-Details sind im UniFi Controller einsehbar (nur im Haus oder per VPN erreichbar).', style: t.bodySmall),
        Wrap(spacing: 8, children: [
          TextButton.icon(onPressed: () => _oeffnen('https://100.64.9.1'), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('UniFi Controller')),
          TextButton.icon(onPressed: () => _oeffnen('https://github.com/Rosenweg/Website/blob/main/docs/unifi.md'), icon: const Icon(Icons.description_outlined, size: 18), label: const Text('Technische Dokumentation (docs/unifi.md)')),
        ]),
        const SizedBox(height: 12),
        Text('Verbundene Geräte (Clients)', style: t.titleSmall),
        const SizedBox(height: 6),
        if (s.netze.isEmpty) Text('Lade verbundene Geräte…', style: TextStyle(color: f.onSurfaceVariant)),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (i, n) in s.netze.indexed)
            Container(
              key: ValueKey('netz-$i'),
              width: 220,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(10)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.netz.isEmpty ? '?' : n.netz, style: t.titleSmall),
                Text('${n.clients} Geräte · ${n.events} Ereignisse', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
              ]),
            ),
        ]),
        const SizedBox(height: 16),
        Text('Admin-Dienste', style: t.titleSmall),
        const SizedBox(height: 6),
        _dienst('netz-authentik', Icons.badge_outlined, 'Authentik SSO', 'Benutzer, Gruppen, OAuth2', 'https://authentik.rosenweg4303.ch'),
        const SizedBox(height: 8),
        _dienst('netz-proxmox', Icons.storage_outlined, 'Proxmox VE', 'Virtualisierung, Container', 'https://100.64.2.20:8006'),
        const SizedBox(height: 8),
        _dienst('netz-unifi', Icons.wifi_outlined, 'UniFi Controller', 'Netzwerk, WLAN, Firewall', 'https://100.64.9.1'),
      ],
    ]);
  }
}
