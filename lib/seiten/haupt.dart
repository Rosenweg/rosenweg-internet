// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import 'mail.dart';
import 'uebersicht.dart';
import 'vpn.dart';
import 'wlan.dart';

/// Die App nach der Anmeldung. Das Geruest aus rosenweg_basis legt die Bereiche auf dem
/// Handy unten und am Desktop (ab 840 px, Stationen, Laptops) links ab.
///
/// Fuer Bewohner, immer rot: nur Eigenes, keine Verwaltung (die bleibt in der ISP-Verwaltung).
class Haupt extends StatefulWidget {
  const Haupt({super.key, required this.sitzung, this.dienste});
  final RosenwegSitzung sitzung;
  final Dienste? dienste;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> {
  late final Dienste _dienste = widget.dienste ?? Dienste();
  late final InternetApi _api = InternetApi(widget.sitzung.api);

  @override
  Widget build(BuildContext context) {
    final sitzung = widget.sitzung;
    return RosenwegGeruest(
      titel: Text(sitzung.app.name),
      logo: Padding(
        padding: const EdgeInsets.all(10),
        child: Image.asset('assets/logo/rosenweg-internet-klein.png', semanticLabel: 'Logo'),
      ),
      sitzung: sitzung,
      ziele: [
        GeruestZiel(
          titel: 'Übersicht',
          symbol: Icons.home_outlined,
          gewaehltSymbol: Icons.home,
          seite: (_) => UebersichtSeite(api: _api, dienste: _dienste),
        ),
        GeruestZiel(
          titel: 'WLAN',
          symbol: Icons.wifi_outlined,
          gewaehltSymbol: Icons.wifi,
          seite: (_) => WlanSeite(api: _api, dienste: _dienste),
        ),
        ...[
          GeruestZiel(
            titel: 'VPN',
            symbol: Icons.vpn_key_outlined,
            gewaehltSymbol: Icons.vpn_key,
            seite: (_) => VpnSeite(api: _api, dienste: _dienste),
          ),
          GeruestZiel(
            titel: 'Mail',
            symbol: Icons.mail_outline,
            gewaehltSymbol: Icons.mail,
            seite: (_) => MailSeite(api: _api, dienste: _dienste),
          ),
        ],
      ],
    );
  }
}
