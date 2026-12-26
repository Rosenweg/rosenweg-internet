// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik.dart';
import '../daten_technik_anschluss.dart';
import '../daten_technik_appstand.dart';
import '../daten_technik_aufgaben.dart';
import '../daten_technik_berichte.dart';
import '../daten_technik_meldungen.dart';
import '../dienste.dart';
import 'technik_anschluss.dart';
import 'technik_ap.dart';
import 'technik_appstand.dart';
import 'technik_aufgaben.dart';
import 'technik_navi.dart';
import 'technik_mail.dart';
import 'technik_berichte.dart';
import 'technik_meldungen.dart';
import 'technik_netz.dart';
import 'technik_netze.dart';
import 'technik_noc.dart';
import 'technik_ports.dart';
import 'technik_router.dart';
import 'technik_v6.dart';
import 'technik_vpn.dart';
import 'technik_web.dart';
import 'technik_senden.dart';
import '../texte.dart';

/// Technik-Sicht (wie isp-admin.html). Seit Welle D1 zwei Ebenen statt 21 Reitern: «Aufgaben» als
/// Start (alles Offene), darunter fuenf Gruppen mit ihren Seiten ([TechnikNavi]). Die Zaehler der
/// Seiten stehen sofort da; laesst sich einer nicht laden, zeigt die Marke «?» statt nichts.
/// Der Bereich erscheint nur fuer Technik und Praesident (Haupt); die Rechte prueft allein der
/// Server. Die Seite haelt nichts fest: nach Abmelden oder Personenwechsel verschwindet sie
/// samt Inhalt aus dem Baum.
class TechnikSeite extends StatefulWidget {
  const TechnikSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<TechnikSeite> createState() => _TechnikSeiteState();
}

class _TechnikSeiteState extends State<TechnikSeite> {
  /// Offene Seite; «Zur Seite» in den Aufgaben setzt sie.
  final _gewaehlt = ValueNotifier<String>('aufgaben');
  String _vorher = 'aufgaben';

  /// Zaehler je Seite (ID der Seite).
  final _zahl = <String, int>{};

  /// Seiten, deren Zaehler sich nicht laden liess.
  final _unbekannt = <String>{};

  /// Seiten mit Antraegen: ihre Zaehler kommen aus dem Abruf der Aufgaben (ein Abruf fuer alle,
  /// nichts doppelt); zusammen ergeben sie die Zahl bei «Aufgaben».
  static const _antragsSeiten = ['erschliessung', 'allgemein', 'vlan', 'clientrouter', 'portfreigaben', 'rp', 'mail'];

  /// Davon die Seiten, die ihre Zahl nicht selbst melden: nach dem Verlassen neu zaehlen.
  static const _ohneMeldung = {'mail', 'rp'};

  bool get _nurTechnik => tkNurTechnik(widget.api.gruppen?.call() ?? const []);

