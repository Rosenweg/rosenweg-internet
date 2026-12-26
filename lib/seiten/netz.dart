// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import 'anschluss.dart';
import 'eigenes_netz.dart';
import 'ipv6.dart';
import '../modus.dart';
import '../texte.dart';
import 'weg_geraet.dart';
import 'weg_netz.dart';

/// Netz: was ueber den Anschluss hinausgeht. Eigene Netze (Netzwerk-Antraege),
/// Portweiterleitungen (Geraet von aussen erreichbar machen) und IPv6 fuer den eigenen Router. Die Regeln prueft der Server; jede
/// Weiterleitung bewilligt die Technik, bevor sie eingerichtet wird.
/// Die drei Teile, die früher im Reiter «Netz» untereinander standen. Seit Welle C öffnet der Reiter
/// «Mehr» jeden Teil als eigene Seite.
enum NetzTeil { netze, ports, v6 }

class NetzSeite extends StatefulWidget {
  const NetzSeite({super.key, required this.api, required this.dienste, required this.teil, this.gleichNeu = false});
  final IspApi api;
  final NetzTeil teil;

  /// Geführter Weg von «Start» (Welle C2): nach dem Laden gleich den Antrag öffnen, wenn das geht
  /// (bei [NetzTeil.ports] und [NetzTeil.netze]). Die Liste dahinter zeigt danach den Stand.
  final bool gleichNeu;

  /// Öffnet einen Teil als eigene Seite mit Titel und Zurück-Pfeil.
  static Future<void> oeffnen(BuildContext context, {required IspApi api, required Dienste dienste, required NetzTeil teil, bool gleichNeu = false}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
              title: Text(switch (teil) {
            NetzTeil.netze => Wort.eigenesNetz,
            NetzTeil.ports => mitFach(Wort.vonAussenKurz, Wort.vonAussenFach),
            NetzTeil.v6 => mitFach(Wort.v6Router, Wort.v6RouterFach),
          })),
          body: RosenwegInhalt(child: NetzSeite(api: api, dienste: dienste, teil: teil, gleichNeu: gleichNeu)),
        ),
      ));

  final Dienste dienste;

  @override
  State<NetzSeite> createState() => _NetzSeiteState();
}

