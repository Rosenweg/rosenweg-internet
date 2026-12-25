// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_web.dart';
import '../texte.dart';

const _fest = TextStyle(fontFamily: 'monospace');

/// Web-Routing: Reverse-Proxy (ein Name im Internet fuehrt zu einem Geraet im eigenen Netz)
/// und Umleitungen (ein Name leitet auf eine andere Adresse weiter), dazu die DNS-Pruefung.
/// Wie im Web: anlegen, pruefen, loeschen. Die Regeln prueft der Server; die App prueft
/// vorab dasselbe und zeigt seine Fehler.
class WebRoutingSeite extends StatefulWidget {
  const WebRoutingSeite({super.key, required this.api});
  final IspApi api;

  @override
  State<WebRoutingSeite> createState() => _WebRoutingSeiteState();
}

class _WebRoutingSeiteState extends State<WebRoutingSeite> {
  List<WebRoute>? _routen;
  List<Umleitung> _umleitungen = const [];
  DnsInfo _dns = const DnsInfo();
  Object? _fehler;

  /// Laufende Pruefung, als "r61" oder "u64" (sperrt den Knopf).
  String? _prueft;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      // Future.wait reicht den ersten Fehler so durch, wie die API ihn wirft (fuer fehlerText).
      final e = await Future.wait<Object>([widget.api.webRouten(), widget.api.umleitungen(), widget.api.dnsInfo()]);
      if (mounted) {
        setState(() {
          _routen = e[0] as List<WebRoute>;
          _umleitungen = e[1] as List<Umleitung>;
          _dns = e[2] as DnsInfo;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _routeNeu() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => WebRouteNeuSeite(api: widget.api, dns: _dns)));
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Die Webadresse ist angelegt. Sie geht, sobald das DNS stimmt und die Technik das Ziel bewilligt hat.');
  }