  void _setze(String id, int? n) {
    if (!mounted) return;
    setState(() {
      if (n == null) {
        _unbekannt.add(id);
      } else {
        _zahl[id] = n;
        _unbekannt.remove(id);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _gewaehlt.addListener(_gewechselt);
    _zaehlerLaden();
  }

  @override
  void dispose() {
    _gewaehlt.dispose();
    super.dispose();
  }

  /// Die Aufgaben sind geladen: daraus die Zaehler aller Seiten mit Antraegen. Liess sich eine Art
  /// nicht laden, bekommt ihre Seite «?» – und damit auch «Aufgaben».
  void _ausAufgaben(TkAufgaben d) {
    if (!mounted) return;
    final je = d.jeSeite;
    setState(() {
      for (final id in _antragsSeiten) {
        final n = je[id];
        if (n == null) {
          _unbekannt.add(id);
        } else {
          _zahl[id] = n;
          _unbekannt.remove(id);
        }
      }
    });
  }

  /// Seite gewechselt. Wurde auf «Mail» oder «Eigene Webadresse» entschieden, erfaehrt es die
  /// Navigation nicht von der Seite: neu zaehlen (ausser es geht zu den Aufgaben – die laden selbst).
  void _gewechselt() {
    final von = _vorher;
    _vorher = _gewaehlt.value;
    if (_ohneMeldung.contains(von) && _gewaehlt.value != 'aufgaben') _aufgabenZaehlen();
  }

  Future<void> _aufgabenZaehlen() async => _ausAufgaben(await widget.api.tkAufgaben(nurTechnik: _nurTechnik));

  Future<void> _einer(String id, Future<int> Function() holen) async {
    try {
      _setze(id, await holen());
    } catch (_) {
      // Den Fehler selbst zeigt die Seite, sobald sie offen ist; hier nur «?» an der Marke.
      _setze(id, null);
    }
  }

  /// Die Zaehler der Seiten ohne Antraege stehen sofort da, nicht erst nach dem Oeffnen. Die der
  /// Seiten mit Antraegen liefert die Startseite «Aufgaben» ([_ausAufgaben]).
  Future<void> _zaehlerLaden() async {
    final api = widget.api;
    await _einer('maint', () async => (await api.tkWartungen()).where((m) => m.status == 'active').length);
    await _einer('pvemsg', () async => (await api.tkHostMeldungen()).ungelesen);
    await _einer('appstand', () async => (await api.tkAppsStand()).veraltet);
    if (_nurTechnik) await _einer('problem', () async => (await api.tkProblemmeldungen()).offen);
  }

  /// «Aufgaben»: Summe der Seiten mit Antraegen; «?» sobald eine davon unbekannt ist.
  int? get _aufgabenZahl => _antragsSeiten.any(_zahl.containsKey) ? _antragsSeiten.fold<int>(0, (n, id) => n + (_zahl[id] ?? 0)) : null;

  TkNaviSeite _seite(String id, String titel, IconData symbol, WidgetBuilder seite, {bool sichtbar = true, String? kurz}) =>
      TkNaviSeite(id: id, titel: titel, kurz: kurz, symbol: symbol, seite: seite, zaehler: _zahl[id], zaehlerUnbekannt: _unbekannt.contains(id), sichtbar: sichtbar);

  Widget _fehler(Object f, VoidCallback nochmals) => TkFehler(fehler: f, nochmals: nochmals);

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    final dienste = widget.dienste;
    return TechnikNavi(
      gewaehlt: _gewaehlt,
      start: TkNaviSeite(
        id: 'aufgaben',
        titel: 'Aufgaben',
        symbol: Icons.inbox_outlined,
        zaehler: _aufgabenZahl,
        zaehlerUnbekannt: _antragsSeiten.any(_unbekannt.contains),
        seite: (_) => TkAufgabenSeite(api: api, dienste: dienste, zurSeite: (id) => _gewaehlt.value = id, geladen: _ausAufgaben),
      ),
      gruppen: [
        TkNaviGruppe(id: 'anschluesse', titel: 'Anschlüsse', symbol: Icons.home_work_outlined, seiten: [
          _seite('anschluesse', 'Anschlüsse', Icons.cable_outlined, (_) => TkErschliessungSeite(api: api, teil: TkErschlTeil.anschluesse)),
          _seite('erschliessung', mitFachImmer('Erschliessung', 'Anträge'), Icons.assignment_outlined, kurz: 'Anträge',
              (_) => TkErschliessungSeite(api: api, teil: TkErschlTeil.antraege, offen: (n) => _setze('erschliessung', n))),
          _seite('allgemein', mitFachImmer('Allgemeine Anschlüsse', 'Ports'), Icons.settings_ethernet, kurz: 'Allgemeine Anschlüsse', (_) => TkAllgemeinSeite(api: api, offen: (n) => _setze('allgemein', n))),
          _seite('ips', mitFachImmer('Feste Adressen', 'Fix-IP'), Icons.pin_drop_outlined, kurz: 'Feste Adressen', (_) => TkFixIpSeite(api: api, fehlerAnzeige: _fehler)),
        ]),
        TkNaviGruppe(id: 'netze', titel: 'Netze', symbol: Icons.lan_outlined, seiten: [
          // Die Verbindungen (VXLAN) stehen auf derselben Seite wie die eigenen Netze
          _seite('vlan', Wort.eigeneNetze, Icons.lan_outlined, (_) => TkNetzSeite(api: api, dienste: dienste, offen: (n) => _setze('vlan', n), fehlerAnzeige: _fehler)),
          _seite('routers', mitFachImmer('Router für eigene Netze', 'Usernetz-Router'), Icons.dns_outlined, kurz: 'Router für eigene Netze', (_) => TkRouterSeite(api: api, fehlerAnzeige: _fehler)),
          _seite('clientrouter', mitFachImmer('IPv6 für eigene Router', '/60'), Icons.router_outlined, kurz: 'IPv6 für eigene Router',
              (_) => TkV6Seite(api: api, offen: (n) => _setze('clientrouter', n), fehlerAnzeige: _fehler)),
          _seite('portfreigaben', mitFachImmer(Wort.vonAussenKurz, Wort.vonAussenFach), Icons.swap_horiz, kurz: Wort.vonAussenKurz,
              (_) => TkPortSeite(api: api, offen: (n) => _setze('portfreigaben', n), fehlerAnzeige: _fehler)),
          _seite('rp', mitFachImmer(Wort.webadresse, Wort.webadresseFach), Icons.alt_route, kurz: Wort.webadresse, (_) => TkWebSeite(api: api, fehlerAnzeige: _fehler)),
        ]),
        TkNaviGruppe(id: 'dienste', titel: 'Dienste', symbol: Icons.widgets_outlined, seiten: [
          _seite('vpn', 'VPN-Konten', Icons.vpn_key_outlined, (_) => TkVpnSeite(api: api, dienste: dienste, fehlerAnzeige: _fehler)),
          _seite('mail', 'Mail (Server und Domains)', Icons.mark_email_read_outlined, kurz: 'Mail', (_) => TkMailSeite(api: api, dienste: dienste, fehlerAnzeige: _fehler)),
          // wlan.html, «Alle WLAN-Passwörter (Admin)»: Technik und Präsident, erst auf Tipp
          _seite('wlanalle', 'WLAN-Passwörter', Icons.wifi_password_outlined, (_) => TkWlanAlleSeite(api: api, dienste: dienste)),
          // accesspoints.html: der Server gibt die Access Points nur der Gruppe Technik
          _seite('accesspoints', 'Access Points', Icons.wifi_tethering, (_) => TkAccessPointsSeite(api: api, dienste: dienste), sichtbar: _nurTechnik),
        ]),
        TkNaviGruppe(id: 'betrieb', titel: 'Betrieb', symbol: Icons.monitor_heart_outlined, seiten: [
          // Das Lagebild aus isp-admin.html (js/noc-cockpit.js)
          _seite('noc', mitFachImmer('Lagebild', 'NOC'), Icons.monitor_heart_outlined, kurz: 'Lagebild', (_) => TkNocReiter(api: api, dienste: dienste)),
          _seite('maint', 'Wartungen', Icons.campaign_outlined, (_) => TkWartungSeite(api: api, laufend: (n) => _setze('maint', n), fehlerAnzeige: _fehler)),
          _seite('pvemsg', 'Host-Meldungen', Icons.dvr_outlined, (_) => TkHostMeldungenSeite(api: api, ungelesen: (n) => _setze('pvemsg', n), fehlerAnzeige: _fehler)),
          _seite('appstand', 'App-Versionen', Icons.system_update_outlined, (_) => TkAppStandSeite(api: api, veraltet: (n) => _setze('appstand', n), fehlerAnzeige: _fehler)),
          // Problemmeldungen und Zugriffsprotokoll gibt der Server nur der Gruppe Technik – der Präsident sieht sie nicht (wie im Web)
          _seite('problem', 'Problemmeldungen', Icons.sos_outlined, (_) => TkProblemSeite(api: api, dienste: dienste, offen: (n) => _setze('problem', n)), sichtbar: _nurTechnik),
          // netzwerk.html: der Server verlangt Admin-Rechte und zeigt sonst 403
          _seite('netzwerk', 'Netzwerk', Icons.hub_outlined, (_) => TkNetzwerkSeite(api: api, dienste: dienste)),
        ]),
        TkNaviGruppe(id: 'nachweise', titel: 'Nachweise', symbol: Icons.fact_check_outlined, seiten: [
          _seite('zugriffe', 'Zugriffsprotokoll', Icons.manage_search, (_) => TkZugriffeSeite(api: api, dienste: dienste), sichtbar: _nurTechnik),
          _seite('verbindungen', 'Verbindungsnachweis', Icons.receipt_long_outlined, (_) => TkVerbindungenSeite(api: api, dienste: dienste)),
          _seite('dmarc', mitFachImmer('Mail-Berichte', 'DMARC'), Icons.verified_user_outlined, kurz: 'Mail-Berichte', (_) => TkDmarcSeite(api: api)),
        ]),
      ],
    );
  }
}

/// Fehler beim Laden einer Technik-Liste: ein 403 als ruhiger Hinweis (die Rolle fehlt oder wurde
/// entzogen), alles andere als Fehler mit «Nochmals».
class TkFehler extends StatelessWidget {
  const TkFehler({super.key, required this.fehler, required this.nochmals});
  final Object fehler;
  final VoidCallback nochmals;

  @override
  Widget build(BuildContext context) {
    if (fehler is KeineBerechtigung) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        const Hinweis('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.', art: HinweisArt.fehler),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: nochmals, child: const Text('Nochmals versuchen'))),
      ]);
    }
    return FehlerAnzeige(text: fehlerText(fehler), nochmals: nochmals);
  }
}