class _NetzSeiteState extends State<NetzSeite> {
  PortDaten? _daten;
  List<NetzAntrag> _netze = const [];
  V6Daten _v6 = const V6Daten();
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden().then((_) {
      if (!mounted || !widget.gleichNeu || _daten == null) return;
      if (widget.teil == NetzTeil.ports && _daten!.hatZiele && !_voll) _neu();
      if (widget.teil == NetzTeil.netze) _netzNeu();
    });
  }

  bool get _voll => _daten != null && _daten!.freigaben.where((x) => x.status != 'abgelehnt').length >= _daten!.max;

  /// Einfach: der Weg mit drei Fragen; Experte: das volle Formular.
  Future<void> _netzNeu() async {
    final ok = experte.value
        ? await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => NetzAntragSeite(api: widget.api)))
        : await NetzWegSeite.oeffnen(context, api: widget.api);
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Dein Antrag ist bei der Technik. Sie bewilligt ihn und richtet das Netz ein.');
  }

  /// Noch kein Gerät eingetragen: der Weg «Gerät anschliessen», danach geht es hier weiter.
  Future<void> _geraetEintragen() async {
    if (!await GeraetWegSeite.oeffnen(context, api: widget.api)) return;
    await _laden();
    if (mounted && _daten != null && _daten!.hatZiele && !_voll) await _neu();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final (d, n, v) = await (widget.api.portfreigaben(), widget.api.netzAntraege(), widget.api.v6Praefixe()).wait;
      if (mounted) {
        setState(() {
          _daten = d;
          _netze = n;
          _v6 = v;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _neu() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PortNeuSeite(api: widget.api, daten: _daten!)));
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Dein Antrag ist bei der Technik. Erreichbar wird das Gerät erst, wenn sie ihn bewilligt.');
  }

  Future<void> _loeschen(Portfreigabe f) async {
    final ja = await frage(context, 'Weiterleitung löschen?',
        '„${f.bezeichnung}“${f.status == 'aktiv' ? ' wird sofort geschlossen. Das Gerät ist danach von aussen nicht mehr erreichbar.' : ' wird gelöscht.'}',
        ja: Tun.loeschen, gefaehrlich: true);
    if (!ja || !mounted) return;
    try {
      await widget.api.portfreigabeLoeschen(f.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final d = _daten;
    if (d == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final voll = _voll;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.teil == NetzTeil.netze) EigeneNetzeTeil(api: widget.api, dienste: widget.dienste, antraege: _netze, geaendert: _laden, neu: _netzNeu),
          if (widget.teil == NetzTeil.ports)
          Abschnitt(
            titel: mitFach(Wort.vonAussenKurz, Wort.vonAussenFach),
            symbol: Icons.alt_route,
            erklaerung: 'Damit ist ein Gerät von aussen erreichbar, z. B. dein Netzwerkspeicher: für Nachbarn im Rosenweg '
                'oder, wenn du es ausdrücklich wählst, auch aus dem Internet. Die Technik bewilligt jeden Antrag, erst dann wird er eingerichtet. '
                'Löschen wirkt sofort.',
            kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (d.freigaben.isEmpty) Text('Noch kein Gerät ist von aussen erreichbar.', style: TextStyle(color: f.onSurfaceVariant)),
              for (final x in d.freigaben) _PortKarte(freigabe: x, loeschen: () => _loeschen(x)),
              const SizedBox(height: 8),
              if (!d.hatZiele)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Zuerst das Gerät eintragen, dann geht es hier weiter. Ohne Wohnung im Rosenweg geht das nicht.', style: TextStyle(color: f.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    OutlinedButton.icon(key: const Key('ports-geraet-eintragen'), onPressed: _geraetEintragen, icon: const Icon(Icons.add), label: const Text(Tun.geraetEintragen)),
                  ]),
                )
              else if (voll)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Mehr als ${d.max} Weiterleitungen je Anschluss gehen nicht.', style: TextStyle(color: f.onSurfaceVariant)),
                ),
              FilledButton.icon(
                onPressed: d.hatZiele && !voll ? _neu : null,
                icon: const Icon(Icons.add),
                label: const Text(Wort.vonAussen),
              ),
            ]),
          ),
          if (widget.teil == NetzTeil.v6)
            if (_v6.sichtbar)
              V6Teil(api: widget.api, daten: _v6, geaendert: _laden)
            else
              const Hinweis('IPv6 für einen eigenen Router gibt es nur mit einem Anschluss im Rosenweg.'),
        ],
      ),
    );
  }
}

class _PortKarte extends StatelessWidget {
  const _PortKarte({required this.freigabe, required this.loeschen});
  final Portfreigabe freigabe;
  final VoidCallback loeschen;