  Future<void> _umleitungNeu() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => UmleitungNeuSeite(api: widget.api)));
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Umleitung angelegt. Stimmt das DNS schon, ist sie sofort aktiv – sonst sobald es stimmt.');
  }

  Future<void> _routePruefen(WebRoute r) async {
    setState(() => _prueft = 'r${r.id}');
    try {
      final p = await widget.api.webRouteDnsPruefen(r.id);
      await _laden();
      if (!mounted) return;
      setState(() => _prueft = null);
      await showDialog<void>(context: context, builder: (_) => DnsDialog(pruefung: p, einrichten: () => widget.api.webRouteDnsEinrichten(r.id)));
      if (mounted) await _laden();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    } finally {
      if (mounted) setState(() => _prueft = null);
    }
  }

  Future<void> _umleitungPruefen(Umleitung u) async {
    setState(() => _prueft = 'u${u.id}');
    try {
      final p = await widget.api.umleitungDnsPruefen(u.id);
      await _laden();
      if (!mounted) return;
      setState(() => _prueft = null);
      await showDialog<void>(context: context, builder: (_) => DnsDialog(pruefung: p));
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    } finally {
      if (mounted) setState(() => _prueft = null);
    }
  }

  Future<void> _routeLoeschen(WebRoute r) async {
    final ja = await frage(context, 'Route löschen?',
        '„${r.hostname}“ ${r.status == 'approved' ? 'führt danach nicht mehr zu deinem Gerät.' : 'wird gelöscht.'}',
        ja: 'Löschen', gefaehrlich: true);
    if (!ja || !mounted) return;
    try {
      await widget.api.webRouteLoeschen(r.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
  }

  Future<void> _umleitungLoeschen(Umleitung u) async {
    final ja = await frage(context, 'Umleitung löschen?',
        '„${u.quelle}“ ${u.status == 'approved' ? 'leitet danach nicht mehr weiter.' : 'wird gelöscht.'}',
        ja: 'Löschen', gefaehrlich: true);
    if (!ja || !mounted) return;
    try {
      await widget.api.umleitungLoeschen(u.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
  }

  Widget _inhalt(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final routen = _routen;
    if (routen == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Erklaerung('Eigene Webadresse: Ein Name im Internet (z. B. cloud.beispiel.ch) zeigt auf ein Gerät in deinem Netz. '
            'Weiterleiten: Ein Name schickt den Browser zu einer anderen Adresse.'),
        const SizedBox(height: 16),
        DnsAnleitung(dns: _dns),
        const SizedBox(height: 16),
        Abschnitt(
          titel: mitFach(Wort.webadresseAufGeraet, Wort.webadresseFach),
          symbol: Icons.dns_outlined,
          erklaerung: 'Rosenweg holt den Inhalt von deinem Gerät oder Server und liefert ihn unter deinem Namen aus. '
              'Die Verschlüsselung (https) und auf Wunsch die Anmeldung übernimmt Rosenweg; dein Gerät muss dafür nicht selbst aus dem Internet erreichbar sein. '
              'Eine neue Webadresse geht erst, wenn das DNS stimmt und die Technik das Ziel bewilligt hat.',
          kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (routen.isEmpty) Text('Noch keine eigene Webadresse.', style: TextStyle(color: f.onSurfaceVariant)),
            for (final r in routen)
              _RouteKarte(
                key: ValueKey('route-${r.id}'),
                route: r,
                prueft: _prueft == 'r${r.id}',
                pruefen: () => _routePruefen(r),
                loeschen: () => _routeLoeschen(r),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _routeNeu, icon: const Icon(Icons.add), label: const Text('Webadresse anlegen')),
          ]),
        ),
        const SizedBox(height: 16),
        Abschnitt(
          titel: 'Umleitungen',
          symbol: Icons.turn_right,
          erklaerung: 'Der Browser bekommt nur die Antwort „bitte dort weiter“ und geht selbst zur neuen Adresse; in der Adresszeile steht danach das Ziel. '
              'Gut für einen Umzug auf einen neuen Namen oder für kurze Links.',
          kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_umleitungen.isEmpty) Text('Noch keine Umleitungen.', style: TextStyle(color: f.onSurfaceVariant)),
            for (final u in _umleitungen)
              _UmleitungKarte(
                key: ValueKey('umleitung-${u.id}'),
                umleitung: u,
                prueft: _prueft == 'u${u.id}',
                pruefen: () => _umleitungPruefen(u),
                loeschen: () => _umleitungLoeschen(u),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _umleitungNeu, icon: const Icon(Icons.add), label: const Text('Umleitung anlegen')),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Web-Routing')),
        body: RosenwegInhalt(child: _inhalt(context)),
      );
}

/// Farbe zum Stand der Freigabe (gleich fuer Routen, Umleitungen und Mail-Relays).
Color freigabeFarbe(BuildContext context, String status) {
  final f = Theme.of(context).colorScheme;
  return switch (status) { 'approved' => Colors.green.shade700, 'rejected' => f.error, _ => f.tertiary };
}

/// Was beim Anbieter der Domain einzutragen ist, damit ein Name zu Rosenweg fuehrt.
class DnsAnleitung extends StatelessWidget {
  const DnsAnleitung({super.key, required this.dns});
  final DnsInfo dns;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final ziel = dns.cnameTarget;
    final a = dns.a, aaaa = dns.aaaa;
    return Abschnitt(
      titel: 'DNS-Eintrag bei deinem Anbieter',
      symbol: Icons.menu_book_outlined,
      erklaerung: 'Das DNS ist das Adressbuch des Internets: Dort steht, wohin ein Name führt. '
          'Den Eintrag machst du bei dem Anbieter, bei dem deine Domain liegt.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (ziel != null) ...[
          const Text('Empfohlen: CNAME auf'),
          SelectableText(ziel, style: _fest.merge(t.bodyLarge)),
          const SizedBox(height: 4),
          Text(
              'Ein CNAME ist ein Verweis von deinem Namen auf unseren. Unsere öffentliche Adresse kann wechseln; '
              'ein CNAME folgt ihr von selbst, feste Einträge musst du bei jedem Wechsel einzeln nachziehen.',
              style: klein),
        ],
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            expandedAlignment: Alignment.centerLeft,
            title: Text('Nur wenn kein CNAME möglich ist (z. B. an der Zonenwurzel)', style: t.bodyMedium),
            children: [
              Text('Die Zonenwurzel ist die Domain selbst, ohne etwas davor (beispiel.ch statt cloud.beispiel.ch). Dort trägst du feste Adressen ein:', style: klein),
              const SizedBox(height: 4),
              if (a != null) SelectableText('A (IPv4-Adresse): $a', style: _fest.merge(t.bodyMedium)),
              if (aaaa != null)
                SelectableText('AAAA (IPv6-Adresse): $aaaa', style: _fest.merge(t.bodyMedium))
              else
                const Hinweis('Kein AAAA: Unsere IPv6-Adresse ist nicht im DNS. Bitte der Technik melden.', art: HinweisArt.warnung),
              const SizedBox(height: 4),
              Text('Diese Adressen können sich ändern – dann trägt sie niemand automatisch nach.', style: klein),
            ],
          ),
        ),
        Text(
            'Sobald der Eintrag gesetzt ist, prüft das System alle fünf Minuten von selbst. '
            'Namen, die „rosenweg“ enthalten oder mit „r<Nummer>.“ beginnen, prüft immer die Technik.',
            style: klein),
      ]),
    );
  }
}