/// Heikle Aktion der Technik: Rueckfrage mit den Folgen, dann ausfuehren. Verlangt der Server die
/// Bestaetigung per E-Mail (Anmeldung mit der Karte), zeigt die Basis den Hinweis dazu.
/// true = ausgefuehrt.
Future<bool> _tkAktion(
  BuildContext context, {
  required String titel,
  required String zusammenfassung,
  required List<String> folgen,
  required Future<void> Function(String? grund) aktion,
  String? grundLabel,
  String ja = 'Bestätigen',
  bool gefaehrlich = true,
}) async {
  try {
    final r = await heikleAktion<bool>(context,
        titel: titel,
        zusammenfassung: zusammenfassung,
        folgen: folgen,
        grundLabel: grundLabel,
        grundPflicht: grundLabel != null,
        ja: ja,
        gefaehrlich: gefaehrlich,
        aktion: (grund) async {
          await aktion(grund);
          return true;
        });
    return r.erledigt;
  } catch (e) {
    if (context.mounted) zeigeFehler(context, e);
    return false;
  }
}

/// «Abschliessen» eines Antrags auf Erschliessung (die positive Handlung: der Anschluss besteht und ist
/// aktiv – das prueft der Server). true = ausgefuehrt, der Aufrufer laedt neu.
Future<bool> tkErschlAbschliessen(BuildContext context, IspApi api, TkErschlAntrag a) => _tkAktion(context,
    titel: 'Antrag abschliessen?',
    zusammenfassung: 'Erschliessung ${a.wohnung ?? '#${a.id}'} als erledigt markieren.',
    folgen: const [
      'Geht nur, wenn der Anschluss für die Wohnung angelegt und aktiv ist.',
      'Die Person sieht den Antrag danach als erledigt.',
    ],
    ja: 'Erledigt',
    gefaehrlich: false,
    aktion: (_) => api.tkErschlErledigen(a.id));

