// SPDX-License-Identifier: GPL-3.0-or-later
//
// Lange Formulare der Technik straffen (Welle D2, Konzept ISP 4.2): die Pflichtfelder stehen oben,
// der Rest unter «Weitere Angaben». Was dort steht, hat eine Vorgabe, die meistens stimmt.
import 'package:material_ui/material_ui.dart';

/// Aufklappbarer Teil eines Formulars. Die Felder bleiben eingehaengt, auch zugeklappt – ihr Inhalt
/// geht nicht verloren. [offen]: gleich aufgeklappt (z. B. beim Bearbeiten, wenn dort etwas von der
/// Vorgabe abweicht).
class TkWeitereAngaben extends StatelessWidget {
  const TkWeitereAngaben({super.key, required this.kinder, this.offen = false, this.titel = 'Weitere Angaben', this.hinweis});
  final List<Widget> kinder;
  final bool offen;
  final String titel;

  /// Kurz, was dort steht («Eingang, Zertifikat, Grenzen, Notizen»).
  final String? hinweis;

  @override
  Widget build(BuildContext context) => Theme(
        // ohne die Trennlinien der ExpansionTile – das Formular hat eigene Abstaende
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const ValueKey('tk-weitere-angaben'),
          initiallyExpanded: offen,
          maintainState: true,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(top: 4, bottom: 4),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(titel),
          subtitle: hinweis == null ? null : Text(hinweis!),
          children: kinder,
        ),
      );
}