class _Karte extends StatelessWidget {
  const _Karte({required this.kinder, required this.knoepfe});
  final List<Widget> kinder;
  final List<Widget> knoepfe;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ...kinder,
        Align(alignment: Alignment.centerRight, child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: knoepfe)),
      ]),
    );
  }
}

class _RouteKarte extends StatelessWidget {
  const _RouteKarte({super.key, required this.route, required this.prueft, required this.pruefen, required this.loeschen});
  final WebRoute route;
  final bool prueft;
  final VoidCallback pruefen;
  final VoidCallback loeschen;

  @override
  Widget build(BuildContext context) {
    final r = route;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return _Karte(kinder: [
      SelectableText(r.hostname, style: _fest.merge(t.titleSmall)),
      Text(r.statusText, style: TextStyle(color: freigabeFarbe(context, r.status), fontWeight: FontWeight.w600)),
      Text(
          [
            r.oeffentlich ? 'im Internet erreichbar' : 'nur intern (über VPN)',
            if (r.ssl) 'verschlüsselt (https)',
            if (r.anmeldung) 'mit Anmeldung',
          ].join(' · '),
          style: t.bodySmall),
      const SizedBox(height: 4),
      // Fremde oeffentliche Routen: nur Anzeige, ohne Ziel und ohne Knoepfe (der Server lehnt ab).
      if (r.fremd)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Fremd: gehört einer anderen Person. Nur zur Übersicht, welche Namen schon vergeben sind.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        )
      else
        SelectableText('› ${r.backendUrl}', style: _fest.merge(t.bodySmall)),
      if (r.grund != null) Text(r.grund!, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
    ], knoepfe: r.fremd ? const [] : [
      if (r.dnsPruefbar) TextButton(onPressed: prueft ? null : pruefen, child: Text(prueft ? 'Prüfe …' : 'DNS prüfen')),
      TextButton(onPressed: loeschen, style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
    ]);
  }
}

class _UmleitungKarte extends StatelessWidget {
  const _UmleitungKarte({super.key, required this.umleitung, required this.prueft, required this.pruefen, required this.loeschen});
  final Umleitung umleitung;
  final bool prueft;
  final VoidCallback pruefen;
  final VoidCallback loeschen;

