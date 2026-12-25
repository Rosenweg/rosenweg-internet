// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_web.dart';
import 'web_routing.dart' show freigabeFarbe, hostFehler;
import '../texte.dart';

const _fest = TextStyle(fontFamily: 'monospace');

/// Mail-Relays: Mails fuer eine eigene Domain nimmt der Mailfilter von Rosenweg an, filtert
/// Spam und reicht sie an den eigenen Mailserver weiter. Wie im Web: erfassen, MX pruefen,
/// loeschen. Die Regeln prueft der Server; die App prueft vorab dasselbe.
class MailRelaySeite extends StatefulWidget {
  const MailRelaySeite({super.key, required this.api});
  final IspApi api;

  @override
  State<MailRelaySeite> createState() => _MailRelaySeiteState();
}

class _MailRelaySeiteState extends State<MailRelaySeite> {
  List<MailRelay>? _relays;
  DnsInfo _dns = const DnsInfo();
  Object? _fehler;

  /// Laufende Pruefung: Nummer des Relays (sperrt seine Knoepfe).
  int? _prueft;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final e = await Future.wait<Object>([widget.api.mailRelays(), widget.api.dnsInfo()]);
      if (mounted) {
        setState(() {
          _relays = e[0] as List<MailRelay>;
          _dns = e[1] as DnsInfo;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _neu() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MailRelayNeuSeite(api: widget.api, dns: _dns)));
    if (ok != true) return;
    await _laden();
    if (mounted) zeigeMeldung(context, 'Die Mail-Domain ist erfasst. Sie läuft, sobald der MX-Eintrag stimmt und die Technik das Ziel bewilligt hat.');
  }

  Future<void> _mxPruefen(MailRelay m) async {
    setState(() => _prueft = m.id);
    try {
      final p = await widget.api.mailRelayMxPruefen(m.id);
      await _laden();
      if (mounted) zeigeMeldung(context, p.meldung, fehler: !p.trifft);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    } finally {
      if (mounted) setState(() => _prueft = null);
    }
  }

  Future<void> _smarthostPruefen(MailRelay m) async {
    setState(() => _prueft = m.id);
    try {
      await widget.api.mailRelaySmarthostPruefen(m.id);
      await _laden();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    } finally {
      if (mounted) setState(() => _prueft = null);
    }
  }

  Future<void> _loeschen(MailRelay m) async {
    final ja = await frage(context, 'Mail-Domain löschen?',
        '„${m.domain}“ ${m.aktiv ? 'wird sofort gelöscht. Mails an diese Domain nimmt Rosenweg danach nicht mehr an.' : 'wird gelöscht.'}',
        ja: 'Löschen', gefaehrlich: true);
    if (!ja || !mounted) return;
    try {
      await widget.api.mailRelayLoeschen(m.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await _laden();
  }

  Widget _inhalt(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final relays = _relays;
    if (relays == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Erklaerung('Für eine eigene Mail-Domain: Der MX-Eintrag zeigt auf ${_dns.mx}, Rosenweg filtert Spam und reicht die Mails an deinen Mailserver weiter.'),
        const SizedBox(height: 16),
        Abschnitt(
          titel: mitFach('Eigene Mail-Domains', Wort.mailDomainFach),
          symbol: Icons.forward_to_inbox_outlined,
          erklaerung: 'Der MX-Eintrag steht im DNS deiner Domain (dem Adressbuch des Internets) und sagt, welcher Server ihre Mails annimmt. '
              'Du setzt ihn bei dem Anbieter, bei dem deine Domain liegt. '
              'Eine neue Mail-Domain läuft erst, wenn der MX-Eintrag stimmt und die Technik das Ziel bewilligt hat; geprüft wird alle fünf Minuten von selbst.',
          kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (relays.isEmpty) Text('Noch keine eigene Mail-Domain.', style: TextStyle(color: f.onSurfaceVariant)),
            for (final m in relays)
              _RelayKarte(
                key: ValueKey('relay-${m.id}'),
                relay: m,
                mailfilter: _dns.mx,
                prueft: _prueft == m.id,
                mxPruefen: () => _mxPruefen(m),
                smarthostPruefen: () => _smarthostPruefen(m),
                loeschen: () => _loeschen(m),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('Domain hinzufügen')),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('${Wort.mailDomain} (${Wort.mailDomainFach})')),
        body: RosenwegInhalt(child: _inhalt(context)),
      );
}

class _RelayKarte extends StatelessWidget {
  const _RelayKarte({
    super.key,
    required this.relay,
    required this.mailfilter,
    required this.prueft,
    required this.mxPruefen,
    required this.smarthostPruefen,
    required this.loeschen,
  });
  final MailRelay relay;
  final String mailfilter;
  final bool prueft;
  final VoidCallback mxPruefen;
  final VoidCallback smarthostPruefen;
  final VoidCallback loeschen;

  @override
  Widget build(BuildContext context) {
    final m = relay;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(border: Border.all(color: f.outlineVariant), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(m.domain, style: _fest.merge(t.titleSmall)),
        Text(m.statusText, style: TextStyle(color: freigabeFarbe(context, m.status), fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        SelectableText('› ${m.zielHost}:${m.zielPort}', style: _fest.merge(t.bodySmall)),
        if (m.zielMx) Text('Ziel über den MX-Eintrag nachgeschlagen', style: t.bodySmall),
        if (m.smarthost && m.versendet != null) Text('Diesen Monat versendet: ${m.versendet}', style: t.bodySmall),
        if (m.grund != null) Text(m.grund!, style: klein?.copyWith(fontStyle: FontStyle.italic)),
        if (m.smarthost) _Smarthost(relay: m, mailfilter: mailfilter, prueft: prueft, pruefen: smarthostPruefen),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
            if (m.status == 'pending_dns') TextButton(onPressed: prueft ? null : mxPruefen, child: Text(prueft ? 'Prüfe …' : 'MX prüfen')),
            TextButton(onPressed: loeschen, style: TextButton.styleFrom(foregroundColor: f.error), child: const Text('Löschen')),
          ]),
        ),
      ]),
    );
  }
}

