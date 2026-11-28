// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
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
/// Auf geteilten Telefonen nur lesend: Uebersicht (Lage, Anschluss, Stoerung melden) und
/// das Gast-WLAN; kein Haus-Passwort, kein VPN, keine MAC, keine Mailboxen.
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
    final geteilt = sitzung.geteiltesTelefon;
    return RosenwegGeruest(
      titel: Text(sitzung.app.name),
      logo: Padding(
        padding: const EdgeInsets.all(10),
        child: Image.asset('assets/logo/rosenweg-internet-klein.png', semanticLabel: 'Logo'),
      ),
      aktionen: [_Menue(sitzung: sitzung)],
      ziele: [
        GeruestZiel(
          titel: 'Übersicht',
          symbol: Icons.home_outlined,
          gewaehltSymbol: Icons.home,
          seite: (_) => UebersichtSeite(api: _api, dienste: _dienste, nurLesen: geteilt),
        ),
        GeruestZiel(
          titel: 'WLAN',
          symbol: Icons.wifi_outlined,
          gewaehltSymbol: Icons.wifi,
          seite: (_) => WlanSeite(api: _api, dienste: _dienste, nurGast: geteilt),
        ),
        if (!geteilt) ...[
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

/// Menue oben rechts: Anmeldung (echter Stand aus der Basis), Ueber, Abmelden.
/// Auf geteilten Telefonen meldet Rosenweg Geraet ab, dann gibt es den Punkt nicht.
class _Menue extends StatelessWidget {
  const _Menue({required this.sitzung});
  final RosenwegSitzung sitzung;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Mehr',
        onSelected: (w) async {
          switch (w) {
            case 'anmeldung':
              await zeigeAnmeldung(context, sitzung);
            case 'ueber':
              await zeigeUeber(context, sitzung.app);
            case 'abmelden':
              if (await frage(context, 'Abmelden?', 'Danach musst du dich neu anmelden.', ja: 'Abmelden')) {
                await sitzung.abmelden();
              }
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'anmeldung', child: Text('Anmeldung: ${sitzung.name ?? 'angemeldet'}')),
          PopupMenuItem(value: 'ueber', child: Text('Über ${sitzung.app.name}')),
          if (!sitzung.geteiltesTelefon) const PopupMenuItem(value: 'abmelden', child: Text('Abmelden')),
        ],
      );
}