  @override
  Widget build(BuildContext context) {
    final u = umleitung;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return _Karte(kinder: [
      SelectableText(u.quelle, style: _fest.merge(t.titleSmall)),
      Text(u.statusText, style: TextStyle(color: freigabeFarbe(context, u.status), fontWeight: FontWeight.w600)),
      SelectableText('› ${u.ziel}', style: _fest.merge(t.bodySmall)),
      Text([u.codeText, if (u.pfadErhalten) 'Pfad bleibt erhalten'].join(' · '), style: t.bodySmall),
      if (u.grund != null) Text(u.grund!, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
    ], knoepfe: [
      if (u.status == 'pending_dns') TextButton(onPressed: prueft ? null : pruefen, child: Text(prueft ? 'Prüfe …' : 'DNS prüfen')),
      TextButton(onPressed: loeschen, style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
    ]);
  }
}

/// Ergebnis von «DNS prüfen»: Zustand, Empfehlung des Servers, was im DNS steht und was
/// erwartet wird. Mit [einrichten] bietet er «DNS jetzt einrichten» an, wenn der Name in
/// einer Zone liegt, die Rosenweg selbst verwaltet.
class DnsDialog extends StatefulWidget {
  const DnsDialog({super.key, required this.pruefung, this.einrichten});
  final DnsPruefung pruefung;
  final Future<DnsEinrichtung> Function()? einrichten;

  @override
  State<DnsDialog> createState() => _DnsDialogState();
}

class _DnsDialogState extends State<DnsDialog> {
  late DnsPruefung _p = widget.pruefung;
  String? _meldung;
  bool _geklappt = false;
  bool _arbeitet = false;

  Future<void> _einrichten() async {
    setState(() => _arbeitet = true);
    try {
      final e = await widget.einrichten!();
      if (!mounted) return;
      setState(() {
        _arbeitet = false;
        _meldung = e.grund ?? (e.ok ? 'Eingerichtet.' : 'Der Eintrag konnte nicht gesetzt werden.');
        _geklappt = e.ok;
        _p = e.pruefung ?? _p;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _arbeitet = false;
        _meldung = fehlerSatz(e).satz;
        _geklappt = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final gut = p.trifft;
    final fester = p.trifftUeber == 'a' || p.trifftUeber == 'aaaa';
    final farbe = gut ? Colors.green.shade700 : f.tertiary;
    Widget zeile(String name, String wert, {String? zusatz}) => Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 64, child: Text(name, style: klein)),
            Expanded(child: SelectableText(zusatz == null ? wert : '$wert ($zusatz)', style: _fest.merge(t.bodyMedium))),
          ]),
        );
    final nichts = p.cname.isEmpty && p.a.isEmpty && p.aaaa.isEmpty;
    return AlertDialog(
      title: const Text('DNS-Prüfung'),
      scrollable: true,
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        SelectableText(p.hostname, style: _fest.merge(klein)),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: farbe.withValues(alpha: 0.08),
            border: Border.all(color: farbe.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(gut && !fester ? Icons.check_circle_outline : Icons.error_outline, color: gut && !fester ? farbe : f.tertiary, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(p.zustand, style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
            if (_meldung != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_meldung!, style: TextStyle(color: _geklappt ? Colors.green.shade700 : f.error))),
            if (p.empfehlung != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p.empfehlung!)),
            if (p.fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p.fehler!, style: TextStyle(color: f.error))),
          ]),
        ),
        const SizedBox(height: 12),
        Text('Was im DNS steht', style: klein),
        const SizedBox(height: 2),
        if (nichts) const Text('kein Eintrag gefunden'),
        if (p.cname.isNotEmpty) zeile('CNAME', p.cname.join(', ')),
        if (p.a.isNotEmpty) zeile('A', p.a.join(', ')),
        if (p.aaaa.isNotEmpty) zeile('AAAA', p.aaaa.join(', ')),
        const SizedBox(height: 12),
        Text('Was wir erwarten', style: klein),
        const SizedBox(height: 2),
        if (p.cnameZiel != null) zeile('CNAME', p.cnameZiel!, zusatz: 'empfohlen'),
        if (p.erwartetA.isNotEmpty) zeile('A', p.erwartetA.join(', ')),
        if (p.erwartetAaaa.isNotEmpty) zeile('AAAA', p.erwartetAaaa.join(', ')),
        if (p.zonenEintraege.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('In unserer Zone ${p.eigeneZone ?? ''} steht: ${p.zonenEintraege.join(', ')}', style: klein)),
        const SizedBox(height: 12),
        Text('Nach einer Änderung dauert es je nach Anbieter einige Minuten. Das System prüft ohnehin alle fünf Minuten selbst nach.', style: klein),
      ]),
      actions: [
        if (widget.einrichten != null && p.einrichtbar)
          FilledButton(onPressed: _arbeitet ? null : _einrichten, child: Text(_arbeitet ? 'Richte ein …' : 'DNS jetzt einrichten')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Schliessen')),
      ],
    );
  }
}

/// Neue Reverse-Proxy-Route. «Im Internet erreichbar» ist ein Schalter mit Vorgabe AUS.
class WebRouteNeuSeite extends StatefulWidget {
  const WebRouteNeuSeite({super.key, required this.api, this.dns = const DnsInfo()});
  final IspApi api;
  final DnsInfo dns;

  @override
  State<WebRouteNeuSeite> createState() => _WebRouteNeuSeiteState();
}