/// Versand ueber den Smarthost: Stand der beiden Pruefungen und, solange nicht beide
/// stimmen, die CNAMEs fuer die eigene DNS-Zone.
class _Smarthost extends StatelessWidget {
  const _Smarthost({required this.relay, required this.mailfilter, required this.prueft, required this.pruefen});
  final MailRelay relay;
  final String mailfilter;
  final bool prueft;
  final VoidCallback pruefen;

  @override
  Widget build(BuildContext context) {
    final m = relay;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final farbe = m.smarthostFertig ? Colors.green.shade700 : f.tertiary;
    Widget stand(String name, bool ok) => Row(children: [
          Icon(ok ? Icons.check_circle_outline : Icons.hourglass_empty, size: 16, color: ok ? Colors.green.shade700 : f.tertiary),
          const SizedBox(width: 6),
          Expanded(child: Text('$name: ${ok ? 'ja' : 'nein'}', style: t.bodySmall)),
        ]);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        color: farbe.withValues(alpha: 0.08),
        border: Border.all(color: farbe.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Mails versenden über Rosenweg (Smarthost)', style: t.labelLarge),
        Text('Ausgehende Mails deiner Domain gehen über den Mailfilter an einen Versanddienst. Damit sie nicht als Spam gelten, braucht es zwei Nachweise im DNS.', style: klein),
        const SizedBox(height: 4),
        stand('DKIM geprüft (Signatur, die zeigt, dass eine Mail von deiner Domain kommt)', m.dkimGeprueft),
        stand('Return-Path geprüft (Adresse für Rückläufer)', m.rueckwegGeprueft),
        const SizedBox(height: 4),
        if (!m.smarthostFertig && m.eintraege.isNotEmpty) ...[
          Text('Trage diese CNAMEs in deiner DNS-Zone ein:', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
          for (final e in m.eintraege)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${e.zweck} · ${e.typ}', style: klein),
                SelectableText(e.name, style: _fest.merge(t.bodySmall)),
                SelectableText('› ${e.wert}', style: _fest.merge(t.bodySmall)),
              ]),
            ),
        ] else ...[
          Text('Auf deinem Mailserver:', style: klein),
          SelectableText('relayhost = [$mailfilter]:25', style: _fest.merge(t.bodySmall)),
        ],
        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: prueft ? null : pruefen, child: const Text('Erneut prüfen'))),
      ]),
    );
  }
}

