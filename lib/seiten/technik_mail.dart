// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_mail.dart';
import '../daten_technik_ports.dart' show tkZeit;
import '../daten_web.dart';
import '../dienste.dart';
import 'technik_liste.dart';
import 'technik_senden.dart';
import '../texte.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');
const _sogo = 'https://mailcow.rosenweg9.ch/SOGo';

/// Rueckfrage mit den Folgen, dann ausfuehren. `gefragt` = der Server wurde gefragt (auch bei einem
/// Fehler; der Aufrufer laedt neu), `wert` = das Ergebnis oder null (Fehler, wartet auf die Bestaetigung per E-Mail).
Future<({bool gefragt, T? wert})> _mailAktion<T extends Object>(
  BuildContext context, {
  required String titel,
  required String zusammenfassung,
  required List<String> folgen,
  required Future<T> Function(String grund) aktion,
  required String ja,
  bool gefaehrlich = true,
  String? grundLabel,
}) async {
  T? wert;
  try {
    final r = await heikleAktion<T>(context,
        titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, ja: ja, gefaehrlich: gefaehrlich, grundLabel: grundLabel, aktion: (g) => aktion((g ?? '').trim()));
    if (r.abgebrochen) return (gefragt: false, wert: null);
    wert = r.wert;
  } catch (e) {
    if (context.mounted) tkZeigeFehler(context, e);
  }
  return (gefragt: true, wert: wert);
}

/// Passwort einer geteilten Mailbox: nur auf Tipp, mit Bildschirmschutz, nie gespeichert.
Future<void> _mailPasswortZeigen(BuildContext context, Dienste dienste, String adresse, String passwort) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(adresse),
        content: Geheim(
          schutz: dienste.schutz,
          kind: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Passwort der geteilten Mailbox. Sicher notieren (Passwortmanager) und nur den Berechtigten weitergeben.'),
            const SizedBox(height: 12),
            SelectableText(passwort, style: const TextStyle(fontFamily: 'monospace', fontSize: 18)),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: passwort));
              if (ctx.mounted) zeigeMeldung(ctx, 'Kopiert.');
            },
            child: const Text('Kopieren'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fertig')),
        ],
      ),
    );

/// Nach Bewilligen, Erstellen, Passwort neu: geteilte Mailbox = Passwort zeigen; sonst nur der Satz,
/// dass es fuer die Person bereitliegt (der Server schickt es der Technik dann gar nicht).
Future<void> _mailErgebnisZeigen(BuildContext context, Dienste dienste, TkMailboxErgebnis e, {required String sonst}) async {
  if (!context.mounted) return;
  final pw = e.passwort;
  if (pw != null) {
    await _mailPasswortZeigen(context, dienste, e.adresse, pw);
  } else {
    zeigeMeldung(context, sonst);
  }
}

/// «Bewilligen» einer Mailbox: Rueckfrage der Seite (mit Notiz), dann legt der Server sie an. Bei einer
/// geteilten Mailbox zeigt die Funktion danach das Anfangspasswort ([dienste]: Bildschirmschutz).
/// true = der Server wurde gefragt, der Aufrufer laedt neu. Mit [neuLaden] laedt die Funktion selbst,
/// bevor das Ergebnis erscheint (so macht es die Seite) – der Aufrufer laedt dann nicht nochmals.
Future<bool> tkMailboxBewilligen(BuildContext context, IspApi api, TkMailbox m, {required Dienste dienste, Future<void> Function()? neuLaden}) async {
  final r = await _mailAktion<TkMailboxErgebnis>(context,
      titel: 'Mailbox bewilligen?',
      zusammenfassung: '${m.adresse} · Antrag von ${m.antragsteller ?? '?'}',
      folgen: [
        'Die Mailbox wird sofort im Mailserver angelegt (${m.quotaMb} MB).',
        m.geteilt ? 'Geteilte Mailbox: das Anfangspasswort wird Ihnen danach gezeigt.' : 'Das Anfangspasswort liegt danach für die Person unter «Mail» bereit; die Technik sieht es nicht.',
      ],
      ja: Tun.bewilligen,
      gefaehrlich: false,
      grundLabel: 'Notiz (optional)',
      aktion: (g) => api.tkMailboxGenehmigen(m.id, g));
  if (!r.gefragt) return false;
  if (context.mounted) await neuLaden?.call();
  final e = r.wert;
  if (e != null && context.mounted) await _mailErgebnisZeigen(context, dienste, e, sonst: 'Mailbox ${m.adresse} angelegt. Das Anfangspasswort liegt für die Person bereit.');
  return true;
}

/// «Ablehnen» eines Mailbox-Antrags, mit Grund. true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkMailboxAblehnen(BuildContext context, IspApi api, TkMailbox m) async => (await _mailAktion<bool>(context,
        titel: 'Mailbox-Antrag ablehnen?',
        zusammenfassung: '${m.adresse} · Antrag von ${m.antragsteller ?? '?'}',
        folgen: const ['Der Antrag wird abgelehnt; es wird keine Mailbox angelegt.', 'Der Grund steht danach beim Antrag.'],
        ja: Tun.ablehnen,
        grundLabel: 'Grund der Ablehnung',
        aktion: (g) async {
          await api.tkMailboxAblehnen(m.id, g);
          return true;
        }))
    .gefragt;