/// «Ablehnen» eines Antrags auf Erschliessung, mit Grund. true = ausgefuehrt, der Aufrufer laedt neu.
Future<bool> tkErschlAblehnen(BuildContext context, IspApi api, TkErschlAntrag a) => _tkAktion(context,
    titel: 'Antrag ablehnen?',
    zusammenfassung: 'Erschliessung ${a.wohnung ?? '#${a.id}'} von ${a.email ?? 'unbekannt'} ablehnen.',
    folgen: const ['Die Person sieht die Ablehnung und den Grund.'],
    grundLabel: 'Grund der Ablehnung (sieht die Person)',
    ja: Tun.ablehnen,
    aktion: (grund) => api.tkErschlAblehnen(a.id, grund ?? ''));

/// «Bewilligen» eines Geraets an einem allgemeinen Anschluss: der Dialog der Seite (Anschluss waehlen,
/// Adresse, Auskunft von UniFi). [daten]: die Liste der allgemeinen Anschluesse aus [TechnikApi.tkAllgemein].
/// true = bewilligt (oder wartet auf die Bestaetigung per E-Mail), der Aufrufer laedt neu.
Future<bool> tkAllgBewilligen(BuildContext context, IspApi api, TkAllgAntrag a, {required TkAllgDaten daten}) async =>
    await tkDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FreigebenDialog(api: api, antrag: a, daten: daten),
    ) ==
    true;

/// «Ablehnen» eines Geraets an einem allgemeinen Anschluss, mit Grund. true = ausgefuehrt, der Aufrufer laedt neu.
Future<bool> tkAllgAblehnen(BuildContext context, IspApi api, TkAllgAntrag a) => _tkAktion(context,
    titel: 'Antrag ablehnen?',
    zusammenfassung: '${a.bezeichnung} (${a.mac}) für ${a.fuer} ablehnen.',
    folgen: const ['Der Bewohner sieht die Ablehnung und den Grund.', 'Am Netz ändert sich nichts.'],
    grundLabel: 'Grund der Ablehnung (sieht der Bewohner)',
    ja: Tun.ablehnen,
    aktion: (grund) => api.tkAllgAblehnen(a.id, grund ?? ''));

/// Was [TkErschliessungSeite] zeigt: beides untereinander (wie bisher), nur die Antraege auf
/// Erschliessung oder nur die Liste der Anschluesse.
enum TkErschlTeil { alles, antraege, anschluesse }

/// Reiter «Erschliessung» (Thema ANSCHLUSS, kein Netzwerk-Antrag): Antraege auf Erschliessung
/// ansehen, abschliessen, ablehnen; darunter alle Anschluesse mit Live-Zustand, erfassen,
/// bearbeiten (mit Adressblock und Reservierungen), loeschen. Mit [teil] nur das eine oder das andere.
class TkErschliessungSeite extends StatefulWidget {
  const TkErschliessungSeite({super.key, required this.api, this.offen, this.teil = TkErschlTeil.alles});
  final IspApi api;

  /// Zahl der offenen Antraege; bei [TkErschlTeil.anschluesse] nicht gemeldet (die Antraege werden dann nicht geladen).
  final ValueChanged<int>? offen;
  final TkErschlTeil teil;

  @override
  State<TkErschliessungSeite> createState() => _TkErschliessungSeiteState();
}

class _TkErschliessungSeiteState extends State<TkErschliessungSeite> {
  List<TkErschlAntrag>? _antraege;
  Object? _fehler;
  List<TkAnschluss>? _anschluesse;
  Object? _anschlussFehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  bool get _mitAntraegen => widget.teil != TkErschlTeil.anschluesse;
  bool get _mitAnschluessen => widget.teil != TkErschlTeil.antraege;

  Future<void> _laden() async {
    setState(() => _fehler = null);
    if (_mitAntraegen) {
      try {
        final a = await widget.api.tkErschliessung();
        if (!mounted) return;
        setState(() => _antraege = a);
        widget.offen?.call(a.where((x) => x.offen).length);
      } catch (e) {
        if (mounted) setState(() => _fehler = e);
        return;
      }
    }
    // Auch wenn nur die Antraege zu sehen sind: «Öffnen und aktiv setzen» braucht die Anschluesse.
    await _anschluesseLaden();
  }

  /// Eigene Anfrage wie im Web: faellt sie aus, bleiben die Antraege stehen.
  Future<void> _anschluesseLaden() async {
    try {
      final s = await widget.api.tkAnschluesse();
      if (!mounted) return;
      setState(() {
        _anschluesse = s;
        _anschlussFehler = null;
      });
    } catch (e) {
      if (mounted) setState(() => _anschlussFehler = e);
    }
  }

  Future<void> _anschlussOeffnen(TkAnschluss a) async {
    if (await zeigeTkAnschluss(context, api: widget.api, anschluss: a) && mounted) await _laden();
  }

  /// «öffnen und aktiv setzen»: der Anschluss, den der Server zum Antrag nennt.
  void _anschlussZuAntrag(TkErschlAntrag a) {
    final s = _anschluesse?.where((x) => x.id == a.anschlussId).firstOrNull;
    if (s == null) return zeigeMeldung(context, 'Der Anschluss #${a.anschlussId} steht nicht in der Liste. Bitte die Seite neu laden.', fehler: true);
    _anschlussOeffnen(s);
  }

