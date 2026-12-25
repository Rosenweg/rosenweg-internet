// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_web.dart';
import '../texte.dart';
import 'technik_formular.dart';
import 'technik_senden.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Rueckfrage mit den Folgen, dann ausfuehren. `gefragt` = der Server wurde gefragt (auch bei einem
/// Fehler; der Aufrufer laedt neu), `erledigt` = ohne Fehler ausgefuehrt.
Future<({bool gefragt, bool erledigt})> _webAktion(
  BuildContext context, {
  required String titel,
  required String zusammenfassung,
  required List<String> folgen,
  required Future<void> Function() aktion,
  required String ja,
  bool gefaehrlich = true,
}) async {
  var erledigt = false;
  try {
    final r = await heikleAktion<bool>(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, ja: ja, gefaehrlich: gefaehrlich, aktion: (_) async {
      await aktion();
      return true;
    });
    if (r.abgebrochen) return (gefragt: false, erledigt: false);
    erledigt = r.erledigt;
  } catch (e) {
    if (context.mounted) tkZeigeFehler(context, e);
  }
  return (gefragt: true, erledigt: erledigt);
}

/// «Bewilligen» einer eigenen Webadresse (Reverse-Proxy): Rueckfrage der Seite, dann schaltet der Edge sie ein.
/// true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkWebadresseBewilligen(BuildContext context, IspApi api, TkRoute r) async => (await _webAktion(context,
        titel: 'Webadresse bewilligen?',
        zusammenfassung: '${r.hostname} › ${r.backendUrl}',
        folgen: [
          'Die Webadresse wird bewilligt und eingeschaltet: Der Edge leitet ${r.hostname} ab sofort an dieses Ziel (Backend).',
          if (!r.anmeldung && r.protokoll == 'http') 'Ohne Anmeldung am Edge ist das Ziel für alle erreichbar, die die Webadresse aufrufen.',
        ],
        ja: Tun.bewilligen,
        gefaehrlich: false,
        aktion: () => api.tkRouteGenehmigen(r.id)))
    .gefragt;

/// «Bewilligen» einer Weiterleitung (Umleitung): Rueckfrage der Seite; hat der Server die Bewilligung
/// nicht uebernommen, sagt die Funktion das. true = der Server wurde gefragt, der Aufrufer laedt neu.
/// Mit [neuLaden] laedt die Funktion selbst, bevor sie das meldet – der Aufrufer laedt dann nicht nochmals.
Future<bool> tkWeiterleitungBewilligen(BuildContext context, IspApi api, TkUmleitung u, {Future<void> Function()? neuLaden}) async {
  String? stand;
  final r = await _webAktion(context,
      titel: 'Weiterleitung bewilligen?',
      zusammenfassung: '${u.quelle} › ${u.ziel}',
      folgen: ['Die Weiterleitung wird bewilligt und eingeschaltet: Aufrufe von ${u.quelle} landen ab sofort beim Ziel.'],
      ja: Tun.bewilligen,
      gefaehrlich: false,
      aktion: () async => stand = await api.tkUmleitungGenehmigen(u.id));
  if (!r.gefragt) return false;
  if (context.mounted) await neuLaden?.call();
  // Traefik nimmt nur 'approved' – sagen, wenn der Server die Freigabe nicht uebernommen hat (wie im Web)
  if (r.erledigt && context.mounted && stand != null && stand != 'approved') {
    zeigeMeldung(context, 'Der Server hat die Bewilligung noch nicht übernommen (Stand: ${tkFreigabeText(stand) ?? stand}).', fehler: true);
  }
  return true;
}

/// Reiter «Routing» der Technik: Reverse-Proxy-Routen und Umleitungen aller – genehmigen (schaltet
/// sie am Edge aktiv), bearbeiten, loeschen, direkt anlegen. Eine Route stellt ihr Backend ins Netz;
/// darum fragt alles, was aktiv schaltet oder entfernt, vorher nach.
class TkWebSeite extends StatefulWidget {
  const TkWebSeite({super.key, required this.api, required this.fehlerAnzeige});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  @override
  State<TkWebSeite> createState() => _TkWebSeiteState();
}