/// «Bewilligen» einer eigenen Mail-Domain (Mail-Relay): Rueckfrage der Seite, dann schaltet der Server sie ein.
/// true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkMailDomainBewilligen(BuildContext context, IspApi api, TkMailRelay r) async => (await _mailAktion<bool>(context,
        titel: 'Eigene Mail-Domain bewilligen?',
        zusammenfassung: '${r.domain} · Besitzer ${r.besitzer ?? '—'}',
        folgen: ['Die Mail-Domain wird bewilligt und sofort eingeschaltet (Mail-Relay).', 'Mailfilter und TCP-Relay verbinden danach zu: ${r.ziele.join(', ')}'],
        ja: Tun.bewilligen,
        gefaehrlich: false,
        aktion: (_) async {
          await api.tkMailRelayGenehmigen(r.id);
          return true;
        }))
    .gefragt;

/// Reiter «Mailserver/PMG» der Technik: Stand von Mailfilter und Postfach-Server, Mail-Relays aller
/// und Mailbox-Antraege samt Mailboxen. Alles Netzwirksame fragt nach; Passwoerter geteilter Mailboxen
/// erscheinen nur auf Tipp, mit Bildschirmschutz, und werden nie gespeichert.
class TkMailSeite extends StatefulWidget {
  const TkMailSeite({super.key, required this.api, required this.dienste, required this.fehlerAnzeige});
  final IspApi api;
  final Dienste dienste;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  @override
  State<TkMailSeite> createState() => _TkMailSeiteState();
}

