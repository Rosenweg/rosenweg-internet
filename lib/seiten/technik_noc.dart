// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_noc.dart';
import '../daten_technik_ports.dart' show tkFehlerText;
import '../dienste.dart';
import '../texte.dart';
import 'technik_noc_geraete.dart';
import 'technik_noc_runner.dart';
import 'technik_noc_server.dart';

// Farben des Lagebilds wie im Web (dunkel, auch wenn die App hell ist – es ist dasselbe Bild
// wie auf dem Wandbildschirm).
const _grund = Color(0xFF0F172A);
const _kachelGrund = Color(0xFF162033);
const _rand = Color(0xFF334155);
const _leise = Color(0xFF94A3B8);
const _hell = Color(0xFFF1F5F9);
const _text = Color(0xFFCBD5E1);
const _cyan = Color(0xFF67E8F9);
const _gruen = Color(0xFF34D399);
const _gelb = Color(0xFFFBBF24);
const _rot = Color(0xFFF87171);
const _blau = Color(0xFF38BDF8);
const _grau = Color(0xFF475569);

const _fest = TextStyle(fontFamily: 'monospace');
const _klein = TextStyle(fontFamily: 'monospace', fontSize: 11, color: _leise, height: 1.4);
const _label = TextStyle(fontFamily: 'monospace', fontSize: 11, letterSpacing: 0.8, color: _leise);
const _gross = TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _hell, height: 1.1);
const _mittel = TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: _hell, height: 1.15);

Color nocFarbe(NocLampe l) => switch (l) {
      NocLampe.gruen => _gruen,
      NocLampe.gelb => _gelb,
      NocLampe.rot => _rot,
      NocLampe.blau => _blau,
      NocLampe.grau => _grau,
    };

/// Die Lampe; Vorleser hören die Farbe.
class NocLed extends StatelessWidget {
  const NocLed(this.lampe, {super.key});
  final NocLampe lampe;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Lampe ${lampe.name}',
        child: Container(width: 9, height: 9, decoration: BoxDecoration(color: nocFarbe(lampe), shape: BoxShape.circle)),
      );
}

Widget _mitTitel(String titel, Widget kind) => titel.isEmpty ? kind : Tooltip(message: titel, child: kind);

/// Eine Kachel des Lagebilds.
class NocKachel extends StatelessWidget {
  const NocKachel({super.key, required this.titel, required this.kinder, this.rechts, this.lampe});
  final String titel;
  final List<Widget> kinder;
  final String? rechts;
  final NocLampe? lampe;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: _kachelGrund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            if (lampe != null) Padding(padding: const EdgeInsets.only(right: 6), child: NocLed(lampe!)),
            Expanded(child: Text(titel.toUpperCase(), style: _label, overflow: TextOverflow.ellipsis)),
            if (rechts != null) Text(rechts!, style: _klein),
          ]),
          const SizedBox(height: 4),
          ...kinder,
        ]),
      );
}

/// Raster wie im Web: zwei Spalten, ab 1024 px vier; breite Kacheln belegen zwei.
class NocGitter extends StatelessWidget {
  const NocGitter({super.key, required this.zellen});
  final List<({bool breit, Widget kind})> zellen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const luecke = 12.0;
        final spalten = c.maxWidth >= 1024 ? 4 : 2;
        final b = (c.maxWidth - luecke * (spalten - 1)) / spalten;
        return Wrap(spacing: luecke, runSpacing: luecke, children: [
          for (final z in zellen) SizedBox(width: z.breit ? b * 2 + luecke : b, child: z.kind),
        ]);
      });
}

/// Zeile mit Name, Zahl und Balken (Top Sender, Top APs).
class NocBalken extends StatelessWidget {
  const NocBalken({super.key, required this.name, required this.zahl, required this.anteil, this.titel = '', this.farbe = const Color(0xFF06B6D4)});
  final String name, zahl, titel;
  final double anteil;
  final Color farbe;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: _mitTitel(
          titel,
          Column(children: [
            Row(children: [
              Expanded(child: Text(name, style: _fest.copyWith(fontSize: 12, color: _text), overflow: TextOverflow.ellipsis)),
              Text(zahl, style: _fest.copyWith(fontSize: 12, color: _hell)),
            ]),
            const SizedBox(height: 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: anteil.clamp(0, 1).toDouble(), minHeight: 4, backgroundColor: _rand, color: farbe),
            ),
          ]),
        ),
      );
}

