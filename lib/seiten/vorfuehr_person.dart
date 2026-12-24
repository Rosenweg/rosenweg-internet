// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../attrappe.dart';

/// Vorfuehrung: als wen man die App sieht (Bewohnerin, Technik, Praesident, ohne Wohnung).
/// Nur erfundene Daten; die Wahl stellt die Attrappe um ([vorfuehrPersonSetzen]).
///
/// [gewechselt] laeuft nach dem Umstellen (Haupt laedt dann die Rechte neu).
class VorfuehrPersonWahl extends StatelessWidget {
  const VorfuehrPersonWahl({super.key, this.gewechselt});
  final void Function(VorfuehrPerson person)? gewechselt;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<VorfuehrPerson>(
        valueListenable: vorfuehrPerson,
        builder: (context, person, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final p in VorfuehrPerson.values)
              ChoiceChip(
                key: Key('vorfuehr-${p.name}'),
                label: Text(p.titel),
                selected: p == person,
                onSelected: (an) {
                  if (!an || p == person) return;
                  vorfuehrPersonSetzen(p);
                  gewechselt?.call(p);
                },
              ),
          ]),
          const SizedBox(height: 4),
          Text(person.text, style: Theme.of(context).textTheme.bodySmall),
        ]),
      );
}

/// Schmales Band ueber der Uebersicht der Vorfuehrung: zeigt die Person und laesst sie wechseln.
class VorfuehrPersonBand extends StatelessWidget {
  const VorfuehrPersonBand({super.key, this.gewechselt});
  final void Function(VorfuehrPerson person)? gewechselt;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return Material(
      color: f.secondaryContainer,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Vorführung mit erfundenen Daten – ansehen als:', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: f.onSecondaryContainer)),
          const SizedBox(height: 4),
          VorfuehrPersonWahl(gewechselt: gewechselt),
        ]),
      ),
    );
  }
}