class _TkMailSeiteState extends State<TkMailSeite> {
  List<TkMailRelay>? _relays;
  List<TkMailbox>? _boxen;
  DnsInfo? _dns;
  bool? _laeuft;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await Future.wait<Object>([widget.api.tkMailRelays(), widget.api.tkMailboxen()]);
      if (!mounted) return;
      setState(() {
        _relays = r[0] as List<TkMailRelay>;
        _boxen = r[1] as List<TkMailbox>;
      });
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
      return;
    }
    // Nur Anzeige: fehlt sie, bleiben die Listen stehen
    final lage = await widget.api.diensteLage();
    if (mounted) setState(() => _laeuft = lage.mail);
    try {
      final d = await widget.api.dnsInfo();
      if (mounted) setState(() => _dns = d);
    } catch (_) {}
  }

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden. Liefert das Ergebnis
  /// oder null (abgebrochen, Fehler, wartet auf die Bestaetigung per E-Mail).
  Future<T?> _aktion<T extends Object>({
    required String titel,
    required String zusammenfassung,
    required List<String> folgen,
    required Future<T> Function(String grund) aktion,
    required String ja,
    bool gefaehrlich = true,
    String? grundLabel,
  }) async {
    final r = await _mailAktion<T>(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, aktion: aktion, ja: ja, gefaehrlich: gefaehrlich, grundLabel: grundLabel);
    if (!r.gefragt) return null;
    if (mounted) await _laden();
    return r.wert;
  }

  /// Ohne Rueckfrage (nur Abfragen): ausfuehren, Meldung, neu laden.
  Future<void> _still(Future<String?> Function() aktion) async {
    try {
      final text = await tkSenden(context, aktion);
      if (mounted && text != null) zeigeMeldung(context, text);
    } on BestaetigungPerEmail catch (e) {
      if (mounted) await zeigeEmailBestaetigung(context, e);
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
    }
    if (mounted) await _laden();
  }

  Future<void> _passwortZeigen(String adresse, String passwort) => _mailPasswortZeigen(context, widget.dienste, adresse, passwort);

  Future<void> _ergebnisZeigen(TkMailboxErgebnis e, {required String sonst}) => _mailErgebnisZeigen(context, widget.dienste, e, sonst: sonst);

  // ── Mail-Relays ──────────────────────────────────────────────────────────

  Future<void> _relayDialog([TkMailRelay? r]) async {
    final formular = GlobalKey<_RelayFormularState>();
    String? smarthostFehler;
    final ok = await zeigeFormularDialog(
      context,
      titel: mitFachImmer(r == null ? 'Eigene Mail-Domain erfassen' : 'Eigene Mail-Domain bearbeiten', Wort.mailDomainFach),
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        try {
          final e = await tkSenden(context, () => widget.api.tkMailRelaySpeichern(r?.id, s.felder, smarthost: s.smarthost, smarthostBisher: r?.smarthost ?? false));
          smarthostFehler = e.smarthostFehler;
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _RelayFormular(key: formular, relay: r, dns: _dns),
    );
    if (ok != true || !mounted) return;
    final sf = smarthostFehler;
    if (sf != null) zeigeMeldung(context, 'Gespeichert. Der Versand über den Rosenweg (Smarthost) liess sich aber nicht umschalten: $sf', fehler: true);
    await _laden();
  }

  Future<void> _relayGenehmigen(TkMailRelay r) async {
    if (await tkMailDomainBewilligen(context, widget.api, r) && mounted) await _laden();
  }

  Future<void> _relayLoeschen(TkMailRelay r) => _aktion<bool>(
      titel: 'Eigene Mail-Domain löschen?',
      zusammenfassung: '${r.domain} › ${r.zielHost}:${r.zielPort}',
      folgen: const ['Der Eintrag wird gelöscht – das Relay für diese Domain gibt es danach nicht mehr.', 'Rückgängig machen lässt sich das nicht; es müsste neu erfasst und geprüft werden.'],
      ja: Tun.loeschen,
      aktion: (_) async {
        await widget.api.mailRelayLoeschen(r.id);
        return true;
      });

  Future<void> _relayMx(TkMailRelay r) => _still(() async {
        final p = await widget.api.mailRelayMxPruefen(r.id);
        return p.trifft
            ? (p.jetztAktiv ? 'MX stimmt – die Mail-Domain läuft jetzt.' : 'MX stimmt – wartet auf die Bewilligung.')
            : 'MX zeigt nicht auf ${p.erwartet}. Gefunden: ${p.mx.isEmpty ? 'keiner' : p.mx.join(', ')}';
      });

  Future<void> _relaySmarthost(TkMailRelay r) => _still(() async {
        await widget.api.mailRelaySmarthostPruefen(r.id);
        return 'Beim Versanddienst neu abgefragt.';
      });

  // ── Mailboxen ────────────────────────────────────────────────────────────

  String _wer(TkMailbox m) => '${m.adresse} · ${m.geteilt ? 'geteilte Mailbox' : m.zugeordnet}';

  Future<void> _boxGenehmigen(TkMailbox m) => tkMailboxBewilligen(context, widget.api, m, dienste: widget.dienste, neuLaden: _laden);

  Future<void> _boxAblehnen(TkMailbox m) async {
    if (await tkMailboxAblehnen(context, widget.api, m) && mounted) await _laden();
  }

  Future<void> _boxPasswort(TkMailbox m) async {
    final e = await _aktion<TkMailboxErgebnis>(
        titel: 'Passwort zurücksetzen?',
        zusammenfassung: _wer(m),
        folgen: [
          'Im Mailserver wird sofort ein neues Passwort gesetzt; das bisherige gilt nicht mehr.',
          m.geteilt ? 'Geteilte Mailbox: das neue Passwort wird Ihnen danach gezeigt.' : 'Das neue Passwort liegt danach für die Person unter «Mail» bereit; die Technik sieht es nicht.',
        ],
        ja: 'Zurücksetzen',
        aktion: (_) => widget.api.tkMailboxPasswortNeu(m.id));
    if (e != null) await _ergebnisZeigen((adresse: m.adresse, passwort: e.passwort, hinweis: e.hinweis), sonst: 'Passwort gesetzt. Die Person sieht es unter «Mail».');
  }

  Future<void> _boxVerbergen(TkMailbox m) async {
    final ja = await frage(context, 'Passwort hier nicht mehr zeigen?', '${m.adresse}\n\nDanach lässt es sich hier nicht mehr ansehen. Die Mailbox und ihr Passwort bleiben, wie sie sind.', ja: 'Nicht mehr zeigen');
    if (!ja || !mounted) return;
    await _still(() async {
      await widget.api.mailboxPasswortVergessen(m.id);
      return null;
    });
  }

  Future<void> _boxLoeschen(TkMailbox m) => _aktion<bool>(
      titel: m.status == 'approved' ? 'Mailbox und Antrag löschen?' : 'Antrag löschen?',
      zusammenfassung: _wer(m),
      folgen: [if (m.status == 'approved') 'Die Mailbox wird im Mailserver (Mailcow) gelöscht.' else 'Der offene Antrag wird gelöscht; es gibt noch keine Mailbox.', 'Rückgängig machen lässt sich das nicht.'],
      ja: Tun.loeschen,
      aktion: (_) async {
        await widget.api.tkMailboxLoeschen(m.id);
        return true;
      });

  Future<void> _boxErstellen() async {
    final List<MailDomain> domains;
    try {
      domains = await widget.api.mailDomains();
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
      return;
    }
    if (!mounted) return;
    if (domains.isEmpty) {
      zeigeMeldung(context, 'Es gibt keine aktive Domain, deren Mailboxen der Rosenweg verwaltet.', fehler: true);
      return;
    }
    final formular = GlobalKey<_BoxFormularState>();
    TkMailboxErgebnis? neu;
    final ok = await zeigeFormularDialog(
      context,
      titel: 'Mailbox direkt erstellen',
      speichernText: 'Erstellen',
      onSpeichern: () async {
        final s = formular.currentState!;
        final f = s.pruefen();
        if (f != null) throw ApiFehler(400, f);
        try {
          neu = await tkSenden(context, () => widget.api.tkMailboxErstellen(relay: s.relay, lokal: s.lokal, name: s.name, person: s.person, quotaMb: s.quota, notiz: s.notiz));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _BoxFormular(key: formular, domains: domains, suchen: widget.api.tkPersonenSuchen),
    );
    if (ok != true || !mounted) return;
    final n = neu;
    if (n != null) await _ergebnisZeigen(n, sonst: 'Mailbox ${n.adresse} angelegt. Das Anfangspasswort liegt für die zugeordnete Person bereit.');
    if (mounted) await _laden();
  }

  // ── Listen: Stand als Wort, die Karten ───────────────────────────────────

  /// Stand einer eigenen Mail-Domain als ein Wort fuer Tabelle, Suche und Sortierung.
  static String _relayStand(TkMailRelay r) => switch (r.status) {
        'approved' => r.aktiv ? Stand.laeuftKurz : Stand.bewilligtKurz,
        '' => r.aktiv ? Stand.laeuftKurz : 'inaktiv',
        _ => r.statusText,
      };

  static StatusArt _relayArt(TkMailRelay r) => switch (r.status) {
        'approved' => r.aktiv ? StatusArt.gut : StatusArt.grau,
        'rejected' => StatusArt.schlecht,
        'pending_admin' => StatusArt.info,
        '' => r.aktiv ? StatusArt.gut : StatusArt.grau,
        _ => StatusArt.warn,
      };

  static StatusArt _boxArt(TkMailbox m) => switch (m.status) { 'approved' => StatusArt.gut, 'pending' => StatusArt.warn, 'rejected' => StatusArt.schlecht, _ => StatusArt.grau };

  /// Die Karte einer eigenen Mail-Domain mit allen Angaben und Knoepfen – in der Liste (schmal) und neben der Tabelle dieselbe.
  Widget _relayKarte(TkMailRelay r) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Card(
      key: ValueKey('relay-${r.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(r.domain, style: _fest.merge(t.titleSmall)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (r.statusText.isNotEmpty)
              StatusSchild(r.statusText, art: switch (r.status) { 'approved' => StatusArt.gut, 'rejected' => StatusArt.schlecht, 'pending_admin' => StatusArt.info, _ => StatusArt.warn }),
            StatusSchild(r.aktiv ? 'aktiv' : 'inaktiv', art: r.aktiv ? StatusArt.gut : StatusArt.grau),
            if (r.verwaltet) const StatusSchild('Rosenweg-managed', art: StatusArt.info),
            if (r.smarthost) const StatusSchild('Smarthost', art: StatusArt.info),
            if (r.versendet != null) Tooltip(message: 'Ausgehende Mails diesen Monat (über PMG › SMTP2GO)', child: Text('${r.versendet} versendet', style: t.bodySmall)),
          ]),
          Text('Besitzer: ${r.besitzer ?? '—'}', style: grau),
          SelectableText('› ${r.zielHost}:${r.zielPort}${r.zielMx ? ' · MX-Lookup' : ''}', style: _fest.merge(t.bodySmall)),
          if (r.dkimSelector != null) Text('DKIM-Selector: ${r.dkimSelector}', style: grau),
          for (final z in r.tcp) SelectableText(z, style: _fest.merge(t.bodySmall)),
          if (r.gruppen.isNotEmpty) Text('Erlaubte Gruppen: ${r.gruppen.join(', ')}', style: grau),
          if (r.smarthost) ...[
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: Text('Ausgang über SMTP2GO · DKIM: ${r.dkimGeprueft ? 'geprüft' : 'offen'} · Return-Path: ${r.rueckwegGeprueft ? 'geprüft' : 'offen'}',
                    style: t.bodySmall?.copyWith(color: r.smarthostFertig ? RosenwegFarben.gut : f.tertiary, fontWeight: FontWeight.w600)),
              ),
              TextButton(onPressed: () => _relaySmarthost(r), child: const Text('Neu prüfen')),
            ]),
            if (!r.smarthostFertig && r.eintraege.isNotEmpty) ...[
              Text('Die Besitzerin trägt diese Einträge in ihrer DNS-Zone ein:', style: t.bodySmall),
              for (final e in r.eintraege) SelectableText('${e.zweck} · ${e.typ} · ${e.name} › ${e.wert}', style: _fest.merge(t.bodySmall)),
            ],
            if (r.letztePruefung != null) Text('Zuletzt geprüft: ${tkZeit(r.letztePruefung)}', style: grau),
          ],
          if (r.grund != null) Text(r.grund!, style: grau?.copyWith(fontStyle: FontStyle.italic)),
          if (r.notizen != null) Text(r.notizen!, style: grau),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              if (r.status == 'pending_dns') TextButton(onPressed: () => _relayMx(r), child: const Text('MX prüfen')),
              if (r.status.isNotEmpty && r.status != 'approved') TextButton(onPressed: () => _relayGenehmigen(r), child: const Text(Tun.bewilligen)),
              TextButton(onPressed: () => _relayDialog(r), child: const Text('Bearbeiten')),
              TextButton(onPressed: () => _relayLoeschen(r), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
            ]),
          ),
        ]),
      ),
    );
  }

  /// Die Karte einer Mailbox bzw. eines Antrags mit allen Angaben und Knoepfen.
  Widget _boxKarte(TkMailbox m) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Card(
      key: ValueKey('mailbox-${m.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(m.adresse, style: _fest.merge(t.titleSmall)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: [
            StatusSchild(m.statusText, art: switch (m.status) { 'approved' => StatusArt.gut, 'pending' => StatusArt.warn, 'rejected' => StatusArt.schlecht, _ => StatusArt.grau }),
            if (m.auto) const StatusSchild('auto', art: StatusArt.info),
            if (m.geteilt && m.status == 'approved') const StatusSchild('geteilt', art: StatusArt.info),
          ]),
          Text('Antragsteller: ${m.antragsteller ?? '—'}${m.zugeordnet != null && m.zugeordnet != m.antragsteller ? ' · zugeordnet: ${m.zugeordnet}' : ''}', style: grau),
          Text([if (m.name != null) 'Name: ${m.name}', 'Quota: ${m.quotaMb} MB', if (m.bearbeitetVon != null) 'Bearbeitet: ${m.bearbeitetVon}'].join(' · '), style: t.bodySmall),
          if (m.notizen != null) Text(m.notizen!, style: grau?.copyWith(fontStyle: FontStyle.italic)),
          if (m.grund != null) Text('Grund: ${m.grund}', style: t.bodySmall?.copyWith(color: f.error)),
          if (m.geteilt && m.passwort != null)
            Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Anfangspasswort (geteilte Mailbox): ••••••••', style: t.bodySmall),
              TextButton(onPressed: () => _passwortZeigen(m.adresse, m.passwort!), child: const Text('Anzeigen')),
              TextButton(onPressed: () => _boxVerbergen(m), child: const Text('Notiert – verbergen')),
            ])
          else if (!m.geteilt && m.hatPasswort && m.status == 'approved')
            Text('Das Anfangspasswort liegt für die Person bereit (die Technik sieht es nicht).', style: grau?.copyWith(fontStyle: FontStyle.italic)),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              if (m.status == 'pending') ...[
                TextButton(onPressed: () => _boxGenehmigen(m), child: const Text(Tun.bewilligen)),
                TextButton(onPressed: () => _boxAblehnen(m), child: const Text(Tun.ablehnen)),
              ],
              if (m.status == 'approved') TextButton(onPressed: () => _boxPasswort(m), child: const Text('Passwort neu')),
              if (m.status == 'approved' || m.status == 'pending') TextButton(onPressed: () => _boxLoeschen(m), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final relays = _relays, boxen = _boxen;
    if (relays == null || boxen == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final dns = _dns;
    final offen = boxen.where((m) => m.status == 'pending').length;
    StatusSchild lampe() => StatusSchild(_laeuft == null ? 'nicht bekannt' : (_laeuft! ? 'läuft' : 'gestört'), art: _laeuft == null ? StatusArt.grau : (_laeuft! ? StatusArt.gut : StatusArt.schlecht));
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          key: const ValueKey('mail-pmg'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: Text('Mailfilter (PMG)', style: t.titleSmall)), lampe()]),
              Text('Der Mailfilter (Proxmox Mail Gateway) nimmt Mails für die erfassten Domains an, filtert sie und leitet sie an die eigenen Mailserver weiter.', style: t.bodySmall),
              Text('Host: ${dns?.pmgHostname ?? 'pmg.rosenweg4303.ch'} · MX-Ziel für alle unten erfassten Domains', style: t.bodySmall),
              if (dns != null)
                for (final e in dns.aufgeloest.entries) ...[
                  SelectableText('${e.key} › IPv4 ${e.value.ipv4.isEmpty ? 'kein A' : e.value.ipv4.join(', ')}${e.value.ipv6.isEmpty ? '' : ' · IPv6 ${e.value.ipv6.join(', ')}'}', style: _fest.merge(t.bodySmall)),
                  if (e.value.ipv6.isEmpty) Text('${e.key}: kein AAAA – IPv6 fehlt', style: t.bodySmall?.copyWith(color: f.error)),
                ],
            ]),
          ),
        ),
        Card(
          key: const ValueKey('mail-mailcow'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: Text('Mailserver (Mailcow, rosenweg9.ch)', style: t.titleSmall)), lampe()]),
              Text('Eigene Postfächer für rosenweg9.ch (SOGo Webmail, IMAP/SMTP, DKIM/DMARC).', style: t.bodySmall),
              Text('Host: mailcow.rosenweg9.ch', style: t.bodySmall),
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => widget.dienste.oeffnen(Uri.parse(_sogo)), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Webmail (SOGo)'))),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mitFachImmer('Eigene Mail-Domains', Wort.mailDomainFach), style: t.titleMedium),
              Text('Domains mit eigenem Mailserver. Der Mailfilter nimmt die Mails an, filtert sie und leitet sie weiter.', style: grau),
            ]),
          ),
          FilledButton.icon(onPressed: _relayDialog, icon: const Icon(Icons.add), label: const Text('Mail-Domain erfassen')),
        ]),
        const SizedBox(height: 8),
        TkListe<TkMailRelay>(
          name: 'relay',
          eintraege: relays,
          schluessel: (r) => r.id,
          leerText: 'Noch keine eigenen Mail-Domains erfasst.',
          suchText: (r) => '#${r.id} ${r.domain} ${r.besitzer ?? ''} ${r.zielHost}:${r.zielPort} ${_relayStand(r)} ${r.verwaltet ? 'Rosenweg-managed' : ''} ${r.smarthost ? 'Smarthost' : ''} ${r.notizen ?? ''}',
          filter: [
            TkListenFilter(id: 'offen', titel: 'Braucht die Technik', passt: (r) => r.status == 'pending_admin'),
            TkListenFilter(id: 'mx', titel: 'MX wird geprüft', passt: (r) => r.status == 'pending_dns'),
            TkListenFilter(id: 'laeuft', titel: Stand.laeuft, passt: (r) => r.aktiv),
            TkListenFilter(id: 'smarthost', titel: 'Versand über den Rosenweg', passt: (r) => r.smarthost),
          ],
          sortWert: {'versendet': (r) => r.versendet},
          spalten: [
            ListenSpalte(id: 'nr', titel: 'Nr.', text: (r) => '${r.id}', breite: 56, sortierbar: true),
            ListenSpalte(id: 'domain', titel: 'Domain', text: (r) => r.domain, flex: 4, sortierbar: true),
            ListenSpalte(id: 'wer', titel: 'Besitzer', text: (r) => r.besitzer ?? '', flex: 4, sortierbar: true),
            ListenSpalte(id: 'ziel', titel: 'Ziel', text: (r) => '${r.zielHost}:${r.zielPort}', flex: 4),
            ListenSpalte(id: 'versendet', titel: 'Versendet', text: (r) => r.versendet == null ? '' : '${r.versendet}', breite: 84, sortierbar: true),
            ListenSpalte(
                id: 'stand',
                titel: 'Stand',
                breite: 132,
                sortierbar: true,
                text: _relayStand,
                zelle: (_, r) => Align(alignment: Alignment.centerLeft, child: StatusSchild(_relayStand(r), art: _relayArt(r)))),
          ],
          karte: (context, r) => _relayKarte(r),
        ),
        const SizedBox(height: 24),
        // Titel über dem Knopf: nebeneinander lief es am Handy über den Rand
        Text('Mailbox-Anträge & Mailboxen${offen > 0 ? ' ($offen offen)' : ''}', style: t.titleMedium),
        Text('Anträge der Bewohner und von der Technik direkt angelegte Mailboxen (vom Rosenweg verwaltete Domains).', style: grau),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(onPressed: _boxErstellen, icon: const Icon(Icons.add), label: const Text('Mailbox direkt erstellen')),
        ),
        const SizedBox(height: 8),
        TkListe<TkMailbox>(
          name: 'mailbox',
          eintraege: boxen,
          schluessel: (m) => m.id,
          leerText: 'Keine Anträge.',
          suchText: (m) => '#${m.id} ${m.adresse} ${m.antragsteller ?? ''} ${m.zugeordnet ?? 'geteilte Mailbox'} ${m.name ?? ''} ${m.statusText} ${m.notizen ?? ''}',
          filter: [
            TkListenFilter(id: 'offen', titel: 'Braucht die Technik', passt: (m) => m.status == 'pending'),
            TkListenFilter(id: 'laeuft', titel: Stand.laeuft, passt: (m) => m.status == 'approved'),
            TkListenFilter(id: 'abgelehnt', titel: Stand.abgelehnt, passt: (m) => m.status == 'rejected'),
            TkListenFilter(id: 'geteilt', titel: 'Geteilte Mailbox', passt: (m) => m.geteilt),
          ],
          sortWert: {'platz': (m) => m.quotaMb},
          spalten: [
            ListenSpalte(id: 'nr', titel: 'Nr.', text: (m) => '${m.id}', breite: 56, sortierbar: true),
            ListenSpalte(id: 'adresse', titel: 'Adresse', text: (m) => m.adresse, flex: 4, sortierbar: true),
            ListenSpalte(id: 'wer', titel: 'Person', text: (m) => m.zugeordnet ?? 'geteilte Mailbox', flex: 4, sortierbar: true),
            ListenSpalte(id: 'name', titel: 'Name', text: (m) => m.name ?? '', flex: 3, sortierbar: true),
            ListenSpalte(id: 'platz', titel: 'Platz', text: (m) => '${m.quotaMb} MB', breite: 84, sortierbar: true),
            ListenSpalte(
                id: 'stand',
                titel: 'Stand',
                breite: 96,
                sortierbar: true,
                text: (m) => m.statusText,
                zelle: (_, m) => Align(alignment: Alignment.centerLeft, child: StatusSchild(m.statusText, art: _boxArt(m)))),
          ],
          karte: (context, m) => _boxKarte(m),
        ),
      ]),
    );
  }
}