  Future<void> _anschlussLoeschen(TkAnschluss s) async {
    final ok = await _tkAktion(context,
        titel: 'Anschluss löschen?',
        zusammenfassung: '${s.wohnung ?? '#${s.id}'} (STWEG ${s.stweg ?? '?'}) · ${s.ort}',
        folgen: const [
          'Der Switch-Port wird zurückgestellt (UniFi/MikroTik).',
          'Reservierungen und weitere Einträge des Anschlusses fallen mit weg.',
          'Geht nicht, solange aktive IPv6-Präfixe für eigene Router oder Geräte an allgemeinen Ports daran hängen.',
        ],
        ja: Tun.loeschen,
        aktion: (_) => widget.api.tkAnschlussLoeschen(s.id!));
    if (ok) await _laden();
  }

  Future<void> _erledigen(TkErschlAntrag a) async {
    if (await tkErschlAbschliessen(context, widget.api, a) && mounted) await _laden();
  }

  Future<void> _ablehnen(TkErschlAntrag a) async {
    if (await tkErschlAblehnen(context, widget.api, a) && mounted) await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return TkFehler(fehler: _fehler!, nochmals: _laden);
    final antraege = _mitAntraegen ? _antraege : const <TkErschlAntrag>[];
    if (antraege == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (_mitAntraegen) ...[
          const Erklaerung('Hier stehen Anträge von Personen, deren Wohnung noch keinen Anschluss hat. '
              'Legen Sie zuerst den Anschluss an und setzen Sie ihn aktiv. Schliessen Sie danach den Antrag hier ab.'),
          const SizedBox(height: 12),
          if (antraege.isEmpty) Text('Keine Anträge.', style: TextStyle(color: f.onSurfaceVariant)),
        ],
        for (final a in antraege)
          Card(
            key: ValueKey('erschl-${a.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(a.wohnung ?? '?', style: t.titleSmall)),
                  StatusSchild(a.statusText, art: a.statusArt),
                ]),
                Text(
                    [
                      '#${a.id}',
                      if (a.stweg != null) 'STWEG ${a.stweg}',
                      '${a.email ?? '–'}${a.rolle != null ? ' (${a.rolle})' : ''}',
                      if (a.erstellt != null) a.erstellt!,
                      if (a.ausgeblendet) 'vom Antragsteller ausgeblendet',
                    ].join(' · '),
                    style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                if (a.kontaktUngueltig)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Kontakt nicht mehr gültig: Der Antragsteller hat heute keinen gültigen Kontakt mehr zu dieser Wohnung.', style: t.bodySmall?.copyWith(color: f.error)),
                  ),
                const SizedBox(height: 4),
                Text('Gewünscht: ${a.artText ?? a.art ?? '–'}'),
                if (a.bemerkung != null) Text(a.bemerkung!, style: t.bodySmall),
                if (a.grund != null) Text('Grund: ${a.grund}', style: t.bodySmall?.copyWith(color: f.error)),
                if (a.offen) ...[
                  const SizedBox(height: 4),
                  if (a.anschlussId != null)
                    Text('Anschluss #${a.anschlussId} besteht schon (${a.anschlussStatus ?? '?'}). Bitte öffnen und aktiv setzen.', style: t.bodySmall?.copyWith(color: RosenwegFarben.warnung))
                  else if (a.anschlussAktiv)
                    Text('Anschluss ist aktiv.', style: t.bodySmall?.copyWith(color: RosenwegFarben.gut)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                      // Wie im Web: bestehenden Anschluss oeffnen, sonst das Formular mit Objekt und Art vorbelegt
                      if (a.anschlussId != null)
                        TextButton(onPressed: () => _anschlussZuAntrag(a), child: const Text('Öffnen und aktiv setzen …'))
                      else if (!a.anschlussAktiv)
                        TextButton(
                          onPressed: () => _anschlussOeffnen(TkAnschluss(wohnungId: a.wohnungId, wohnung: a.wohnung, stweg: a.stweg, typ: a.art)),
                          child: const Text('Anschluss anlegen …'),
                        ),
                      TextButton(onPressed: () => _erledigen(a), child: const Text('Erledigt')),
                      TextButton(onPressed: () => _ablehnen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.ablehnen)),
                    ]),
                  ),
                ],
              ]),
            ),
          ),
        if (_mitAnschluessen) ...[
          if (_mitAntraegen) const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text('Anschlüsse', style: t.titleSmall)),
            FilledButton.icon(onPressed: () => _anschlussOeffnen(const TkAnschluss()), icon: const Icon(Icons.add), label: const Text('Anschluss erfassen')),
          ]),
          const SizedBox(height: 4),
          if (_anschlussFehler != null) ...[
            Text('Die Anschlüsse liessen sich nicht laden (${fehlerText(_anschlussFehler!)}).', style: TextStyle(color: f.error)),
            Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _anschluesseLaden, child: const Text('Nochmals versuchen'))),
          ] else if (_anschluesse == null)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else
            TkAnschlussListe(anschluesse: _anschluesse!, bearbeiten: _anschlussOeffnen, loeschen: _anschlussLoeschen),
        ],
      ]),
    );
  }
}