class _WebRouteNeuSeiteState extends State<WebRouteNeuSeite> {
  final _host = TextEditingController();
  final _ziel = TextEditingController();
  final _notiz = TextEditingController();
  bool _oeffentlich = false;
  bool _anmeldung = false;
  String _gruppe = '';
  String? _hostFehler, _zielFehler, _fehler;
  bool _arbeitet = false;

  @override
  void dispose() {
    _host.dispose();
    _ziel.dispose();
    _notiz.dispose();
    super.dispose();
  }

  Future<void> _senden() async {
    final host = _host.text.trim().toLowerCase();
    final ziel = _ziel.text.trim();
    setState(() {
      _hostFehler = hostFehler(host);
      // Der Server verlangt hier nur, dass etwas dasteht; das Ziel sieht die Technik an.
      _zielFehler = ziel.isEmpty ? 'Bitte das Ziel eintragen, z. B. http://192.168.1.10:8080.' : null;
      _fehler = null;
    });
    if (_hostFehler != null || _zielFehler != null) return;
    setState(() => _arbeitet = true);
    try {
      await widget.api.webRouteAnlegen(hostname: host, backendUrl: ziel, oeffentlich: _oeffentlich, anmeldung: _anmeldung, notizen: _notiz.text, gruppe: _gruppe);
      if (mounted) Navigator.of(context).pop(true);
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
    const rahmen = OutlineInputBorder();
    final ziel = widget.dns.cnameTarget;
    return Scaffold(
      appBar: AppBar(title: const Text('${Wort.webadresseAufGeraet} (${Wort.webadresseFach})')),
      body: RosenwegInhalt(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Erklaerung('Die Webadresse geht nicht sofort: Zuerst muss dein Name im DNS auf Rosenweg zeigen'
              '${ziel != null ? ' (CNAME auf $ziel)' : ''}, dann bewilligt die Technik das Ziel.'),
          const SizedBox(height: 12),
          TextField(
            controller: _host,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Name im Internet (Hostname)',
              hintText: 'cloud.beispiel.ch',
              helperText: 'Die Adresse, die man im Browser eintippt.',
              helperMaxLines: 3,
              errorText: _hostFehler,
              errorMaxLines: 3,
              border: rahmen,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _gruppe,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Gehört',
              helperText: 'Ein Betriebsname gehört besser der Gruppe: Wechselt die Zuständigkeit, wandert der Eintrag mit.',
              helperMaxLines: 3,
              border: rahmen,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('mir persönlich')),
              for (final g in widget.api.webGruppen) DropdownMenuItem(value: g.toLowerCase(), child: Text('der Gruppe $g')),
            ],
            onChanged: _arbeitet ? null : (v) => setState(() => _gruppe = v ?? ''),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ziel,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Ziel: Adresse deines Geräts (Backend-URL)',
              hintText: 'http://192.168.1.10:8080',
              helperText: 'Wohin der Verkehr geht: die Adresse deines Geräts oder Servers mit Port, intern (http://10.x.x.x:Port) oder extern (https://…). '
                  'Sie muss vom Eingangs-Server von Rosenweg aus erreichbar sein.',
              helperMaxLines: 5,
              errorText: _zielFehler,
              errorMaxLines: 3,
              border: rahmen,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Im Internet erreichbar'),
            subtitle: const Text('Aus: nur intern, von unterwegs über das VPN. An: öffentlich, für alle im Internet.'),
            value: _oeffentlich,
            onChanged: _arbeitet ? null : (v) => setState(() => _oeffentlich = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Anmeldung verlangen'),
            subtitle: const Text('Vor dem Zugriff muss man sich mit dem Rosenweg-Konto anmelden.'),
            value: _anmeldung,
            onChanged: _arbeitet ? null : (v) => setState(() => _anmeldung = v),
          ),
          const SizedBox(height: 8),
          TextField(controller: _notiz, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notizen (freiwillig)', border: rahmen)),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Route anlegen')),
        ]),
      ),
    );
  }
}

/// Vorabpruefung eines Namens wie der Server (klein geschrieben uebergeben); null = gut.
String? hostFehler(String host, {bool mail = false}) {
  if (host.isEmpty) return 'Bitte den Namen eintragen.';
  if (mail ? mailNameGueltig(host) : hostnameGueltig(host)) return null;
  return 'Das ist kein gültiger Name. Erlaubt sind Buchstaben ohne Umlaute, Ziffern, Bindestriche und Punkte, z. B. ${mail ? 'beispiel.ch' : 'cloud.beispiel.ch'}.';
}