/// Felder eines Mail-Relays, wie im Web (Technik sieht alle).
class _RelayFormular extends StatefulWidget {
  const _RelayFormular({super.key, this.relay, this.dns});
  final TkMailRelay? relay;
  final DnsInfo? dns;

  @override
  State<_RelayFormular> createState() => _RelayFormularState();
}

class _RelayFormularState extends State<_RelayFormular> {
  late final TkMailRelay? _r = widget.relay;
  late final _dom = TextEditingController(text: _r?.domain ?? '');
  late final _host = TextEditingController(text: _r?.zielHost ?? '');
  late final _port = TextEditingController(text: '${_r?.zielPort ?? 25}');
  late final _dkim = TextEditingController(text: _r?.dkimSelector ?? '');
  late final _owner = TextEditingController(text: _r?.besitzer ?? '');
  late final _notiz = TextEditingController(text: _r?.notizen ?? '');
  late final _imapName = TextEditingController(text: _r?.imapName ?? '');
  late final _imapHost = TextEditingController(text: _r?.imapHost ?? '');
  late final _imapPort = TextEditingController(text: '${_r?.imapPort ?? 993}');
  late final _smtpsName = TextEditingController(text: _r?.smtpsName ?? '');
  late final _smtpsHost = TextEditingController(text: _r?.smtpsHost ?? '');
  late final _smtpsPort = TextEditingController(text: '${_r?.smtpsPort ?? 465}');
  late final _gruppen = TextEditingController(text: (_r?.gruppen ?? const []).join(', '));
  late bool _mx = _r?.zielMx ?? false;
  late bool _verwaltet = _r?.verwaltet ?? false;
  late bool _smarthost = _r?.smarthost ?? false;

