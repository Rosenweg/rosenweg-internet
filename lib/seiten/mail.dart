// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import 'mail_relay.dart';

const webmailAdresse = 'https://webmail.rosenweg9.ch';

/// Was der Mailfilter als Spam zurueckhaelt; den Anmelde-Link schickt die Seite per Mail.
const quarantaeneAdresse = 'https://quarantine.rosenweg9.ch/quarantine';

/// Meine Mailboxen (nur eigene, auch fuer Technik und Praesident): ansehen, beantragen,
/// Anfangspasswort einmal zeigen, Passwort neu setzen. Entscheid Stefan 28.11.2026.
class MailSeite extends StatefulWidget {
  const MailSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<MailSeite> createState() => _MailSeiteState();
}

class _MailSeiteState extends State<MailSeite> {
  List<Mailbox>? _boxen;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final b = await widget.api.mailboxen();
      if (mounted) setState(() => _boxen = b);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _neu() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MailNeuSeite(api: widget.api, schutz: widget.dienste.schutz)));
    if (ok == true) await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final boxen = _boxen;
    if (boxen == null) return const LadeAnzeige();
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _laden,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            if (boxen.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Du hast noch keine Mailbox bei Rosenweg. Unten kannst du eine beantragen.'))),
            for (final b in boxen) ...[
              _MailKarte(box: b, api: widget.api, dienste: widget.dienste, geaendert: _laden),
              const SizedBox(height: 8),
            ],
            Abschnitt(
              titel: 'Spam-Quarantäne',
              symbol: Icons.shield_outlined,
              erklaerung: 'Mails, die der Filter als Spam zurückhält, liegen in der Quarantäne. Dort kannst du sie ansehen, freigeben oder löschen. '
                  'Die Seite fragt nach deiner Mail-Adresse und schickt dir den Anmelde-Link per Mail.',
              kind: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: () => widget.dienste.oeffnen(Uri.parse(quarantaeneAdresse)),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Spam-Quarantäne öffnen'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Abschnitt(
              titel: 'Eigene Mail-Domain',
              symbol: Icons.dns_outlined,
              erklaerung: 'Für Fortgeschrittene: Du betreibst einen eigenen Mailserver für deine Domain. Rosenweg filtert Spam und reicht die Mails an ihn weiter (Mail-Relay).',
              kind: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MailRelaySeite(api: widget.api))),
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('Mail-Relays'),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('Mailbox beantragen')),
    );
  }
}

class _MailKarte extends StatefulWidget {
  const _MailKarte({required this.box, required this.api, required this.dienste, required this.geaendert});
  final Mailbox box;
  final IspApi api;
  final Dienste dienste;
  final Future<void> Function() geaendert;

  @override
  State<_MailKarte> createState() => _MailKarteState();
}

class _MailKarteState extends State<_MailKarte> {
  bool _zeigen = false;