/// Neue Umleitung.
class UmleitungNeuSeite extends StatefulWidget {
  const UmleitungNeuSeite({super.key, required this.api});
  final IspApi api;

  @override
  State<UmleitungNeuSeite> createState() => _UmleitungNeuSeiteState();
}

class _UmleitungNeuSeiteState extends State<UmleitungNeuSeite> {
  final _host = TextEditingController();
  final _pfad = TextEditingController(text: '/');
  final _ziel = TextEditingController();
  final _notiz = TextEditingController();
  int _code = 301;
  bool _pfadErhalten = false;
  String? _hostFehler, _pfadFehler, _zielFehler, _fehler;
  bool _arbeitet = false;

  @override
  void dispose() {
    _host.dispose();
    _pfad.dispose();
    _ziel.dispose();
    _notiz.dispose();
    super.dispose();
  }

  Future<void> _senden() async {
    final host = _host.text.trim().toLowerCase();
    final pfad = _pfad.text.trim().isEmpty ? '/' : _pfad.text.trim();
    final ziel = _ziel.text.trim();
    setState(() {
      _hostFehler = hostFehler(host);
      _pfadFehler = pfadGueltig(pfad) ? null : 'Der Pfad beginnt mit / und enthält nur Buchstaben ohne Umlaute, Ziffern und . _ ~ - /';
      _zielFehler = ziel.isEmpty
          ? 'Bitte die Ziel-Adresse eintragen.'
          : (zielUrlGueltig(ziel) ? null : 'Das Ziel muss eine vollständige Adresse sein, die mit http:// oder https:// beginnt.');
      _fehler = null;
    });
    if (_hostFehler != null || _pfadFehler != null || _zielFehler != null) return;
    setState(() => _arbeitet = true);
    try {
      await widget.api.umleitungAnlegen(host: host, pfad: pfad, ziel: ziel, code: _code, pfadErhalten: _pfadErhalten, notizen: _notiz.text);
      if (mounted) Navigator.of(context).pop(true);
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
    const rahmen = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: const Text('Umleitung anlegen')),
      body: RosenwegInhalt(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Erklaerung('Der Browser bekommt die Antwort „bitte dort weiter“ und geht dann selbst zur Ziel-Adresse. In der Adresszeile steht danach das Ziel. '
              'Die Weiterleitung geht, sobald dein Name im DNS auf Rosenweg zeigt.'),
          const SizedBox(height: 12),
          TextField(
            controller: _host,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Name, der umgeleitet wird (Hostname)',
              hintText: 'alt.beispiel.ch',
              helperText: 'Die Adresse, die jemand aufruft.',
              errorText: _hostFehler,
              errorMaxLines: 3,
              border: rahmen,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pfad,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Pfad',
              helperText: 'Der Teil nach dem Namen. „/“ = alles, „/alte-seite“ = nur dieser eine Pfad.',
              helperMaxLines: 3,
              errorText: _pfadFehler,
              errorMaxLines: 3,
              border: rahmen,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ziel,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Ziel-Adresse',
              hintText: 'https://www.beispiel.ch/neu',
              helperText: 'Wohin der Browser geschickt wird (vollständig, mit https://).',
              helperMaxLines: 3,
              errorText: _zielFehler,
              errorMaxLines: 3,
              border: rahmen,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _code,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Dauerhaft oder vorübergehend? (HTTP-Code)',
              helperText: 'Dauerhafte (301/308) merkt sich der Browser. Zum Ausprobieren eine vorübergehende (302/307) nehmen.',
              helperMaxLines: 3,
              border: rahmen,
            ),
            items: [for (final e in umleitungsCodes.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
            onChanged: _arbeitet ? null : (v) => setState(() => _code = v ?? 301),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pfad erhalten'),
            subtitle: const Text('Der aufgerufene Pfad wird ans Ziel angehängt: /foo/bar führt zu Ziel/foo/bar.'),
            value: _pfadErhalten,
            onChanged: _arbeitet ? null : (v) => setState(() => _pfadErhalten = v),
          ),
          const SizedBox(height: 8),
          TextField(controller: _notiz, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notizen (freiwillig)', border: rahmen)),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Umleitung anlegen')),
        ]),
      ),
    );
  }
}