/// Allgemeine Ports (Thema ANSCHLUSS): Dosen, die zu keiner Wohnung gehoeren, und die Geraete der
/// Bewohner daran. Antraege freigeben, ablehnen, entziehen; Ports erfassen, aendern, loeschen.
class TkAllgemeinSeite extends StatefulWidget {
  const TkAllgemeinSeite({super.key, required this.api, this.offen});
  final IspApi api;
  final ValueChanged<int>? offen;

  @override
  State<TkAllgemeinSeite> createState() => _TkAllgemeinSeiteState();
}

class _TkAllgemeinSeiteState extends State<TkAllgemeinSeite> {
  TkAllgDaten? _daten;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.tkAllgemein();
      if (!mounted) return;
      setState(() => _daten = d);
      widget.offen?.call(d.offen);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _freigeben(TkAllgAntrag a) async {
    if (await tkAllgBewilligen(context, widget.api, a, daten: _daten!) && mounted) await _laden();
  }

  Future<void> _ablehnen(TkAllgAntrag a) async {
    if (await tkAllgAblehnen(context, widget.api, a) && mounted) await _laden();
  }

  Future<void> _entziehen(TkAllgAntrag a) async {
    final ok = await _tkAktion(context,
        titel: 'Bewilligung entziehen?',
        zusammenfassung: '${a.bezeichnung} (${a.mac}, ${a.ip}) für ${a.fuer}.',
        folgen: const [
          'Die feste Adresse wird gelöscht (UniFi); das Gerät verliert sie.',
          'Die MAC verschwindet aus der Liste des allgemeinen Anschlusses.',
          'Zeigt noch eine Portweiterleitung oder ein IPv6-Präfix auf das Gerät, geht das erst, wenn diese gelöscht sind.',
          'Der Bewohner sieht den Grund.',
        ],
        grundLabel: 'Grund (sieht der Bewohner)',
        ja: Tun.entziehen,
        aktion: (grund) => widget.api.tkAllgEntziehen(a.id, grund ?? ''));
    if (ok) await _laden();
  }