/// Neues Mail-Relay. Dieselben Felder wie im Web; der Teil fuer IMAP/SMTPS ist zugeklappt.
class MailRelayNeuSeite extends StatefulWidget {
  const MailRelayNeuSeite({super.key, required this.api, this.dns = const DnsInfo()});
  final IspApi api;
  final DnsInfo dns;

  @override
  State<MailRelayNeuSeite> createState() => _MailRelayNeuSeiteState();
}

class _MailRelayNeuSeiteState extends State<MailRelayNeuSeite> {
  final _domain = TextEditingController();
  final _host = TextEditingController();
  final _port = TextEditingController(text: '25');
  final _dkim = TextEditingController();
  final _imapName = TextEditingController();
  final _imapHost = TextEditingController();
  final _imapPort = TextEditingController(text: '993');
  final _smtpsName = TextEditingController();
  final _smtpsHost = TextEditingController();
  final _smtpsPort = TextEditingController(text: '465');
  final _notiz = TextEditingController();
  bool _zielMx = false;
  bool _arbeitet = false;
  String? _fehler;

  /// Fehler je Feld (Schluessel wie die Felder der API).
  var _feldFehler = <String, String>{};

  @override
  void dispose() {
    for (final c in [_domain, _host, _port, _dkim, _imapName, _imapHost, _imapPort, _smtpsName, _smtpsHost, _smtpsPort, _notiz]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Leer = Vorgabe (wie im Web), sonst eine ganze Zahl von 1 bis 65535; null = ungueltig.
  static int? _portAus(String text, int vorgabe) {
    final s = text.trim();
    if (s.isEmpty) return vorgabe;
    final n = int.tryParse(s);
    return portGueltig(n) ? n : null;
  }

  Future<void> _senden() async {
    final domain = _domain.text.trim().toLowerCase();
    final host = _host.text.trim();
    final port = _portAus(_port.text, 25);
    final imapName = _imapName.text.trim(), imapHost = _imapHost.text.trim(), imapPort = _portAus(_imapPort.text, 993);
    final smtpsName = _smtpsName.text.trim(), smtpsHost = _smtpsHost.text.trim(), smtpsPort = _portAus(_smtpsPort.text, 465);
    const portText = 'Eine Zahl von 1 bis 65535.';
    const zielText = 'Ein Name wie mail.beispiel.ch oder eine IP-Adresse.';
    final fehler = <String, String>{
      'domain': ?hostFehler(domain, mail: true),
      if (host.isEmpty) 'target_host': 'Bitte den Ziel-Host eintragen.' else if (!mailZielGueltig(host)) 'target_host': zielText,
      if (port == null) 'target_port': portText,
      if (imapName.isNotEmpty && !mailNameGueltig(imapName.toLowerCase())) 'imap_sni_hostname': 'Das ist kein gültiger Name, z. B. mail.beispiel.ch.',
      if (imapHost.isNotEmpty && !mailZielGueltig(imapHost)) 'imap_host': zielText,
      if (imapPort == null) 'imap_port': portText,
      if (smtpsName.isNotEmpty && !mailNameGueltig(smtpsName.toLowerCase())) 'smtps_sni_hostname': 'Das ist kein gültiger Name, z. B. mail.beispiel.ch.',
      if (smtpsHost.isNotEmpty && !mailZielGueltig(smtpsHost)) 'smtps_host': zielText,
      if (smtpsPort == null) 'smtps_port': portText,
    };
    const postfach = ['imap_sni_hostname', 'imap_host', 'imap_port', 'smtps_sni_hostname', 'smtps_host', 'smtps_port'];
    setState(() {
      _feldFehler = fehler;
      // Der Postfach-Teil kann zugeklappt sein: Fehler darin auch unten nennen.
      _fehler = postfach.any(fehler.containsKey) ? 'Im Teil „Postfach-Zugriff (IMAP/SMTPS)“ stimmt eine Angabe nicht.' : null;
    });
    if (fehler.isNotEmpty) return;
    setState(() => _arbeitet = true);
    try {
      await widget.api.mailRelayAnlegen(
        domain: domain,
        zielHost: host,
        zielPort: port!,
        zielMx: _zielMx,
        dkimSelector: _dkim.text,
        imapName: imapName,
        imapHost: imapHost,
        imapPort: imapPort!,
        smtpsName: smtpsName,
        smtpsHost: smtpsHost,
        smtpsPort: smtpsPort!,
        notizen: _notiz.text,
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
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    const rahmen = OutlineInputBorder();
    final mx = widget.dns.mx;
    Widget feld(TextEditingController c, String name, String label, {String? hint, String? hilfe, bool zahl = false}) => TextField(
          controller: c,
          autocorrect: false,
          keyboardType: zahl ? TextInputType.number : TextInputType.url,
          decoration: InputDecoration(labelText: label, hintText: hint, helperText: hilfe, helperMaxLines: 4, errorText: _feldFehler[name], errorMaxLines: 3, border: rahmen),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Mail-Domain erfassen')),
      body: RosenwegInhalt(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Erklaerung('DNS für deine Domain: MX-Eintrag mit Priorität 10 auf $mx. '
              'Der Mailfilter von Rosenweg nimmt die Mails an, filtert Spam und Viren und reicht sie an deinen Ziel-Host weiter. '
              'Die Mail-Domain läuft erst, wenn der MX-Eintrag stimmt und die Technik das Ziel bewilligt hat.'),
          const SizedBox(height: 12),
          feld(_domain, 'domain', 'Domain', hint: 'meinedomain.ch', hilfe: 'Die Domain, für die Rosenweg Mails annehmen soll (der Teil nach dem @).'),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 2, child: feld(_host, 'target_host', 'Ziel-Host', hint: 'mail.meinedomain.ch', hilfe: 'Dein eigener Mailserver: Name oder IP-Adresse.')),
            const SizedBox(width: 12),
            Expanded(child: feld(_port, 'target_port', 'Port', hilfe: '25 ist üblich.', zahl: true)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ziel über den MX-Eintrag nachschlagen'),
            subtitle: const Text('An: Der Mailfilter schlägt im DNS nach, welcher Server zuständig ist (mit Ausweich-Server). Aus: Er liefert nur an den Ziel-Host.'),
            value: _zielMx,
            onChanged: _arbeitet ? null : (v) => setState(() => _zielMx = v),
          ),
          const SizedBox(height: 8),
          feld(_dkim, 'dkim_selector', 'DKIM-Selector (freiwillig)',
              hint: 'default', hilfe: 'DKIM ist eine Signatur, die zeigt, dass eine Mail wirklich von deiner Domain kommt; der Selector ist der Name des Schlüssels. Leer = keine Signatur.'),
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              maintainState: true,
              title: Text('Optional: Postfach-Zugriff (IMAP/SMTPS)', style: t.bodyLarge),
              children: [
                Text(
                    'Mailprogramme verbinden sich dann mit Rosenweg statt direkt mit deinem Server: über IMAP (Mails abholen) und SMTPS (Mails verschlüsselt einliefern). '
                    'Dein Server braucht dafür ein gültiges Zertifikat; die Verschlüsselung wird unverändert bis zu ihm durchgereicht.',
                    style: klein),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 2, child: feld(_imapName, 'imap_sni_hostname', 'IMAP: Name (SNI)', hint: 'mail.meinedomain.ch', hilfe: 'Der Name, den das Mailprogramm anspricht.')),
                  const SizedBox(width: 12),
                  Expanded(child: feld(_imapPort, 'imap_port', 'Port', zahl: true)),
                ]),
                const SizedBox(height: 12),
                feld(_imapHost, 'imap_host', 'IMAP: Server dahinter', hint: '10.0.5.10 oder mail.meinedomain.ch'),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 2, child: feld(_smtpsName, 'smtps_sni_hostname', 'SMTPS: Name (SNI)', hint: 'mail.meinedomain.ch')),
                  const SizedBox(width: 12),
                  Expanded(child: feld(_smtpsPort, 'smtps_port', 'Port', zahl: true)),
                ]),
                const SizedBox(height: 12),
                feld(_smtpsHost, 'smtps_host', 'SMTPS: Server dahinter', hint: '10.0.5.10 oder mail.meinedomain.ch'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(controller: _notiz, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notizen (freiwillig)', border: rahmen)),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_fehler!, style: TextStyle(color: f.error))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Mail-Domain erfassen')),
        ]),
      ),
    );
  }
}