  bool get smarthost => _smarthost;
  static String? _leer(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  String? pruefen() => _dom.text.trim().isEmpty || _host.text.trim().isEmpty ? 'Domain und Ziel-Host sind Pflicht.' : null;

  /// Koerper wie das Web ihn schickt.
  Map<String, dynamic> get felder {
    final g = [for (final s in _gruppen.text.split(',')) if (s.trim().isNotEmpty) s.trim()];
    return {
      'domain': _dom.text.trim().toLowerCase(),
      'target_host': _host.text.trim(),
      'target_port': int.tryParse(_port.text.trim()) ?? 25,
      'target_use_mx': _mx,
      'dkim_selector': _leer(_dkim),
      'owner_email': _leer(_owner),
      'notizen': _leer(_notiz),
      'imap_sni_hostname': _leer(_imapName),
      'imap_host': _leer(_imapHost),
      'imap_port': int.tryParse(_imapPort.text.trim()) ?? 993,
      'smtps_sni_hostname': _leer(_smtpsName),
      'smtps_host': _leer(_smtpsHost),
      'smtps_port': int.tryParse(_smtpsPort.text.trim()) ?? 465,
      'mailcow_managed': _verwaltet,
      'allowed_groups': g.isEmpty ? null : g,
    };
  }

  @override
  void dispose() {
    for (final c in [_dom, _host, _port, _dkim, _owner, _notiz, _imapName, _imapHost, _imapPort, _smtpsName, _smtpsHost, _smtpsPort, _gruppen]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _feld(String key, TextEditingController c, String label, {String? hint, String? hilfe, bool zahl = false, int zeilen = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          key: ValueKey(key),
          controller: c,
          autocorrect: false,
          minLines: zeilen,
          maxLines: zeilen,
          keyboardType: zahl ? TextInputType.number : null,
          decoration: InputDecoration(labelText: label, hintText: hint, helperText: hilfe, helperMaxLines: 3, border: _rahmen),
        ),
      );

  Widget _haken(String key, bool wert, String titel, ValueChanged<bool> setzen, {String? hilfe}) => CheckboxListTile(
        key: ValueKey(key),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: wert,
        onChanged: (v) => setState(() => setzen(v ?? false)),
        title: Text(titel),
        subtitle: hilfe == null ? null : Text(hilfe),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pmg = widget.dns?.pmgHostname ?? 'pmg.rosenweg4303.ch';
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_r == null) ...[
        Erklaerung('Im DNS der Domain muss stehen: MX 10 › $pmg. Der Mailfilter nimmt die Mails an, filtert Spam und Viren und reicht sie an den Ziel-Host weiter. Der Eintrag wird alle 5 Minuten geprüft.'),
        const SizedBox(height: 12),
      ],
      _feld('rel-dom', _dom, 'Domain *', hint: 'meinedomain.ch'),
      _feld('rel-host', _host, 'Ziel-Host *', hint: 'mail.meinedomain.ch'),
      _feld('rel-port', _port, 'Port', zahl: true),
      _haken('rel-mx', _mx, 'Ziel über den MX-Eintrag suchen statt fester Host (MX-Lookup)', (v) => _mx = v),
      _feld('rel-dkim', _dkim, 'DKIM-Selector (optional)', hint: 'default'),
      _feld('rel-owner', _owner, 'E-Mail der Besitzerin', hint: 'person@…', hilfe: 'Leer = Sie selbst.'),
      _feld('rel-notiz', _notiz, 'Notizen', zeilen: 2),
      Text('TCP-Relay (IMAPS/SMTPS)', style: t.titleSmall),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('Traefik leitet :993/:465 anhand des Namens (SNI) unverändert an den Ziel-Host weiter. Felder leer = kein TCP-Relay.', style: t.bodySmall),
      ),
      _feld('rel-imap-sni', _imapName, 'IMAPS SNI-Hostname', hint: 'imap.meinedomain.ch'),
      _feld('rel-imap-port', _imapPort, 'IMAPS Port', zahl: true),
      _feld('rel-imap-host', _imapHost, 'IMAPS Ziel-Host', hint: '100.64.2.33'),
      _feld('rel-smtps-sni', _smtpsName, 'SMTPS SNI-Hostname', hint: 'smtp.meinedomain.ch'),
      _feld('rel-smtps-port', _smtpsPort, 'SMTPS Port', zahl: true),
      _feld('rel-smtps-host', _smtpsHost, 'SMTPS Ziel-Host', hint: '100.64.2.33'),
      Text('Mailboxen und Ausgang', style: t.titleSmall),
      _haken('rel-managed', _verwaltet, 'Mailboxen verwaltet der Rosenweg (über Mailcow)', (v) => _verwaltet = v),
      _feld('rel-groups', _gruppen, 'Erlaubte Gruppen', hint: 'r9-eigentuemer, stweg3-eigentuemer', hilfe: 'Mit Komma getrennt; leer = alle mit Mail-Zugang.'),
      _haken('rel-smarthost', _smarthost, 'Versand über den Rosenweg (Smarthost: PMG › SMTP2GO)', (v) => _smarthost = v,
          hilfe: 'Beim Einschalten wird die Domain bei SMTP2GO als Absender-Domain angemeldet. Die Besitzerin trägt danach die DKIM-/Return-Path-Einträge in ihrer DNS-Zone ein; '
              'ihr Mailserver sendet über relayhost = [$pmg]:25.'),
    ]);
  }
}