  Future<void> _neuesPasswort() async {
    final ja = await frage(context, 'Neues Passwort?',
        'Das alte Passwort gilt danach nicht mehr. Alle Programme, die diese Mailbox abholen, brauchen das neue.',
        ja: 'Neu setzen');
    if (!ja || !mounted) return;
    try {
      final pw = await widget.api.mailboxPasswortNeu(widget.box.id);
      if (!mounted) return;
      if (pw != null) await _passwortAnzeigen(context, widget.dienste.schutz, widget.box.adresse, pw);
      await widget.geaendert();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _vergessen() async {
    try {
      await widget.api.mailboxPasswortVergessen(widget.box.id);
      if (mounted) zeigeMeldung(context, 'Das Anfangspasswort ist beim Server gelöscht.');
      await widget.geaendert();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _zurueck() async {
    if (!await frage(context, 'Antrag zurücknehmen?', 'Der Antrag für ${widget.box.adresse} wird gelöscht. Die Adresse ist danach wieder frei.', ja: 'Zurücknehmen', gefaehrlich: true)) return;
    try {
      await widget.api.mailboxAntragZurueck(widget.box.id);
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
    await widget.geaendert();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.box;
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: b.adresse,
      symbol: Icons.mail_outline,
      erklaerung: b.statusText,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (b.status == 'approved') ...[
          if (b.anfangspasswort != null) ...[
            Row(children: [
              Expanded(
                child: _zeigen
                    ? Geheim(schutz: widget.dienste.schutz, kind: SelectableText(b.anfangspasswort!, style: const TextStyle(fontFamily: 'monospace')))
                    : const Text('Anfangspasswort: ••••••••••••'),
              ),
              TextButton(onPressed: () => setState(() => _zeigen = !_zeigen), child: Text(_zeigen ? 'Verbergen' : 'Zeigen')),
            ]),
            Text('Notiere es in deinem Passwortmanager und lösche es dann beim Server.', style: TextStyle(color: f.onSurfaceVariant)),
          ],
          Wrap(spacing: 8, children: [
            FilledButton.tonalIcon(onPressed: () => widget.dienste.oeffnen(Uri.parse(webmailAdresse)), icon: const Icon(Icons.open_in_new), label: const Text('Webmail')),
            if (b.anfangspasswort != null)
              OutlinedButton.icon(onPressed: _vergessen, icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Anfangspasswort löschen')),
            TextButton.icon(onPressed: _neuesPasswort, icon: const Icon(Icons.password), label: const Text('Neues Passwort')),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Mailbox nicht mehr gebraucht? Löschen kann sie nur die Technik – bitte dort melden.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          ),
        ],
        if (b.status == 'pending') TextButton.icon(onPressed: _zurueck, icon: const Icon(Icons.delete_outline), label: const Text('Antrag zurücknehmen')),
      ]),
    );
  }
}

/// Passwort einmal gross zeigen, mit "Kopieren".
Future<void> _passwortAnzeigen(BuildContext context, SchirmSchutz schutz, String adresse, String passwort) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(adresse),
        content: Geheim(
          schutz: schutz,
          kind: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Dein Passwort. Es wird nur jetzt angezeigt; speichere es in deinem Passwortmanager.'),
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

/// Mailbox beantragen. Standardantrag: sofort eingerichtet, Passwort einmal angezeigt;
/// Funktionsadressen und mehr als drei sofort eingerichtete gehen an die Technik (Regel des Servers).
class MailNeuSeite extends StatefulWidget {
  const MailNeuSeite({super.key, required this.api, required this.schutz});
  final IspApi api;
  final SchirmSchutz schutz;

  @override
  State<MailNeuSeite> createState() => _MailNeuSeiteState();
}

class _MailNeuSeiteState extends State<MailNeuSeite> {
  final _lokal = TextEditingController();
  final _name = TextEditingController();
  List<MailDomain>? _domains;
  int? _domain;
  Object? _fehler;
  String? _lokalFehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _lokal.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.mailDomains();
      if (mounted) {
        setState(() {
          _domains = d;
          _domain = d.isEmpty ? null : d.first.id;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _senden() async {
    final l = _lokal.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$').hasMatch(l) || l.contains('..')) {
      return setState(() => _lokalFehler = 'Nur Buchstaben a–z, Ziffern und . _ -; am Anfang und Ende ein Buchstabe oder eine Ziffer.');
    }
    setState(() {
      _lokalFehler = null;
      _arbeitet = true;
    });
    try {
      final b = await widget.api.mailboxBeantragen(domain: _domain!, lokal: l, name: _name.text.trim());
      if (!mounted) return;
      if (b.anfangspasswort != null) {
        await _passwortAnzeigen(context, widget.schutz, b.adresse, b.anfangspasswort!);
      } else if (mounted) {
        final domain = _domains?.where((x) => x.id == _domain).firstOrNull?.domain;
        zeigeMeldung(context, 'Die Adresse ${domain == null ? l : '$l@$domain'} prüft zuerst die Technik. Die Mailbox steht in der Liste als „Wartet auf die Technik“, bis sie entschieden hat.');
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _arbeitet = false);
        zeigeMeldung(context, fehlerText(e), fehler: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _domains;
    return Scaffold(
      appBar: AppBar(title: const Text('Mailbox beantragen')),
      body: _fehler != null
          ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
          : d == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (d.isEmpty)
                      const Hinweis('Für dich gibt es keine Domain, auf der du eine Mailbox beantragen kannst.')
                    else ...[
                      TextField(
                        controller: _lokal,
                        autocorrect: false,
                        decoration: InputDecoration(labelText: 'Adresse vor dem @', errorText: _lokalFehler, border: const OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _domain,
                        decoration: const InputDecoration(labelText: 'Domain', border: OutlineInputBorder()),
                        items: [for (final x in d) DropdownMenuItem(value: x.id, child: Text('@${x.domain}'))],
                        onChanged: (v) => setState(() => _domain = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(controller: _name, decoration: const InputDecoration(labelText: 'Anzeigename (freiwillig)', border: OutlineInputBorder())),
                      const SizedBox(height: 8),
                      const Hinweis('Eine gewöhnliche Adresse wird sofort eingerichtet: du bekommst das Passwort einmal angezeigt. '
                          'Zuerst von der Technik geprüft werden Funktionsadressen wie info@ oder technik@ '
                          'und jede weitere Mailbox, wenn du schon drei hast. Solche Anträge stehen in der Liste als „Wartet auf die Technik“.'),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _arbeitet ? null : _senden, child: const Text('Beantragen')),
                    ],
                  ]),
                ),
    );
  }
}