/// Lampe mit Text in einem Rahmen (Anschlüsse, Subsysteme).
class NocPille extends StatelessWidget {
  const NocPille(this.punkt, {super.key});
  final NocPunkt punkt;

  @override
  Widget build(BuildContext context) => _mitTitel(
        punkt.titel,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: _grund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            NocLed(punkt.lampe),
            const SizedBox(width: 6),
            Flexible(child: Text(punkt.text.toUpperCase(), style: _fest.copyWith(fontSize: 10, color: _text), overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
}

/// Überschrift eines Blocks: Lampe, Titel, Zusatz, rechts der Fehler.
class NocBlockKopf extends StatelessWidget {
  const NocBlockKopf({super.key, required this.lampe, required this.titel, this.zusatz = '', this.fehler = ''});
  final NocLampe lampe;
  final String titel, zusatz, fehler;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
          NocLed(lampe),
          Text(titel.toUpperCase(), style: _fest.copyWith(fontSize: 11, letterSpacing: 0.8, color: _text)),
          if (zusatz.isNotEmpty) Text(zusatz, style: _klein),
          if (fehler.isNotEmpty) Text(fehler, style: _klein.copyWith(color: _rot)),
        ]),
      );
}

/// Die Uhr im Kopf; tickt für sich, damit nicht das ganze Lagebild jede Sekunde neu baut.
class _Uhr extends StatefulWidget {
  const _Uhr({this.utc = false});

  /// Wandbild: zusätzlich die Weltzeit, wie auf dem Wandbildschirm.
  final bool utc;

  @override
  State<_Uhr> createState() => _UhrState();
}

class _UhrState extends State<_Uhr> {
  late final Timer _takt;

  @override
  void initState() {
    super.initState();
    _takt = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _takt.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now();
    String z(int n) => n.toString().padLeft(2, '0');
    final u = d.toUtc();
    return Text('${z(d.hour)}:${z(d.minute)}:${z(d.second)}${widget.utc ? '  ·  UTC ${z(u.hour)}:${z(u.minute)}:${z(u.second)}' : ''}', style: _klein);
  }
}

/// Verlauf des WAN-Durchsatzes: Empfang (cyan) und Senden (grün), je Abruf ein Punkt.
class _WanVerlauf extends CustomPainter {
  _WanVerlauf(this.rx, this.tx, this.stellen);
  final List<num> rx, tx;
  final int stellen;

  @override
  void paint(Canvas canvas, Size size) {
    if (rx.isEmpty) return;
    final max = [1, ...rx, ...tx].reduce((a, b) => a > b ? a : b);
    void linie(List<num> werte, Color farbe) {
      final p = Path();
      for (final (i, v) in werte.indexed) {
        final x = i / (stellen - 1) * size.width;
        final y = size.height - v / max * (size.height - 2);
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      canvas.drawPath(
          p,
          Paint()
            ..color = farbe
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }

    linie(rx, _cyan);
    linie(tx, const Color(0xFF6EE7B7));
  }

  @override
  bool shouldRepaint(_WanVerlauf alt) => true;
}

/// Reiter «NOC» der Technik. Zeigt das Lagebild wie in isp-admin.html (alle 30 Sekunden neu)
/// und schaltet auf Wunsch in den Wandbild-Modus von noc-fullscreen.html: alle 5 Sekunden neu,
/// grössere Schrift, Weltzeit im Kopf. Einen Wandbild-Token braucht die App nicht – sie ist angemeldet.
class TkNocReiter extends StatefulWidget {
  const TkNocReiter({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<TkNocReiter> createState() => _TkNocReiterState();
}

class _TkNocReiterState extends State<TkNocReiter> {
  bool _wandbild = false;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // der Schlüssel legt das Lagebild beim Umschalten neu an: alle Takte laufen dann im neuen Abstand
    final seite = TkNocSeite(
      key: ValueKey(_wandbild),
      api: widget.api,
      dienste: widget.dienste,
      intervall: Duration(seconds: _wandbild ? 5 : 30),
      wandbild: _wandbild,
      umschalten: () => setState(() => _wandbild = !_wandbild),
    );
    return _wandbild ? MediaQuery(data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(100) / 100 * 1.25)), child: seite) : seite;
  }
}

/// Das Lagebild aus isp-admin.html bzw. vom Wandbildschirm (js/noc-cockpit.js).
class TkNocSeite extends StatefulWidget {
  const TkNocSeite({super.key, required this.api, required this.dienste, this.intervall = const Duration(seconds: 30), this.jetzt, this.wandbild = false, this.umschalten});
  final IspApi api;
  final Dienste dienste;
  final Duration intervall;