class _TkWebSeiteState extends State<TkWebSeite> {
  List<TkRoute>? _routen;
  List<TkUmleitung> _umleitungen = const [];
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.tkWeb();
      if (!mounted) return;
      setState(() {
        _routen = d.routen;
        _umleitungen = d.umleitungen;
      });
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden. true = ausgefuehrt.
  Future<bool> _aktion({
    required String titel,
    required String zusammenfassung,
    required List<String> folgen,
    required Future<void> Function() aktion,
    required String ja,
    bool gefaehrlich = true,
  }) async {
    final r = await _webAktion(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, aktion: aktion, ja: ja, gefaehrlich: gefaehrlich);
    if (!r.gefragt) return false;
    if (mounted) await _laden();
    return r.erledigt;
  }

  Future<void> _routeDialog([TkRoute? r]) async {
    final formular = GlobalKey<_RouteFormularState>();
    final ok = await zeigeFormularDialog(
      context,
      titel: mitFachImmer(r == null ? 'Webadresse anlegen' : 'Webadresse bearbeiten', Wort.webadresseFach),
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        try {
          await tkSenden(context, () => widget.api.tkRouteSpeichern(r?.id, s.felder));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _RouteFormular(key: formular, route: r),
    );
    if (ok == true) await _laden();
  }

  Future<void> _umleitungDialog() async {
    final formular = GlobalKey<_UmleitungFormularState>();
    final ok = await zeigeFormularDialog(
      context,
      titel: mitFachImmer(Wort.umleitung, Wort.umleitungFach),
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        try {
          await tkSenden(context, () => widget.api.tkUmleitungAnlegen(s.felder));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _UmleitungFormular(key: formular),
    );
    if (ok == true) await _laden();
  }

  Future<void> _routeGenehmigen(TkRoute r) async {
    if (await tkWebadresseBewilligen(context, widget.api, r) && mounted) await _laden();
  }

  Future<void> _routeLoeschen(TkRoute r) => _aktion(
      titel: 'Webadresse löschen?',
      zusammenfassung: '${r.hostname} › ${r.backendUrl}',
      folgen: [
        if (r.aktiv && !r.wartet) 'Sie ist aktiv: ${r.hostname} ist danach über den Edge nicht mehr erreichbar.' else 'Der Eintrag verschwindet auch bei ${r.besitzer ?? 'der Person'}.',
      ],
      ja: Tun.loeschen,
      aktion: () => widget.api.tkRouteLoeschen(r.id));

  Future<void> _umleitungGenehmigen(TkUmleitung u) => tkWeiterleitungBewilligen(context, widget.api, u, neuLaden: _laden);

  Future<void> _umleitungLoeschen(TkUmleitung u) => _aktion(
      titel: 'Weiterleitung löschen?',
      zusammenfassung: '${u.quelle} › ${u.ziel}',
      folgen: [if (u.aktiv && !u.wartet) 'Sie ist aktiv: Aufrufe von ${u.quelle} werden danach nicht mehr weitergeleitet.' else 'Der Eintrag verschwindet auch bei ${u.besitzer ?? 'der Person'}.'],
      ja: Tun.loeschen,
      aktion: () => widget.api.tkUmleitungLoeschen(u.id));

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final routen = _routen;
    if (routen == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _routeDialog, icon: const Icon(Icons.add), label: const Text('Webadresse anlegen')),
            FilledButton.tonalIcon(onPressed: _umleitungDialog, icon: const Icon(Icons.add), label: const Text('Weiterleitung anlegen')),
          ]),
        ),
        const SizedBox(height: 8),
        if (routen.isEmpty && _umleitungen.isEmpty) Text('Noch keine Webadressen oder Weiterleitungen erfasst.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final r in routen)
          Card(
            key: ValueKey('route-${r.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SelectableText(r.hostname, style: _fest.merge(t.titleSmall)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  StatusSchild(r.protokollKurz, art: StatusArt.info),
                  if (r.entryPoint != null) StatusSchild(r.entryPoint!),
                  if (r.ssl) const StatusSchild('TLS', art: StatusArt.gut),
                  if (r.anmeldung) const StatusSchild('mit Anmeldung', art: StatusArt.info),
                  if (!r.aktiv) const StatusSchild('aus', art: StatusArt.schlecht),
                  if (r.wartet) StatusSchild(tkFreigabeText(r.status)!, art: StatusArt.warn),
                ]),
                const SizedBox(height: 4),
                SelectableText('› ${r.backendUrl}', style: _fest.merge(t.bodySmall)),
                Text([r.besitzer ?? 'System', ?r.wohnung, if (r.rate != null) '${r.rate}/min'].join(' · '), style: grau),
                if (r.grund != null && r.wartet) Text(r.grund!, style: grau?.copyWith(fontStyle: FontStyle.italic)),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                    if (r.wartet) FilledButton.tonal(onPressed: () => _routeGenehmigen(r), child: const Text(Tun.bewilligen)),
                    TextButton(onPressed: () => _routeDialog(r), child: const Text('Bearbeiten')),
                    TextButton(onPressed: () => _routeLoeschen(r), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
                  ]),
                ),
              ]),
            ),
          ),
        for (final u in _umleitungen)
          Card(
            key: ValueKey('umleitung-${u.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SelectableText('${u.quelle} › ${u.ziel}', style: _fest.merge(t.bodyMedium)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  StatusSchild(mitFachImmer('Weiterleitung', Wort.umleitungFach), art: StatusArt.info),
                  StatusSchild('${u.code}'),
                  if (u.pfadErhalten) const StatusSchild('Pfad bleibt', art: StatusArt.info),
                  if (!u.aktiv) const StatusSchild('aus', art: StatusArt.schlecht),
                  if (u.wartet) StatusSchild(tkFreigabeText(u.status)!, art: StatusArt.warn),
                ]),
                const SizedBox(height: 4),
                Text([u.besitzer ?? 'System', ?u.wohnung].join(' · '), style: grau),
                if (u.grund != null && u.wartet) Text(u.grund!, style: grau?.copyWith(fontStyle: FontStyle.italic)),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                    if (u.wartet) FilledButton.tonal(onPressed: () => _umleitungGenehmigen(u), child: const Text(Tun.bewilligen)),
                    TextButton(onPressed: () => _umleitungLoeschen(u), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Felder einer Route, wie im Web. TCP-Protokolle kennen weder die Anmeldung am Edge noch Strip-Prefix.
class _RouteFormular extends StatefulWidget {
  const _RouteFormular({super.key, this.route});
  final TkRoute? route;

  @override
  State<_RouteFormular> createState() => _RouteFormularState();
}

class _RouteFormularState extends State<_RouteFormular> {
  late final TkRoute? _alt = widget.route;
  late String _protokoll = _alt?.protokoll ?? 'http';
  late String _entryPoint = _alt?.entryPoint ?? '';
  late String _resolver = _alt?.resolver ?? 'cf';
  late bool _ssl = _alt?.ssl ?? true;
  late bool _aktiv = _alt?.aktiv ?? true;
  late bool _hostErhalten = _alt?.hostErhalten ?? true;
  late bool _anmeldung = _alt?.anmeldung ?? false;
  late final _host = TextEditingController(text: _alt?.hostname ?? '');
  late final _backend = TextEditingController(text: _alt?.backendUrl ?? '');
  late final _besitzer = TextEditingController(text: _alt?.besitzer ?? '');
  late final _timeout = TextEditingController(text: '${_alt?.timeout ?? 0}');
  late final _strip = TextEditingController(text: _alt?.stripPrefix ?? '');
  late final _rate = TextEditingController(text: '${_alt?.rate ?? ''}');
  late final _notizen = TextEditingController(text: _alt?.notizen ?? '');

  bool get _http => _protokoll == 'http';

  @override
  void initState() {
    super.initState();
    _protokollGewaehlt(_protokoll);
  }

  @override
  void dispose() {
    for (final c in [_host, _backend, _besitzer, _timeout, _strip, _rate, _notizen]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Wie im Web: HTTP ohne EntryPoint nimmt websecure; TCP schaltet Anmeldung und Strip-Prefix ab.
  void _protokollGewaehlt(String p) {
    _protokoll = p;
    if (p == 'http' && _entryPoint.isEmpty) _entryPoint = 'websecure';
    if (p != 'http') {
      _anmeldung = false;
      _strip.text = '';
    }
  }

  String? pruefen() => _host.text.trim().isEmpty || _backend.text.trim().isEmpty ? 'Webadresse und Ziel sind Pflicht.' : null;

  Map<String, dynamic> get felder {
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final rate = int.tryParse(_rate.text.trim()) ?? 0;
    return {
      'protocol': _protokoll,
      'entry_point': _entryPoint.isEmpty ? null : _entryPoint,
      'hostname': _host.text.trim(),
      'backend_url': _backend.text.trim(),
      'owner_email': text(_besitzer),
      'ssl': _ssl,
      'auth_required': _anmeldung,
      'active': _aktiv,
      'preserve_host': _hostErhalten,
      'cert_resolver': _resolver.isEmpty ? null : _resolver,
      'read_timeout_s': int.tryParse(_timeout.text.trim()) ?? 0,
      'strip_prefix': text(_strip),
      'rate_limit_per_min': rate == 0 ? null : rate,
      'notizen': _notizen.text.isEmpty ? null : _notizen.text,
    };
  }

  @override
  Widget build(BuildContext context) {
    Widget haken(String titel, bool wert, ValueChanged<bool>? aendern) => CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: wert,
          onChanged: aendern == null ? null : (v) => aendern(v ?? false),
          title: Text(titel),
        );
    // Pflicht oben: Adresse, Ziel, Protokoll. Der Rest hat Vorgaben, die meistens stimmen.
    final a = _alt;
    final abweichend = a != null &&
        ((a.entryPoint ?? '').isNotEmpty || !a.ssl || !a.hostErhalten || a.anmeldung || a.resolver != 'cf' || a.timeout != 0 || (a.stripPrefix ?? '').isNotEmpty || a.rate != null || (a.notizen ?? '').isNotEmpty);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        key: const ValueKey('rp-host'),
        controller: _host,
        autocorrect: false,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(labelText: 'Webadresse (Hostname) *', hintText: 'tool.rosenweg4303.ch', border: _rahmen),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rp-be'),
        controller: _backend,
        autocorrect: false,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(labelText: 'Ziel (Backend-URL) *', helperText: 'HTTP: http://1.2.3.4:8080 · TCP: 1.2.3.4:993', border: _rahmen),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('rp-proto'),
        initialValue: _protokoll,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Protokoll', border: _rahmen),
        items: [for (final e in tkRouteProtokolle.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() => _protokollGewaehlt(v ?? 'http')),
      ),
      haken('aktiv', _aktiv, (v) => setState(() => _aktiv = v)),
      TkWeitereAngaben(
        offen: abweichend,
        hinweis: 'Eingang, Besitzer, Zertifikat, Anmeldung, Grenzen, Notizen',
        kinder: [
          const SizedBox(height: 4),
      DropdownButtonFormField<String>(
        // der EntryPoint folgt dem Protokoll (HTTP ohne Wahl = websecure)
        key: ValueKey('rp-ep-$_entryPoint'),
        initialValue: tkRouteEntryPoints.containsKey(_entryPoint) ? _entryPoint : '',
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Eingang (EntryPoint)', border: _rahmen),
        items: [for (final e in tkRouteEntryPoints.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => setState(() => _entryPoint = v ?? ''),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rp-owner'),
        controller: _besitzer,
        autocorrect: false,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(labelText: 'E-Mail der Person, der sie gehört', helperText: 'leer = ich', border: _rahmen),
      ),
      haken('SSL/TLS', _ssl, (v) => setState(() => _ssl = v)),
      haken('Host-Header beibehalten', _hostErhalten, (v) => setState(() => _hostErhalten = v)),
      haken('Anmeldung mit dem Rosenweg-Konto (authentik, nur HTTP)', _anmeldung, _http ? (v) => setState(() => _anmeldung = v) : null),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        key: const ValueKey('rp-resolver'),
        initialValue: tkRouteResolver.containsKey(_resolver) ? _resolver : 'cf',
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Zertifikat (SSL-Resolver)', border: _rahmen),
        items: [for (final e in tkRouteResolver.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => setState(() => _resolver = v ?? ''),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rp-timeout'),
        controller: _timeout,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Wartezeit beim Lesen in Sekunden (Read-Timeout, 0 = Stream)', border: _rahmen),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rp-strip'),
        controller: _strip,
        enabled: _http,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Pfad-Anfang abschneiden (Strip-Prefix)', helperText: 'optional, z. B. /api (nur HTTP)', border: _rahmen),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('rp-rate'),
        controller: _rate,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Höchstens Anfragen je Minute (Rate-Limit)', border: _rahmen),
      ),
      const SizedBox(height: 12),
      TextField(key: const ValueKey('rp-notiz'), controller: _notizen, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notizen', border: _rahmen)),
        ],
      ),
    ]);
  }
}

class _UmleitungFormular extends StatefulWidget {
  const _UmleitungFormular({super.key});

  @override
  State<_UmleitungFormular> createState() => _UmleitungFormularState();
}

class _UmleitungFormularState extends State<_UmleitungFormular> {
  final _host = TextEditingController();
  final _pfad = TextEditingController(text: '/');
  final _ziel = TextEditingController();
  final _besitzer = TextEditingController();
  int _code = 301;
  bool _pfadErhalten = false;

  @override
  void dispose() {
    for (final c in [_host, _pfad, _ziel, _besitzer]) {
      c.dispose();
    }
    super.dispose();
  }

  String? pruefen() => _host.text.trim().isEmpty || _ziel.text.trim().isEmpty ? 'Alte Webadresse und neue Adresse sind Pflicht.' : null;

  Map<String, dynamic> get felder => {
        'source_host': _host.text.trim(),
        'source_path': _pfad.text.trim().isEmpty ? '/' : _pfad.text.trim(),
        'target_url': _ziel.text.trim(),
        'http_code': _code,
        'preserve_path': _pfadErhalten,
        'owner_email': _besitzer.text.trim().isEmpty ? null : _besitzer.text.trim(),
      };

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          key: const ValueKey('rd-host'),
          controller: _host,
          autocorrect: false,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Alte Webadresse (Source-Host) *', hintText: 'alt.rosenweg4303.ch', border: _rahmen),
        ),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('rd-path'), controller: _pfad, autocorrect: false, decoration: const InputDecoration(labelText: 'Pfad (Source-Path)', border: _rahmen)),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('rd-target'),
          controller: _ziel,
          autocorrect: false,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Neue Adresse (Target-URL) *', hintText: 'https://www.rosenweg4303.ch/neu', border: _rahmen),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: const ValueKey('rd-code'),
          initialValue: _code,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Dauer (HTTP-Code)', border: _rahmen),
          items: [for (final e in tkUmleitungCodes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _code = v ?? 301),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: _pfadErhalten,
          onChanged: (v) => setState(() => _pfadErhalten = v ?? false),
          title: const Text('Pfad beibehalten'),
        ),
        TextField(
          key: const ValueKey('rd-owner'),
          controller: _besitzer,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'E-Mail der Person, der sie gehört', helperText: 'leer = ich', border: _rahmen),
        ),
      ]);
}