  @override
  Widget build(BuildContext context) {
    final x = freigabe;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final farbe = switch (x.status) { 'aktiv' => Colors.green.shade700, 'beantragt' => f.tertiary, _ => f.error };
    const mono = TextStyle(fontFamily: 'monospace');
    final ziel = x.usernetz ? 'Eigenes Netz ${x.zielName ?? ''}'.trim() : (x.zielName ?? 'Anschluss');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.bezeichnung, style: t.titleSmall),
            Text(x.statusText, style: TextStyle(color: farbe, fontWeight: FontWeight.w600)),
            Text('$ziel · ${x.umfangText} · aus ${x.quellText ?? 'alle Häuser'}', style: t.bodySmall),
            const SizedBox(height: 4),
            SelectableText(
                [
                  '› ${x.zielIp}:${x.zielPort ?? '?'}',
                  if (x.zielIp6 != null) '[${x.zielIp6}]:${x.zielPort ?? '?'}',
                  x.protokollText,
                  if (x.oeffentlicherPort != null) 'Port ${x.oeffentlicherPort}',
                ].join(' · '),
                style: mono.merge(t.bodySmall)),
            if ((x.status == 'aktiv' || x.status == 'beantragt') && x.erreichbar.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(x.status == 'aktiv' ? 'Erreichbar unter' : 'So wird sie erreichbar sein, sobald die Technik bewilligt', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
              for (final e in x.erreichbar)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 120, child: Text(e.internet ? 'Internet' : 'im Rosenweg-Netz', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant))),
                  Expanded(child: SelectableText(e.adresse, style: mono.merge(t.bodySmall))),
                ]),
            ],
            if (x.ablehnungGrund != null) Text('Ablehnung: ${x.ablehnungGrund}', style: TextStyle(color: f.error)),
            if (x.fehler != null) Text(x.fehler!, style: TextStyle(color: f.error)),
            if (x.hinweis != null) Text(x.hinweis!, style: t.bodySmall?.copyWith(color: f.tertiary)),
          ]),
        ),
        IconButton(tooltip: x.status == 'aktiv' ? 'Löschen (sofort zu)' : 'Löschen', onPressed: loeschen, icon: const Icon(Icons.delete_outline)),
      ]),
    );
  }
}

const internetWarnung = 'Aus dem Internet erreichbar heisst: Jeder auf der Welt kann diesen Port deines Geräts ansprechen und angreifen. '
    'Das Gerät muss aktuell gehalten werden und ein gutes Passwort haben. '
    'Für den eigenen Zugriff von unterwegs ist ein VPN-Konto der sicherere Weg.';

/// Antrag auf eine Portweiterleitung. Vorgabe: nur im Rosenweg-Netz; "aus dem Internet"
/// ist ein eigener Schalter, der erst nach einer Warnung umspringt (Entscheid Stefan 23.12.2026).
class PortNeuSeite extends StatefulWidget {
  const PortNeuSeite({super.key, required this.api, required this.daten});
  final IspApi api;
  final PortDaten daten;

  @override
  State<PortNeuSeite> createState() => _PortNeuSeiteState();
}

class _PortNeuSeiteState extends State<PortNeuSeite> {
  final _ip = TextEditingController();
  final _port = TextEditingController();
  final _ip6 = TextEditingController();
  final _bez = TextEditingController();

  /// `a:` und der Index in geraete oder `u:` und die Nummer des Netzes
  late String? _ziel = widget.daten.geraete.isNotEmpty
      ? 'a:0'
      : widget.daten.usernetze.where((u) => u.grund == null).map((u) => 'u:${u.id}').firstOrNull;
  String _protokoll = 'tcp';
  bool _internet = false;
  late Set<int> _haeuser = widget.daten.haeuser.toSet();
  String? _ipFehler, _portFehler, _bezFehler, _fehler;
  bool _arbeitet = false;

  /// Einfach: Protokoll (Vorgabe TCP), Häuser (Vorgabe alle) und IPv6 stehen unter «Weitere Angaben».
  /// Experte: alles gleich sichtbar. Die Vorgaben sind in beiden Fällen dieselben.
  bool _mehrOffen = false;
  bool get _mehr => experte.value || _mehrOffen;

  @override
  void dispose() {
    _ip.dispose();
    _port.dispose();
    _ip6.dispose();
    _bez.dispose();
    super.dispose();
  }

  PfGeraet? get _geraet => _ziel != null && _ziel!.startsWith('a:') ? widget.daten.geraete[int.parse(_ziel!.substring(2))] : null;
  PfUsernetz? get _netz => _ziel != null && _ziel!.startsWith('u:') ? widget.daten.usernetze.where((u) => 'u:${u.id}' == _ziel).firstOrNull : null;