  /// Wandbild-Modus: Weltzeit im Kopf, mehr Rand.
  final bool wandbild;

  /// Schaltet zwischen Lagebild und Wandbild um; ohne Angabe fehlt der Knopf.
  final VoidCallback? umschalten;

  /// Für Tests: die Uhr, an der das Alter der Befunde gemessen wird.
  final DateTime Function()? jetzt;

  @override
  State<TkNocSeite> createState() => _TkNocSeiteState();
}

class _TkNocSeiteState extends State<TkNocSeite> {
  static const _verlaufMax = 360;
  NocDashboard? _d;
  NocUnifi? _u;
  NocWetter? _wetter;
  bool? _mail;
  bool _ampelnDa = false;
  Object? _fehler;
  bool _laedt = false;
  final _rx = <num>[], _tx = <num>[];
  final _takte = <Timer>[];

  /// Die Unterseite «Actions-Läufe» ist offen (im selben Reiter, damit sie mit ihm verschwindet).
  bool _actions = false;

  /// Meldet sich bei «NOW»: die Blöcke weiter unten laden dann ebenfalls neu.
  final _jetzt = ValueNotifier<int>(0);

  Duration _mind(int sek) => widget.intervall.inSeconds >= sek ? widget.intervall : Duration(seconds: sek);

  @override
  void initState() {
    super.initState();
    _alles();
    _takte
      ..add(Timer.periodic(widget.intervall, (_) => _laden()))
      ..add(Timer.periodic(_mind(60), (_) => _ampeln()))
      ..add(Timer.periodic(_mind(30), (_) => _wetterLaden()));
  }

  @override
  void dispose() {
    for (final t in _takte) {
      t.cancel();
    }
    _jetzt.dispose();
    super.dispose();
  }

  void _alles() {
    _laden();
    _ampeln();
    _wetterLaden();
  }

  void _jetztAlles() {
    _alles();
    _jetzt.value++;
  }

  /// Dashboard und UniFi zusammen, wie im Web; bei einem Fehler bleibt das letzte Bild stehen.
  Future<void> _laden() async {
    if (_laedt) return;
    _laedt = true;
    try {
      final (d, u) = await (widget.api.tkNocDashboard(), widget.api.tkNocUnifi()).wait;
      if (!mounted) return;
      setState(() {
        _fehler = null;
        _d = d;
        _u = u;
        final rx = u.wanRx, tx = u.wanTx;
        if (rx != null && tx != null) {
          _rx.add(rx);
          _tx.add(tx);
          if (_rx.length > _verlaufMax) _rx.removeAt(0);
          if (_tx.length > _verlaufMax) _tx.removeAt(0);
        }
      });
    } on ParallelWaitError<(NocDashboard?, NocUnifi?), (AsyncError?, AsyncError?)> catch (e) {
      if (mounted) setState(() => _fehler = (e.errors.$1 ?? e.errors.$2)?.error ?? e);
    } on Object catch (e) {
      if (mounted) setState(() => _fehler = e);
    } finally {
      _laedt = false;
    }
  }

  /// Die Lampen der Mail-Dienste; ohne Antwort bleiben sie, wie sie waren.
  Future<void> _ampeln() async {
    final l = await widget.api.diensteLage();
    if (!mounted || l.mail == null) return;
    setState(() {
      _mail = l.mail;
      _ampelnDa = true;
    });
  }

