// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik.dart';
import '../daten_technik_anschluss.dart';
import '../daten_technik_appstand.dart';
import '../daten_technik_berichte.dart';
import '../daten_technik_meldungen.dart';
import '../daten_technik_netze.dart';
import '../daten_technik_ports.dart';
import '../daten_technik_v6.dart';
import '../dienste.dart';
import 'technik_anschluss.dart';
import 'technik_ap.dart';
import 'technik_appstand.dart';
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

/// Technik-Sicht (wie isp-admin.html): Reiter wie im Web, je mit Zaehler der offenen Antraege.
/// Der Reiter erscheint nur fuer Technik und Praesident (Haupt); die Rechte prueft allein der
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
  int _erschl = 0;
  int _netze = 0;
  int _pf = 0;
  int _v6 = 0;
  int _allg = 0;
  int _maint = 0;
  int _pve = 0;
  int _appstand = 0;
  int _problem = 0;

  bool get _nurTechnik => tkNurTechnik(widget.api.gruppen?.call() ?? const []);

  void _zaehler(void Function() setzen) {
    if (mounted) setState(setzen);
  }

  @override
  void initState() {
    super.initState();
    _zaehlerLaden();
  }

  /// Wie im Web stehen die Zaehler aller Reiter sofort da, nicht erst nach dem Oeffnen. Fehler
  /// zeigt der Reiter selbst, sobald er offen ist.
  Future<void> _zaehlerLaden() async {
    try {
      final d = await widget.api.tkAllgemein();
      _zaehler(() => _allg = d.offen);
    } catch (_) {}
    try {
      final d = await widget.api.tkNetzAntraege();
      _zaehler(() => _netze = d.where((x) => x.offen).length);
    } catch (_) {}
    try {
      final d = await widget.api.tkPortfreigaben();
      _zaehler(() => _pf = d.offen);
    } catch (_) {}
    try {
      final d = await widget.api.tkV6Antraege();
      _zaehler(() => _v6 = d.offen);
    } catch (_) {}
    try {
      final d = await widget.api.tkWartungen();
      _zaehler(() => _maint = d.where((m) => m.status == 'active').length);
    } catch (_) {}
    try {
      final d = await widget.api.tkHostMeldungen();
      _zaehler(() => _pve = d.ungelesen);
    } catch (_) {}
    try {
      final d = await widget.api.tkAppsStand();
      _zaehler(() => _appstand = d.veraltet);
    } catch (_) {}
    if (_nurTechnik) {
      try {
        final d = await widget.api.tkProblemmeldungen();
        _zaehler(() => _problem = d.offen);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) => ReiterBereich(seiten: [
        ReiterSeite(
          reiter: ReiterEintrag(id: 'erschliessung', titel: 'Erschliessung', symbol: Icons.home_work_outlined, zaehler: _erschl),
          seite: (_) => TkErschliessungSeite(api: widget.api, offen: (n) => _zaehler(() => _erschl = n)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'vlan', titel: Wort.eigeneNetze, symbol: Icons.lan_outlined, zaehler: _netze),
          seite: (_) => TkNetzSeite(
              api: widget.api, dienste: widget.dienste, offen: (n) => _zaehler(() => _netze = n), fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'portfreigaben', titel: mitFach(Wort.vonAussenKurz, Wort.vonAussenFach), symbol: Icons.swap_horiz, zaehler: _pf),
          seite: (_) => TkPortSeite(api: widget.api, offen: (n) => _zaehler(() => _pf = n), fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'clientrouter', titel: mitFach('IPv6 für eigene Router', '/60'), symbol: Icons.router_outlined, zaehler: _v6),
          seite: (_) => TkV6Seite(api: widget.api, offen: (n) => _zaehler(() => _v6 = n), fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'allgemein', titel: mitFach('Allgemeine Anschlüsse', 'Ports'), symbol: Icons.settings_ethernet, zaehler: _allg),
          seite: (_) => TkAllgemeinSeite(api: widget.api, offen: (n) => _zaehler(() => _allg = n)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'ips', titel: mitFach('Feste Adressen', 'Fix-IP'), symbol: Icons.pin_drop_outlined),
          seite: (_) => TkFixIpSeite(api: widget.api, fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'rp', titel: mitFach(Wort.webadresse, Wort.webadresseFach), symbol: Icons.alt_route),
          seite: (_) => TkWebSeite(api: widget.api, fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'routers', titel: mitFach('Router für eigene Netze', 'Usernetz-Router'), symbol: Icons.dns_outlined),
          seite: (_) => TkRouterSeite(api: widget.api, fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: const ReiterEintrag(id: 'vpn', titel: 'VPN-Konten', symbol: Icons.vpn_key_outlined),
          seite: (_) => TkVpnSeite(api: widget.api, dienste: widget.dienste, fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'mail', titel: 'Mail (Server und Domains)', symbol: Icons.mark_email_read_outlined),
          seite: (_) => TkMailSeite(api: widget.api, dienste: widget.dienste, fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'maint', titel: 'Wartungen', symbol: Icons.campaign_outlined, zaehler: _maint),
          seite: (_) => TkWartungSeite(api: widget.api, laufend: (n) => _zaehler(() => _maint = n), fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'pvemsg', titel: 'Host-Meldungen', symbol: Icons.dvr_outlined, zaehler: _pve),
          seite: (_) => TkHostMeldungenSeite(api: widget.api, ungelesen: (n) => _zaehler(() => _pve = n), fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'appstand', titel: 'App-Versionen', symbol: Icons.system_update_outlined, zaehler: _appstand),
          seite: (_) => TkAppStandSeite(api: widget.api, veraltet: (n) => _zaehler(() => _appstand = n), fehlerAnzeige: (f, nochmals) => TkFehler(fehler: f, nochmals: nochmals)),
        ),
        // Problemmeldungen und Zugriffsprotokoll gibt der Server nur der Gruppe Technik – der Präsident sieht die Reiter nicht (wie im Web)
        ReiterSeite(
          reiter: ReiterEintrag(id: 'problem', titel: 'Problemmeldungen', symbol: Icons.sos_outlined, zaehler: _problem, sichtbar: _nurTechnik),
          seite: (_) => TkProblemSeite(api: widget.api, dienste: widget.dienste, offen: (n) => _zaehler(() => _problem = n)),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'zugriffe', titel: 'Zugriffsprotokoll', symbol: Icons.manage_search, sichtbar: _nurTechnik),
          seite: (_) => TkZugriffeSeite(api: widget.api, dienste: widget.dienste),
        ),
        // accesspoints.html: der Server gibt die Access Points nur der Gruppe Technik
        ReiterSeite(
          reiter: ReiterEintrag(id: 'accesspoints', titel: 'Access Points', symbol: Icons.wifi_tethering, sichtbar: _nurTechnik),
          seite: (_) => TkAccessPointsSeite(api: widget.api, dienste: widget.dienste),
        ),
        // wlan.html, «Alle WLAN-Passwörter (Admin)»: Technik und Präsident, erst auf Tipp
        ReiterSeite(
          reiter: const ReiterEintrag(id: 'wlanalle', titel: 'WLAN-Passwörter', symbol: Icons.wifi_password_outlined),
          seite: (_) => TkWlanAlleSeite(api: widget.api, dienste: widget.dienste),
        ),
        // verbindungen.html, dmarc.html, netzwerk.html: der Server verlangt Admin-Rechte und zeigt sonst 403
        ReiterSeite(
          reiter: const ReiterEintrag(id: 'verbindungen', titel: 'Verbindungsnachweis', symbol: Icons.receipt_long_outlined),
          seite: (_) => TkVerbindungenSeite(api: widget.api, dienste: widget.dienste),
        ),
        ReiterSeite(
          reiter: ReiterEintrag(id: 'dmarc', titel: mitFach('Mail-Berichte', 'DMARC'), symbol: Icons.verified_user_outlined),
          seite: (_) => TkDmarcSeite(api: widget.api),
        ),
        ReiterSeite(
          reiter: const ReiterEintrag(id: 'netzwerk', titel: 'Netzwerk', symbol: Icons.hub_outlined),
          seite: (_) => TkNetzwerkSeite(api: widget.api, dienste: widget.dienste),
        ),
        // Das Lagebild aus isp-admin.html (js/noc-cockpit.js); im Web steht es über den Reitern
        ReiterSeite(
          reiter: ReiterEintrag(id: 'noc', titel: mitFach('Lagebild', 'NOC'), symbol: Icons.monitor_heart_outlined),
          seite: (_) => TkNocReiter(api: widget.api, dienste: widget.dienste),
        ),
      ]);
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

/// Reiter «Erschliessung» (Thema ANSCHLUSS, kein Netzwerk-Antrag): Antraege auf Erschliessung
/// ansehen, abschliessen, ablehnen; darunter alle Anschluesse mit Live-Zustand, erfassen,
/// bearbeiten (mit Adressblock und Reservierungen), loeschen.
class TkErschliessungSeite extends StatefulWidget {
  const TkErschliessungSeite({super.key, required this.api, this.offen});
  final IspApi api;
  final ValueChanged<int>? offen;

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

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final a = await widget.api.tkErschliessung();
      if (!mounted) return;
      setState(() => _antraege = a);
      widget.offen?.call(a.where((x) => x.offen).length);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
      return;
    }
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
    final ok = await _tkAktion(context,
        titel: 'Antrag abschliessen?',
        zusammenfassung: 'Erschliessung ${a.wohnung ?? '#${a.id}'} als erledigt markieren.',
        folgen: const [
          'Geht nur, wenn der Anschluss für die Wohnung angelegt und aktiv ist.',
          'Die Person sieht den Antrag danach als erledigt.',
        ],
        ja: 'Erledigt',
        gefaehrlich: false,
        aktion: (_) => widget.api.tkErschlErledigen(a.id));
    if (ok) await _laden();
  }

  Future<void> _ablehnen(TkErschlAntrag a) async {
    final ok = await _tkAktion(context,
        titel: 'Antrag ablehnen?',
        zusammenfassung: 'Erschliessung ${a.wohnung ?? '#${a.id}'} von ${a.email ?? 'unbekannt'} ablehnen.',
        folgen: const ['Die Person sieht die Ablehnung und den Grund.'],
        grundLabel: 'Grund der Ablehnung (sieht die Person)',
        ja: Tun.ablehnen,
        aktion: (grund) => widget.api.tkErschlAblehnen(a.id, grund ?? ''));
    if (ok) await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return TkFehler(fehler: _fehler!, nochmals: _laden);
    final antraege = _antraege;
    if (antraege == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Erklaerung('Hier stehen Anträge von Personen, deren Wohnung noch keinen Anschluss hat. '
            'Lege zuerst den Anschluss an und setze ihn aktiv. Schliesse danach den Antrag hier ab.'),
        const SizedBox(height: 12),
        if (antraege.isEmpty) Text('Keine Anträge.', style: TextStyle(color: f.onSurfaceVariant)),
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
        const SizedBox(height: 16),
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
    final ok = await tkDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FreigebenDialog(api: widget.api, antrag: a, daten: _daten!),
    );
    if (ok == true) await _laden();
  }

  Future<void> _ablehnen(TkAllgAntrag a) async {
    final ok = await _tkAktion(context,
        titel: 'Antrag ablehnen?',
        zusammenfassung: '${a.bezeichnung} (${a.mac}) für ${a.fuer} ablehnen.',
        folgen: const ['Der Bewohner sieht die Ablehnung und den Grund.', 'Am Netz ändert sich nichts.'],
        grundLabel: 'Grund der Ablehnung (sieht der Bewohner)',
        ja: Tun.ablehnen,
        aktion: (grund) => widget.api.tkAllgAblehnen(a.id, grund ?? ''));
    if (ok) await _laden();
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
            'Wenn du bewilligst, bekommt das Gerät eine feste Adresse aus dem Bereich der Wohnung und darf an diesen Anschluss. '
            'Am Switch ändert sich dabei nichts: Die Dose stellst du von Hand ins Hausnetz der Wohnung.'),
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
            Text('${a.bezeichnung} (${a.mac}) für ${a.fuer}. Wenn du bewilligst, bekommt das Gerät eine feste Adresse aus dem Bereich der Wohnung (UniFi) und darf an diesen Anschluss. '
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