/// «Mailbox direkt erstellen»: Domain, Adresse, Anzeigename, Person (leer = geteilte Mailbox), Quota, Notiz.
class _BoxFormular extends StatefulWidget {
  const _BoxFormular({super.key, required this.domains, required this.suchen});
  final List<MailDomain> domains;
  final Future<List<({String email, String? name})>> Function(String q) suchen;

  @override
  State<_BoxFormular> createState() => _BoxFormularState();
}

class _BoxFormularState extends State<_BoxFormular> {
  late int _relay = widget.domains.first.id;
  final _lokal = TextEditingController();
  final _name = TextEditingController();
  final _person = TextEditingController();
  final _quota = TextEditingController(text: '1024');
  final _notiz = TextEditingController();
  List<({String email, String? name})> _treffer = const [];
  int _suche = 0;

  static String? _leer(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
  int get relay => _relay;
  String get lokal => _lokal.text.trim();
  String? get name => _leer(_name);
  String? get person => _leer(_person);
  int get quota => int.tryParse(_quota.text.trim()) ?? 1024;
  String? get notiz => _leer(_notiz);

  String? pruefen() => lokal.isEmpty ? 'Domain und Adresse vor dem @ sind Pflicht.' : null;

  Future<void> _suchen(String q) async {
    final lauf = ++_suche;
    List<({String email, String? name})> t = const [];
    try {
      t = await widget.suchen(q);
    } catch (_) {}
    // nur die Antwort auf die letzte Eingabe zaehlt
    if (mounted && lauf == _suche) setState(() => _treffer = t);
  }

  @override
  void dispose() {
    for (final c in [_lokal, _name, _person, _quota, _notiz]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Erklaerung('Ohne Person ist es eine geteilte Mailbox: Sie sehen das Anfangspasswort und geben es weiter. Mit Person ist sie persönlich: Das Passwort liegt nur für die Person unter «Mail» bereit.'),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: const ValueKey('acm-relay'),
          initialValue: _relay,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Domain *', border: _rahmen),
          items: [for (final d in widget.domains) DropdownMenuItem(value: d.id, child: Text(d.domain))],
          onChanged: (v) => setState(() => _relay = v ?? _relay),
        ),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('acm-local'), controller: _lokal, autocorrect: false, decoration: const InputDecoration(labelText: 'Adresse vor dem @ *', hintText: 'info', border: _rahmen)),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('acm-name'), controller: _name, decoration: const InputDecoration(labelText: 'Anzeigename', hintText: 'Info-Postfach Rosenweg 9', border: _rahmen)),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('acm-user'),
          controller: _person,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          onChanged: _suchen,
          decoration: const InputDecoration(labelText: 'Person zuweisen (optional)', hintText: 'leer = geteilte Mailbox', helperText: 'Name oder E-Mail tippen, dann aus den Treffern wählen.', border: _rahmen),
        ),
        for (final p in _treffer)
          ListTile(
            key: ValueKey('acm-treffer-${p.email}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(p.name ?? '—'),
            subtitle: Text(p.email),
            onTap: () => setState(() {
              _suche++;
              _person.text = p.email;
              _treffer = const [];
            }),
          ),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('acm-quota'), controller: _quota, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Platz in MB (Quota)', border: _rahmen)),
        const SizedBox(height: 12),
        TextField(key: const ValueKey('acm-note'), controller: _notiz, decoration: const InputDecoration(labelText: 'Notiz', border: _rahmen)),
      ]);
}
