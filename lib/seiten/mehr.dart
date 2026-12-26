// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../daten.dart';
import '../daten_vxlan.dart';
import '../daten_web.dart';
import '../dienste.dart';
import '../modus.dart';
import '../texte.dart';
import 'mail_relay.dart';
import 'netz.dart';
import 'vxlan.dart';
import 'web_routing.dart';

/// Reiter «Mehr» (Welle C): was nur braucht, wer eigene Netze, Server oder Router betreibt. Jeder
/// Eintrag öffnet seine Seite und zeigt, wie viel es dort schon gibt und ob etwas auf die Technik
/// wartet. Oben der Schalter Einfach/Experte (steht auch in den Einstellungen).
class MehrSeite extends StatefulWidget {
  const MehrSeite({super.key, required this.api, required this.dienste, this.technik = false});
  final IspApi api;

  /// Technik-Person: bei Webadresse und Mail-Domain liefert der Server ihr ALLE Einträge. Die eigenen
  /// lassen sich daraus nicht herauslesen, darum steht dort keine Zahl (Teamleiter 26.12.2026).
  final bool technik;
  final Dienste dienste;

  @override
  State<MehrSeite> createState() => _MehrSeiteState();
}

/// Anzahl und Wartende eines Eintrags; null = liess sich nicht laden (dann steht kein Stand da).
typedef _Stand = ({int anzahl, int wartet});

class _MehrSeiteState extends State<MehrSeite> {
  final _stand = <String, _Stand?>{};
  bool _geladen = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  /// Jede Abfrage für sich: scheitert eine, fehlt nur dort der Stand – die Einträge bleiben bedienbar.
  Future<void> _laden() async {
    Future<void> eine(String id, Future<_Stand> Function() holen) async {
      _Stand? s;
      try {
        s = await holen();
      } on Object {
        s = null;
      }
      if (mounted) setState(() => _stand[id] = s);
    }

    await Future.wait([
      eine('netz', () async {
        final n = await widget.api.netzAntraege();
        return (anzahl: n.length, wartet: n.where((a) => a.status == 'pending').length);
      }),
      eine('ports', () async {
        final p = await widget.api.portfreigaben();
        return (anzahl: p.freigaben.length, wartet: p.freigaben.where((x) => x.status == 'beantragt').length);
      }),
      eine('v6', () async {
        final v = await widget.api.v6Praefixe();
        return (anzahl: v.antraege.length, wartet: 0);
      }),
      if (!widget.technik) eine('web', () async {
        final w = await widget.api.webRouten();
        return (anzahl: w.length, wartet: w.where((r) => r.status == 'pending_admin').length);
      }),
      if (!widget.technik) eine('maildomain', () async {
        final m = await widget.api.mailRelays();
        return (anzahl: m.length, wartet: m.where((r) => r.status == 'pending_admin').length);
      }),
      eine('vxlan', () async {
        final v = await widget.api.vxlans();
        return (anzahl: v.vxlans.length, wartet: 0);
      }),
    ]);
    if (mounted) setState(() => _geladen = true);
  }

  String? _zeile(String id) {
    final s = _stand[id];
    if (s == null) return null;
    if (s.anzahl == 0) return 'Noch nichts';
    final n = s.anzahl == 1 ? '1 Eintrag' : '${s.anzahl} Einträge';
    return s.wartet == 0 ? n : '$n · ${s.wartet} ${s.wartet == 1 ? 'wartet' : 'warten'} auf die Technik';
  }

  Future<void> _oeffnen(Future<void> Function() seite) async {
    await seite();
    if (mounted) await _laden();
  }

  Future<void> _seite(Widget seite) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => seite));

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Widget eintrag(String id, IconData symbol, String titel, String wozu, Future<void> Function() seite) {
      final stand = _zeile(id);
      final wartet = (_stand[id]?.wartet ?? 0) > 0;
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          key: ValueKey('mehr-$id'),
          leading: Icon(symbol),
          title: Text(titel),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(wozu),
            if (stand != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(stand, key: ValueKey('mehr-$id-stand'), style: t.bodySmall?.copyWith(color: wartet ? f.tertiary : f.onSurfaceVariant, fontWeight: wartet ? FontWeight.w600 : null)),
              ),
          ]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _oeffnen(seite),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const ModusSchalter(),
        const SizedBox(height: 12),
        const Erklaerung('Das hier braucht nur, wer eigene Netze, Server oder Router betreibt. Anträge bewilligt die Technik.'),
        const SizedBox(height: 12),
        if (!_geladen && _stand.isEmpty) const LinearProgressIndicator(),
        eintrag('netz', Icons.lan_outlined, Wort.eigenesNetz, 'Ein eigenes Netz oder WLAN, getrennt vom Hausnetz.',
            () => NetzSeite.oeffnen(context, api: widget.api, dienste: widget.dienste, teil: NetzTeil.netze)),
        eintrag('ports', Icons.swap_horiz, mitFach(Wort.vonAussenKurz, Wort.vonAussenFach), 'Ein Gerät für Nachbarn oder aus dem Internet erreichbar machen.',
            () => NetzSeite.oeffnen(context, api: widget.api, dienste: widget.dienste, teil: NetzTeil.ports)),
        eintrag('v6', Icons.router_outlined, mitFach(Wort.v6Router, Wort.v6RouterFach), 'Eigene IPv6-Netze hinter deinem Router.',
            () => NetzSeite.oeffnen(context, api: widget.api, dienste: widget.dienste, teil: NetzTeil.v6)),
        eintrag('web', Icons.public, mitFach(Wort.webadresse, Wort.webadresseFach), 'Einen Namen im Internet auf ein Gerät in deinem Netz zeigen lassen oder weiterleiten.',
            () => _seite(WebRoutingSeite(api: widget.api))),
        eintrag('maildomain', Icons.dns_outlined, mitFach(Wort.mailDomain, Wort.mailDomainFach), 'Du betreibst einen eigenen Mailserver. Der Rosenweg filtert Spam und reicht die Mails weiter.',
            () => _seite(MailRelaySeite(api: widget.api))),
        eintrag('vxlan', Icons.cable, mitFach(Wort.netzeVerbindenKurz, Wort.netzeVerbindenFach), 'Eigene Netze in verschiedenen Wohnungen miteinander verbinden.',
            () => _seite(VxlanSeite(api: widget.api))),
      ]),
    );
  }
}

/// Schalter Einfach/Experte, für den Reiter «Mehr» und die Einstellungen.
class ModusSchalter extends StatelessWidget {
  const ModusSchalter({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: experte,
        builder: (context, an, _) => SwitchListTile(
          key: const ValueKey('modus-schalter'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.tune),
          title: const Text('Experten-Ansicht'),
          subtitle: Text(an ? 'Zeigt zusätzlich die Fachwörter und alle Felder.' : 'Aus: Alltagswörter und geführte Wege. Es fehlt nichts.'),
          value: an,
          onChanged: (v) => modusSetzen(v),
        ),
      );
}