  Future<void> _internetSchalten(bool an) async {
    if (an) {
      final ja = await frage(context, 'Wirklich aus dem Internet erreichbar machen?', internetWarnung, ja: 'Ja, aus dem Internet', gefaehrlich: true);
      if (!ja || !mounted) return;
    }
    setState(() => _internet = an);
  }

  Future<void> _senden() async {
    final netz = _netz, geraet = _geraet;
    final ip = netz != null ? _ip.text.trim() : geraet?.ip ?? '';
    final port = int.tryParse(_port.text.trim());
    final bez = _bez.text.trim();
    setState(() {
      _ipFehler = netz != null && !RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(ip) ? 'Bitte die IPv4-Adresse des Geräts eintragen, z. B. 192.168.99.5.' : null;
      _portFehler = port == null || port < 1 || port > 65535 ? 'Eine Zahl von 1 bis 65535.' : null;
      _bezFehler = bezeichnungFehler(bez);
      _fehler = _ziel == null
          ? 'Bitte ein Gerät oder ein eigenes Netz wählen.'
          : (!_internet && _haeuser.isEmpty ? 'Mindestens ein Haus wählen, aus dem zugegriffen werden darf.' : null);
    });
    if (_ipFehler != null || _portFehler != null || _bezFehler != null || _fehler != null) return;
    setState(() => _arbeitet = true);
    try {
      await widget.api.portfreigabeBeantragen(
        anschluss: geraet?.anschluss,
        usernetz: netz?.id,
        zielIp: ip,
        zielPort: '$port',
        protokoll: _protokoll,
        internet: _internet,
        quellHaeuser: [for (final h in widget.daten.haeuser) if (_haeuser.contains(h)) h],
        zielIp6: _ip6.text.trim(),
        bezeichnung: bez,
      );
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
    final d = widget.daten;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final netz = _netz, geraet = _geraet;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    const rahmen = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: const Text(Wort.vonAussen)),
      body: RosenwegInhalt(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Erklaerung('Erreichbar wird das Gerät erst, wenn die Technik den Antrag bewilligt. Die Portnummer nach aussen vergibt das System '
              '(Hausnummer und laufende Nummer, z. B. 9001).'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _ziel,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Gerät oder eigenes Netz', border: rahmen),
            items: [
              for (final (i, g) in d.geraete.indexed)
                DropdownMenuItem(value: 'a:$i', child: Text('${g.bezeichnung ?? g.ip} — ${g.ip}${g.wohnung != null ? ' (${g.wohnung})' : ''}', overflow: TextOverflow.ellipsis)),
              for (final u in d.usernetze)
                DropdownMenuItem(
                  value: 'u:${u.id}',
                  enabled: u.grund == null,
                  child: Text('Eigenes Netz ${u.name} — ${u.subnetV4 ?? ''}${u.grund != null ? ' (${u.grund})' : ''}',
                      overflow: TextOverflow.ellipsis, style: u.grund != null ? TextStyle(color: f.onSurfaceVariant) : null),
                ),
            ],
            onChanged: _arbeitet
                ? null
                : (v) => setState(() {
                      _ziel = v;
                      // Geraet an einem allgemeinen Anschluss: nie aus dem Internet
                      if (_geraet?.allgemein ?? false) _internet = false;
                    }),
          ),
          if (netz != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _ip,
              autocorrect: false,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: 'IPv4-Adresse des Geräts im eigenen Netz',
                hintText: '192.168.99.5',
                helperText: 'Netz ${netz.subnetV4 ?? '?'}; von aussen über ${netz.ausgang ?? '?'}:<Port>',
                errorText: _ipFehler,
                border: rahmen,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextField(
                controller: _port,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: 'Port am Gerät',
                    hintText: '443',
                    helperText: _mehr ? null : 'Die Nummer steht in der Anleitung des Geräts, z. B. 443 für eine Webseite mit https.',
                    helperMaxLines: 3,
                    errorText: _portFehler,
                    border: rahmen),
              ),
            ),
            if (_mehr) const SizedBox(width: 12),
            if (_mehr)
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _protokoll,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Protokoll', border: rahmen),
                items: const [
                  DropdownMenuItem(value: 'tcp', child: Text('TCP')),
                  DropdownMenuItem(value: 'udp', child: Text('UDP')),
                  DropdownMenuItem(value: 'beide', child: Text('TCP + UDP')),
                ],
                onChanged: _arbeitet ? null : (v) => setState(() => _protokoll = v ?? 'tcp'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _bez,
            maxLength: 80,
            decoration: InputDecoration(labelText: 'Bezeichnung', hintText: 'z. B. NAS Webzugang', errorText: _bezFehler, border: rahmen),
          ),
          Text('Erreichbar', style: t.titleSmall),
          const SizedBox(height: 4),
          Text(_internet ? 'Aus dem Internet und aus den gewählten Häusern im Rosenweg-Netz.' : 'Nur für Nachbarn im Rosenweg, aus den gewählten Häusern. Das ist die Vorgabe.', style: klein),
          if (geraet?.allgemein ?? false)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Erklaerung('Dieses Gerät hängt an einem allgemeinen Anschluss. Solche Geräte sind nur für Nachbarn im Rosenweg erreichbar, nicht aus dem Internet.'),
            )
          else
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auch aus dem Internet'),
              subtitle: const Text('Nur einschalten, wenn es wirklich nötig ist.'),
              value: _internet,
              onChanged: _arbeitet ? null : _internetSchalten,
            ),
          if (_internet)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: f.errorContainer, borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber_outlined, color: f.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(child: Text(internetWarnung, style: TextStyle(color: f.onErrorContainer))),
              ]),
            ),
          if (!_mehr)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('port-weitere-angaben'),
                onPressed: () => setState(() => _mehrOffen = true),
                icon: const Icon(Icons.tune),
                label: const Text('Weitere Angaben (Protokoll, Häuser, IPv6)'),
              ),
            ),
          if (_mehr) ...[
          Text(_internet ? 'Zusätzlich aus diesen Häusern (ohne Auswahl: nur aus dem Internet)' : 'Aus welchen Häusern (mindestens eines)', style: t.bodyMedium),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final h in d.haeuser)
              FilterChip(
                label: Text(hausName(h)),
                selected: _haeuser.contains(h),
                onSelected: _arbeitet ? null : (an) => setState(() => an ? _haeuser.add(h) : _haeuser.remove(h)),
              ),
          ]),
          Row(children: [
            TextButton(onPressed: _arbeitet ? null : () => setState(() => _haeuser = d.haeuser.toSet()), child: const Text('Alle')),
            TextButton(onPressed: _arbeitet ? null : () => setState(() => _haeuser = {}), child: const Text('Keine')),
          ]),
          Text('Gilt für IPv4 und IPv6. Geräte im selben Hausnetz wie dein Gerät erreichen es direkt, ohne Router dazwischen.', style: klein),
          const SizedBox(height: 12),
          TextField(
            controller: _ip6,
            autocorrect: false,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: 'IPv6-Adresse des Geräts (freiwillig)',
              hintText: '2a02:16a:1400:…',
              helperMaxLines: 3,
              helperText: netz != null
                  ? (netz.subnetV6 != null ? 'Aus deinem eigenen Netz ${netz.subnetV6} (am Gerät nachsehen).' : 'Dein eigenes Netz hat noch kein IPv6.')
                  : 'Dasselbe für IPv6. Es geht nur die feste Adresse aus der MAC des Geräts (EUI-64), keine zufälligen Adressen.',
              border: rahmen,
            ),
          ),
          if (geraet != null && geraet.ipv6Vorschlaege.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 6, children: [
                for (final v in geraet.ipv6Vorschlaege) ActionChip(label: Text(v, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)), onPressed: () => setState(() => _ip6.text = v)),
              ]),
            ),
          ],
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Beantragen')),
        ]),
      ),
    );
  }
}
