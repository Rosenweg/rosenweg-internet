// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../daten.dart';
import '../dienste.dart';
import 'mail.dart';
import 'vpn.dart';

/// Ab dieser Breite stehen VPN und Mail nebeneinander.
const vpnMailNebeneinanderAb = 900.0;

/// Reiter «VPN & Mail» (Welle C, Stefan 25.12.2026: zusammen): zwei Abschnitte auf einer Seite – am
/// Handy untereinander, am Desktop nebeneinander.
class VpnMailSeite extends StatefulWidget {
  const VpnMailSeite({super.key, required this.api, required this.dienste, this.name});
  final IspApi api;
  final Dienste dienste;
  final String? name;

  @override
  State<VpnMailSeite> createState() => _VpnMailSeiteState();
}

class _VpnMailSeiteState extends State<VpnMailSeite> {
  /// Zaehlt beim Herunterziehen hoch: beide Abschnitte laden neu.
  int _runde = 0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final t = Theme.of(context).textTheme;
        Widget titel(String text, IconData symbol) => Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Row(children: [
                Icon(symbol),
                const SizedBox(width: 8),
                Text(text, style: t.titleLarge),
              ]),
            );
        final vpn = Column(key: const ValueKey('vm-vpn'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          titel('VPN', Icons.vpn_key_outlined),
          VpnSeite(key: ValueKey('vpn-$_runde'), api: widget.api, dienste: widget.dienste, eingebettet: true),
        ]);
        final mail = Column(key: const ValueKey('vm-mail'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          titel('Mail', Icons.mail_outline),
          MailSeite(key: ValueKey('mail-$_runde'), api: widget.api, dienste: widget.dienste, name: widget.name, eingebettet: true),
        ]);
        final breit = c.maxWidth >= vpnMailNebeneinanderAb;
        return RefreshIndicator(
          onRefresh: () async => setState(() => _runde++),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (breit)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: vpn),
                const SizedBox(width: 24),
                Expanded(child: mail),
              ])
            else ...[
              vpn,
              const SizedBox(height: 24),
              mail,
            ],
          ]),
        );
      });
}