  Future<void> _wetterLaden() async {
    final w = await widget.api.tkNocWetter();
    if (mounted) setState(() => _wetter = w);
  }

  NocLampe get _mailLampe => !_ampelnDa ? NocLampe.gelb : nocLampe(_mail == true);

  /// Gesamtlampe wie im Web: alle Mail-Lampen grün = grün, eine rot = rot, sonst gelb.
  NocLampe get _gesamt => !_ampelnDa ? NocLampe.gelb : (_mail == true ? NocLampe.gruen : NocLampe.rot);

  Widget _dienst(String id, String name, NocLampe lampe, {String? wert, String titel = ''}) => _mitTitel(
        titel,
        Container(
          key: ValueKey('noc-svc-$id'),
          width: 168,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: _kachelGrund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            NocLed(lampe),
            const SizedBox(width: 8),
            Expanded(child: Text(name, style: const TextStyle(fontSize: 12, color: _text), overflow: TextOverflow.ellipsis)),
            if (wert != null) Flexible(child: Text(wert, style: _fest.copyWith(fontSize: 11, color: _hell), textAlign: TextAlign.right)),
          ]),
        ),
      );

  List<Widget> _dienste() {
    final d = _d;
    final relay = d?.warteschlange('smtp-relay'), pmg = d?.warteschlange('pmg');
    final w = d?.befunde ?? 0;
    return [
      _dienst('pmg', 'PMG', _mailLampe),
      _dienst('mailcow', 'Mailcow', _mailLampe),
      _dienst('smtp2go', 'SMTP2GO', _ampelnDa ? NocLampe.gruen : NocLampe.gelb),
      _dienst('quarantine', 'Quarantäne', _mailLampe),
      _dienst('webmail', 'Webmail', _mailLampe),
      _dienst('wacht', 'Dienstwacht', d == null ? NocLampe.gelb : (w == 0 ? NocLampe.gruen : NocLampe.gelb),
          wert: d == null ? '—' : '$w', titel: d == null ? '' : (w == 0 ? 'keine offenen Meldungen' : '$w offene Meldungen der Dienstwacht')),
      _dienst('nextcloud', 'Nextcloud', d == null ? NocLampe.gelb : nocLampe(d.nextcloudOk), wert: d?.nextcloudWert ?? '—', titel: d?.nextcloudTitel ?? ''),
      _dienst('q-relay', 'Warteschlange Relay', relay?.lampe ?? NocLampe.gelb, wert: relay?.wert ?? '—', titel: relay?.titel ?? ''),
      _dienst('q-pmg', 'Warteschlange PMG', pmg?.lampe ?? NocLampe.gelb, wert: pmg?.wert ?? '—', titel: pmg?.titel ?? ''),
      _dienst('wetter', 'Wetterstation', _wetter?.lampe ?? NocLampe.gelb, wert: _wetter?.wert ?? '—', titel: _wetter?.titel ?? ''),
    ];
  }

  /// Offene Befunde der Dienstwacht, je Host eine Zeile; fehlt ganz, wenn nichts offen ist.
  Widget _wacht(List<NocBefund> liste) {
    final jetzt = widget.jetzt?.call() ?? DateTime.now();
    bool frisch(DateTime? t) => t != null && jetzt.difference(t) < const Duration(days: 1);
    final gruppen = nocWachtGruppen(liste);
    final tag = liste.where((b) => frisch(b.seit)).length;
    return Column(key: const ValueKey('noc-wacht'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NocBlockKopf(lampe: NocLampe.gelb, titel: 'Dienstwacht · offene Befunde', zusatz: '${liste.length} in ${gruppen.length} · $tag seit 24 h'),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: _kachelGrund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final g in gruppen)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _mitTitel(g.knoten, Text(g.host, style: _fest.copyWith(fontSize: 12, color: frisch(g.seit) ? _gelb : _leise))),
                Wrap(spacing: 12, children: [
                  for (final b in g.dienste)
                    Text.rich(
                      TextSpan(style: _fest.copyWith(fontSize: 12, color: _text), children: [
                        TextSpan(text: '${b.unit} '),
                        TextSpan(text: nocDienstZustand(b.zustand), style: TextStyle(color: b.zustand == 'failed' ? _rot : _gelb)),
                        if (b.seit != null) TextSpan(text: ' ${nocSeit(b.seit!, jetzt)}', style: const TextStyle(color: _leise)),
                      ]),
                    ),
                ]),
              ]),
            ),
        ]),
      ),
    ]);
  }

  Widget _zahlMit(String zahl, String text, {Color? farbe}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(zahl, style: farbe == null ? _gross : _gross.copyWith(color: farbe)),
        Text(text, style: _klein),
      ]);

  Widget _mailGitter(NocDashboard? d, NocUnifi? u) {
    final top = d?.topSender ?? const [];
    final topMax = top.fold<int>(1, (m, t) => math.max(m, t.anzahl));
    final anschluesse = u?.anschluesse ?? const <NocPunkt>[];
    final subsysteme = u?.subsysteme ?? const <NocPunkt>[];
    final anschlussText = u?.anschluesseText ?? '';
    return NocGitter(zellen: [
      (
        breit: true,
        kind: NocKachel(key: const ValueKey('noc-outbound'), titel: 'Versand · ${d == null || d.monat.isEmpty ? '—' : d.monat}', kinder: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(d == null ? '—' : nocZahl(d.outTotal), style: _gross),
            const SizedBox(width: 8),
            Text('/ ${d?.outLimit ?? 1000} frei', style: _klein),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: ((d?.outProzent ?? 0) / 100).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: _rand, color: nocFarbe(d?.outLampe ?? NocLampe.gruen)),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('${d?.outProzent ?? '?'}%', style: _klein),
            Text(d?.outZustand ?? '?', style: _klein),
          ]),
          if (d != null) Text(d.outQuelle, style: _klein),
        ]),
      ),
      (
        breit: false,
        kind: NocKachel(key: const ValueKey('noc-relays'), titel: mitFachImmer('Mail-Domains', Wort.mailDomainFach), kinder: [
          Text(d == null ? '—' : '${d.relaysAktiv}', style: _gross),
          Text('${d?.relaysManaged ?? '?'} vom Rosenweg verwaltet · ${d?.relaysSmarthost ?? '?'} über Smarthost', style: _klein),
        ]),
      ),
      (
        breit: true,
        kind: NocKachel(key: const ValueKey('noc-anschluesse'), titel: 'Anschlüsse', kinder: [
          Wrap(spacing: 16, runSpacing: 4, children: [
            // sobald die Liste aus UniFi da ist, zählt sie (wie im Web)
            _zahlMit(d == null && anschluesse.isEmpty ? '—' : '${anschluesse.isNotEmpty ? anschluesse.length : d!.anschluesse}', 'Anschlüsse'),
            _zahlMit(d == null ? '—' : '${d.vpnAktiv}', 'VPN aktiv', farbe: _cyan),
          ]),
          if (anschluesse.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final a in anschluesse) NocPille(a)])),
          const SizedBox(height: 4),
          Text('${d?.vpnVerbunden ?? '?'} VPN verbunden · ${d?.vpnPending ?? '?'} warten${anschlussText.isEmpty ? '' : ' · $anschlussText'}', style: _klein),
        ]),
      ),
      (
        breit: true,
        kind: NocKachel(key: const ValueKey('noc-top'), titel: 'Häufigste Absender (Monat)', rechts: d == null ? '—' : (top.isEmpty ? 'keine Absender' : '${top.length} Domains'), kinder: [
          if (d == null) const Text('lade…', style: _klein),
          if (d != null && top.isEmpty) const Text('Diesen Monat noch keine Mails versandt', style: _klein),
          for (final t in top) NocBalken(name: t.domain, zahl: '${t.anzahl}', anteil: t.anzahl / topMax),
        ]),
      ),
      (
        breit: false,
        kind: NocKachel(key: const ValueKey('noc-pending'), titel: 'Offene Anträge', kinder: [
          Text(d == null ? '—' : '${d.pendingMailbox + d.pendingNetz}', style: _gross),
          Text('${d?.pendingMailbox ?? '?'} Mailbox-Anträge', style: _klein),
          Text('${d?.pendingNetz ?? '?'} Anträge für eigene Netze', style: _klein),
        ]),
      ),
      (
        breit: false,
        kind: const NocKachel(titel: 'Wege der Mail', kinder: [
          Text(':25 › PMG (Eingang)', style: _klein),
          Text(':587/465 › Einliefern (Submission)', style: _klein),
          Text(':993 › IMAPS, durchgereicht', style: _klein),
          Text('› SMTP2GO (Versand)', style: _klein),
        ]),
      ),
      (
        breit: true,
        kind: NocKachel(key: const ValueKey('noc-subsysteme'), titel: 'Teilsysteme', kinder: [
          if (u == null) const Text('lade…', style: _klein),
          if (u != null && subsysteme.isEmpty) const Text('keine Daten', style: _klein),
          if (subsysteme.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [for (final s in subsysteme) NocPille(s)]),
        ]),
      ),
    ]);
  }

  Widget _unifiGitter(NocUnifi? u) {
    final aps = u?.topAps ?? const [];
    final apMax = aps.fold<int>(1, (m, a) => math.max(m, a.clients));
    return NocGitter(zellen: [
      (
        breit: false,
        kind: NocKachel(key: const ValueKey('noc-geraete'), titel: 'Netzgeräte in Betrieb', kinder: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(u == null ? '—' : '${u.geraeteOnline}', style: _gross),
            const SizedBox(width: 8),
            Text('/ ${u?.geraeteGesamt ?? '?'}', style: _klein),
          ]),
          Text('${u?.aps ?? '?'} APs · ${u?.switches ?? '?'} Switches · ${u?.gateways ?? '?'} GW', style: _klein),
        ]),
      ),
      (
        breit: false,
        kind: NocKachel(key: const ValueKey('noc-clients'), titel: 'Verbundene Geräte', kinder: [
          Text(u == null ? '—' : '${u.clients}', style: _gross),
          Text('${u?.clientsWlan ?? '?'} WLAN · ${u?.clientsKabel ?? '?'} Kabel · ${u?.clientsGast ?? '?'} Gast', style: _klein),
        ]),
      ),
      (
        breit: true,
        kind: NocKachel(key: const ValueKey('noc-wan'), titel: 'WAN', kinder: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(u == null ? '—' : (u.wanUp ? 'LÄUFT' : 'AUSFALL'), style: u == null ? _gross : _gross.copyWith(color: u.wanUp ? _gruen : _rot)),
            const SizedBox(width: 12),
            Flexible(child: Text(u?.wanGateway ?? '—', style: _klein, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('EMPFANG', style: _label),
                Text(u?.wanRx == null ? '—' : nocRate(u!.wanRx), style: _mittel.copyWith(color: _cyan)),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('VERSAND', style: _label),
                Text(u?.wanTx == null ? '—' : nocRate(u!.wanTx), style: _mittel.copyWith(color: _gruen)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Container(
            height: 56,
            decoration: BoxDecoration(color: _grund, borderRadius: BorderRadius.circular(6)),
            child: CustomPaint(key: const ValueKey('noc-wan-verlauf'), size: Size.infinite, painter: _WanVerlauf(List.of(_rx), List.of(_tx), _verlaufMax)),
          ),
          Text(u?.wanLaufzeit ?? '—', style: _klein),
        ]),
      ),
      (
        breit: false,
        kind: NocKachel(key: const ValueKey('noc-wlans'), titel: 'WLANs', kinder: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(u == null ? '—' : '${u.wlansAktiv}', style: _gross),
            const SizedBox(width: 8),
            Text('/ ${u?.wlansGesamt ?? '?'} insgesamt', style: _klein),
          ]),
          const Text('werden ausgestrahlt', style: _klein),
        ]),
      ),
      (
        breit: true,
        kind: NocKachel(key: const ValueKey('noc-aps'), titel: 'Meistgenutzte Access Points', rechts: u == null ? '—' : (aps.isEmpty ? 'keine Daten' : '${aps.length} Access Points'), kinder: [
          if (u == null) const Text('lade…', style: _klein),
          if (u != null && aps.isEmpty) const Text('keine Access Points in Betrieb', style: _klein),
          for (final a in aps) NocBalken(name: a.name, zahl: '${a.clients} Geräte', anteil: a.clients / apMax, titel: '${a.name}${a.modell.isEmpty ? '' : ' (${a.modell})'}'),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d, u = _u;
    final fehler = _fehler;
    return Theme(
      data: ThemeData(brightness: Brightness.dark, colorSchemeSeed: _cyan),
      child: ColoredBox(
        color: _grund,
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: _text),
          child: _actions ? TkNocActionsAnsicht(api: widget.api, dienste: widget.dienste, zurueck: () => setState(() => _actions = false)) : ListView(padding: EdgeInsets.all(widget.wandbild ? 24 : 16), children: [
            Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
              Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                KeyedSubtree(key: const ValueKey('noc-gesamt'), child: NocLed(_gesamt)),
                const Text('NETZ · BETRIEB · LAGEBILD', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _hell, letterSpacing: 0.6)),
                _Uhr(utc: widget.wandbild),
              ]),
              Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('lädt alle ${widget.intervall.inSeconds} s neu', style: _klein),
                if (widget.umschalten != null)
                  OutlinedButton(
                    key: const ValueKey('noc-wandbild'),
                    onPressed: widget.umschalten,
                    style: OutlinedButton.styleFrom(foregroundColor: _hell, side: const BorderSide(color: _grau), visualDensity: VisualDensity.compact),
                    child: Text(widget.wandbild ? 'Wandbild aus' : 'Wandbild', style: _fest),
                  ),
                OutlinedButton(
                  onPressed: _jetztAlles,
                  style: OutlinedButton.styleFrom(foregroundColor: _hell, side: const BorderSide(color: _grau), visualDensity: VisualDensity.compact),
                  child: const Text('JETZT LADEN', style: _fest),
                ),
              ]),
            ]),
            // Jeder Eintrag behält seinen Platz in der Liste – sonst würden die Blöcke weiter unten
            // neu angelegt (und lüden doppelt), sobald hier etwas dazukommt.
            if (fehler == null)
              const SizedBox.shrink()
            else
              Container(
                key: const ValueKey('noc-fehler'),
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: const Color(0x66881337), border: Border.all(color: const Color(0xFF9F1239)), borderRadius: BorderRadius.circular(8)),
                child: Text(
                    fehler is KeineBerechtigung
                        ? 'Keine Berechtigung: Das Lagebild ist nur für Technik und Präsident. (${tkFehlerText(fehler)})'
                        : 'Das Lagebild liess sich nicht laden (${tkFehlerText(fehler)}).',
                    style: const TextStyle(color: Color(0xFFFECDD3), fontSize: 13)),
              ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: _dienste()),
            if (d != null && d.wacht.isNotEmpty) _wacht(d.wacht) else const SizedBox.shrink(),
            const SizedBox(height: 16),
            _mailGitter(d, u),
            NocBlockKopf(
              lampe: u == null ? NocLampe.gelb : nocLampe(u.erreichbar),
              titel: 'UniFi · Standort «Default»',
              zusatz: u == null || u.wanIp.isEmpty ? '' : '· ${u.wanIp}',
              fehler: u?.fehlerText ?? '',
            ),
            _unifiGitter(u),
            NocStationenBlock(api: widget.api, intervall: _mind(15), jetzt: _jetzt),
            NocFernwartungBlock(api: widget.api, intervall: _mind(30), jetzt: _jetzt),
            NocAppsBlock(api: widget.api, dienste: widget.dienste, intervall: _mind(60), jetzt: _jetzt),
            NocRunnerBlock(api: widget.api, dienste: widget.dienste, intervall: _mind(20), jetzt: _jetzt, alleLaeufe: () => setState(() => _actions = true)),
            NocServerBlock(api: widget.api, intervall: _mind(30), jetzt: _jetzt),
          ]),
        ),
      ),
    );
  }
}