  Future<void> _portDialog([TkAllgPort? p]) async {
    final formular = GlobalKey<_PortFormularState>();
    final ok = await zeigeFormularDialog(
      context,
      titel: p == null ? 'Neuer allgemeiner Anschluss' : 'Allgemeinen Anschluss bearbeiten',
      onSpeichern: () async {
        try {
          await tkSenden(context, () => widget.api.tkAllgPortSpeichern(p?.id, formular.currentState!.felder));
        } on BestaetigungPerEmail catch (e) {
          // Anmeldung mit der Karte: gespeichert wird erst nach dem Link in der E-Mail.
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _PortFormular(key: formular, port: p),
    );
    if (ok == true) await _laden();
  }

  Future<void> _portLoeschen(TkAllgPort p) async {
    final ok = await _tkAktion(context,
        titel: 'Allgemeinen Anschluss löschen?',
        zusammenfassung: '„${p.bezeichnung}“ aus der Liste der allgemeinen Anschlüsse löschen.',
        folgen: const [
          'Geht nur ohne Anträge. Sonst unter „Bearbeiten“ stilllegen, damit die Liste der Geräte bleibt.',
          'Am Switch wird nichts umgestellt.',
        ],
        ja: Tun.loeschen,
        aktion: (_) => widget.api.tkAllgPortLoeschen(p.id));
    if (ok) await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return TkFehler(fehler: _fehler!, nochmals: _laden);
    final d = _daten;
    if (d == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const fest = TextStyle(fontFamily: 'monospace');
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Erklaerung('Allgemeine Anschlüsse sind Netzwerkdosen, die zu keiner Wohnung gehören (z. B. Zivilschutz, Veloraum). '
            'Bewohner melden dort eigene Geräte an. '
            'Wenn Sie bewilligen, bekommt das Gerät eine feste Adresse aus dem Bereich der Wohnung und darf an diesen Anschluss. '
            'Am Switch ändert sich dabei nichts: Die Dose stellen Sie von Hand ins Hausnetz der Wohnung.'),
        const SizedBox(height: 12),
        Text('Anträge', style: t.titleSmall),
        const SizedBox(height: 4),
        if (d.antraege.isEmpty) Text('Keine Anträge.', style: TextStyle(color: f.onSurfaceVariant)),
        for (final a in d.antraege)
          Card(
            key: ValueKey('allg-antrag-${a.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(a.bezeichnung, style: t.titleSmall)),
                  StatusSchild(a.statusText, art: a.statusArt),
                ]),
                Text(['#${a.id}', a.fuer, if (a.erstelltVon != null) a.erstelltVon!].join(' · '), style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                const SizedBox(height: 4),
                if (a.portBezeichnung != null)
                  Text(a.portBezeichnung!)
                else
                  Text('Ort (nicht in der Liste): ${a.ort ?? '—'}', style: TextStyle(color: RosenwegFarben.warnung)),
                SelectableText('${a.ip} · ${a.mac}', style: fest.merge(t.bodySmall)),
                if (a.grund != null) Text('Grund: ${a.grund}', style: t.bodySmall?.copyWith(color: f.error)),
                if (a.status == 'beantragt' || a.status == 'aktiv')
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                      if (a.status == 'beantragt') ...[
                        TextButton(onPressed: () => _freigeben(a), child: const Text(Tun.bewilligen)),
                        TextButton(onPressed: () => _ablehnen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.ablehnen)),
                      ] else
                        TextButton(onPressed: () => _entziehen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.entziehen)),
                    ]),
                  ),
              ]),
            ),
          ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text('Allgemeine Anschlüsse und bewilligte Geräte', style: t.titleSmall)),
          FilledButton.icon(onPressed: _portDialog, icon: const Icon(Icons.add), label: const Text('Allgemeinen Anschluss erfassen')),
        ]),
        const SizedBox(height: 4),
        if (d.ports.isEmpty) Text('Noch keine allgemeinen Anschlüsse erfasst.', style: TextStyle(color: f.onSurfaceVariant)),
        for (final p in d.ports)
          Opacity(
            key: ValueKey('allg-port-${p.id}'),
            opacity: p.aktiv ? 1 : 0.6,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.bezeichnung, style: t.titleSmall),
                  Text(p.ort, style: fest.merge(t.bodySmall?.copyWith(color: f.onSurfaceVariant))),
                  if (p.notiz != null) Text(p.notiz!, style: t.bodySmall),
                  const SizedBox(height: 4),
                  if (p.geraete.isEmpty)
                    Text('Keine bewilligten Geräte.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant, fontStyle: FontStyle.italic))
                  else
                    for (final g in p.geraete)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('${g.mac} · ${g.ip} · ${g.bezeichnung}${g.wohnung != null ? ' · ${g.wohnung}' : ''}', style: t.bodySmall),
                      ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
                      TextButton(onPressed: () => _portDialog(p), child: const Text('Bearbeiten')),
                      TextButton(onPressed: () => _portLoeschen(p), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// «Gerät freigeben» wie im Web: Port waehlen, Adresse (aenderbar), Auskunft von UniFi, wo das
/// Geraet haengt; bei Abweichung nur mit ausdruecklichem Haken. Der Dialog sagt, was passiert.
class _FreigebenDialog extends StatefulWidget {
  const _FreigebenDialog({required this.api, required this.antrag, required this.daten});
  final IspApi api;
  final TkAllgAntrag antrag;
  final TkAllgDaten daten;

  @override
  State<_FreigebenDialog> createState() => _FreigebenDialogState();
}

class _FreigebenDialogState extends State<_FreigebenDialog> {
  late final _ip = TextEditingController(text: widget.antrag.ip);
  late int? _port = widget.daten.ports.any((p) => p.aktiv && p.id == widget.antrag.portId) ? widget.antrag.portId : null;
  TkGesehen? _gesehen;
  String? _gesehenFehler;
  bool _fragt = false;
  bool _abweichungZeigen = false;
  bool _abweichungOk = false;
  bool _arbeitet = false;
  String? _fehler;
  int _runde = 0;

  @override
  void initState() {
    super.initState();
    _nachsehen();
  }

  @override
  void dispose() {
    _ip.dispose();
    super.dispose();
  }

  /// Wo sieht UniFi das Geraet, und passt das zum gewaehlten Port?
  Future<void> _nachsehen() async {
    final runde = ++_runde;
    setState(() {
      _fragt = true;
      _gesehen = null;
      _gesehenFehler = null;
      _abweichungZeigen = false;
      _abweichungOk = false;
    });
    try {
      final g = await widget.api.tkAllgGesehen(widget.antrag.id, port: _port);
      if (!mounted || runde != _runde) return;
      setState(() {
        _gesehen = g;
        _abweichungZeigen = g.abweichung;
        _fragt = false;
      });
    } catch (e) {
      if (!mounted || runde != _runde) return;
      setState(() {
        _gesehenFehler = 'UniFi liess sich nicht fragen, wo das Gerät hängt (${fehlerText(e)}).';
        _fragt = false;
      });
    }
  }

  Future<void> _senden() async {
    final port = _port;
    if (port == null) return setState(() => _fehler = 'Bitte den allgemeinen Anschluss wählen.');
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await tkSenden(context, () => widget.api.tkAllgFreigeben(widget.antrag.id, port: port, ip: _ip.text.trim(), abweichungOk: _abweichungOk));
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      // Anmeldung mit der Karte: die Aktion wartet auf den Link in der E-Mail.
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _arbeitet = false;
        // Der Server hat beim Freigeben frisch nachgesehen: Abweichung zeigen und bestaetigen lassen.
        if (tkAbweichungVerlangt(e)) _abweichungZeigen = true;
        _fehler = fehlerSatz(e).satz;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const rahmen = OutlineInputBorder();
    final g = _gesehen;
    final ports = [for (final p in widget.daten.ports) if (p.aktiv) p];
    final gewaehlt = widget.daten.ports.where((p) => p.id == _port).firstOrNull;
    final andere = {
      for (final x in gewaehlt?.geraete ?? const <TkAllgGeraet>[])
        if (x.wohnung != null && x.wohnung != a.wohnung) x.wohnung!,
    };
    final gesehenFarbe = g == null
        ? f.onSurfaceVariant
        : g.fremd
            ? f.error
            : g.abweichung
                ? RosenwegFarben.warnung
                : g.passt
                    ? RosenwegFarben.gut
                    : f.onSurfaceVariant;
    return AlertDialog(
      title: const Text('Gerät bewilligen'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.bezeichnung} (${a.mac}) für ${a.fuer}. Wenn Sie bewilligen, bekommt das Gerät eine feste Adresse aus dem Bereich der Wohnung (UniFi) und darf an diesen Anschluss. '
                'Am Switch ändert sich nichts, auch nicht an der Dose der Wohnung.', style: t.bodySmall),
            if (a.portId == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Ort laut Antrag: ${a.ort ?? '—'}. Fehlt der Anschluss in der Liste, zuerst „Allgemeinen Anschluss erfassen“.', style: t.bodySmall?.copyWith(color: RosenwegFarben.warnung)),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _port,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Allgemeiner Anschluss', border: rahmen),
              items: [for (final p in ports) DropdownMenuItem(value: p.id, child: Text(p.bezeichnung, overflow: TextOverflow.ellipsis))],
              onChanged: _arbeitet
                  ? null
                  : (v) {
                      setState(() => _port = v);
                      _nachsehen();
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ip,
              autocorrect: false,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: const InputDecoration(labelText: 'Adresse (vom Bewohner gewählt, änderbar)', border: rahmen),
            ),
            const SizedBox(height: 12),
            Text(
                'Die Dose von Hand ins Hausnetz der Wohnung stellen${g?.blockVlan != null ? ' (VLAN ${g!.blockVlan})' : ''}. Nur dort wirkt die feste Adresse. Darum: nur eine Wohnung je Dose.'
                '${andere.isEmpty ? '' : ' Achtung: an dieser Dose ist schon ein Gerät von ${andere.join(', ')} bewilligt.'}',
                style: t.bodySmall?.copyWith(color: andere.isEmpty ? null : RosenwegFarben.warnung)),
            const SizedBox(height: 8),
            Text(
                _fragt
                    ? 'UniFi wird gefragt, wo das Gerät hängt …'
                    : _gesehenFehler ?? '${g?.text ?? ''}${g?.fremd == true ? ' Bewilligen ist so nicht möglich.' : ''}',
                style: t.bodySmall?.copyWith(color: gesehenFarbe, fontWeight: g?.fremd == true ? FontWeight.w600 : null)),
            if (_abweichungZeigen)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text('Trotzdem bewilligen – ich habe geprüft, dass das Gerät an diesen Anschluss gehört.', style: t.bodySmall),
                value: _abweichungOk,
                onChanged: _arbeitet ? null : (v) => setState(() => _abweichungOk = v ?? false),
              ),
            if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(false), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Bewillige …' : Tun.bewilligen)),
      ],
    );
  }
}

/// Felder eines allgemeinen Ports (erfassen und bearbeiten), wie im Web.
class _PortFormular extends StatefulWidget {
  const _PortFormular({super.key, this.port});
  final TkAllgPort? port;

  @override
  State<_PortFormular> createState() => _PortFormularState();
}

class _PortFormularState extends State<_PortFormular> {
  late final _bez = TextEditingController(text: widget.port?.bezeichnung ?? '');
  late final _haus = TextEditingController(text: widget.port?.haus ?? '');
  late final _sw = TextEditingController(text: widget.port?.switchName ?? '');
  late final _port = TextEditingController(text: widget.port?.switchPort ?? '');
  late final _notiz = TextEditingController(text: widget.port?.notiz ?? '');
  late bool _aktiv = widget.port?.aktiv ?? true;

  Map<String, dynamic> get felder => {
        'bezeichnung': _bez.text,
        'haus': _haus.text,
        'switch_name': _sw.text,
        'switch_port': _port.text,
        'notiz': _notiz.text,
        'aktiv': _aktiv,
      };

  @override
  void dispose() {
    for (final c in [_bez, _haus, _sw, _port, _notiz]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const rahmen = OutlineInputBorder();
    return FormularRaster(spalten: 3, children: [
      RasterZelle(
        spanne: 3,
        child: TextField(
          controller: _bez,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Bezeichnung (so sehen sie die Bewohner)', hintText: 'z. B. Zivilschutz Nord, Dose 3', border: rahmen),
        ),
      ),
      TextField(controller: _haus, decoration: const InputDecoration(labelText: 'Haus', border: rahmen)),
      TextField(controller: _sw, maxLength: 120, decoration: const InputDecoration(labelText: 'Switch', border: rahmen)),
      TextField(controller: _port, maxLength: 3, decoration: const InputDecoration(labelText: 'Port', border: rahmen)),
      RasterZelle(
        spanne: 3,
        child: TextField(controller: _notiz, maxLength: 500, maxLines: 2, decoration: const InputDecoration(labelText: 'Notiz (nur Technik)', border: rahmen)),
      ),
      RasterZelle(
        spanne: 3,
        child: CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('aktiv (Bewohner können ihn wählen)'),
          value: _aktiv,
          onChanged: (n) => setState(() => _aktiv = n ?? true),
        ),
      ),
    ]);
  }
}
