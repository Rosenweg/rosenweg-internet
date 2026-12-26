// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import 'allgemein.dart';
import 'anschluss.dart';
import 'erschliessung.dart';
import 'start.dart';

/// Reiter «Anschluss» (Welle C): je Erschliessung eine Karte mit ihrem Namen (nie «Mein Anschluss»)
/// samt Geräten und Gast-WLAN an der Dose; darunter, getrennt, das Gerät an einem allgemeinen
/// Anschluss und der Antrag auf eine Erschliessung. Eigene Netze stehen nicht hier (Regel
/// «Anträge ≠ Anschlüsse»), sondern im Reiter «Mehr».
class AnschlussSeite extends StatefulWidget {
  const AnschlussSeite({super.key, required this.api});
  final IspApi api;

  @override
  State<AnschlussSeite> createState() => _AnschlussSeiteState();
}

class _AnschlussSeiteState extends State<AnschlussSeite> {
  List<Anschluss>? _anschluesse;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final a = await widget.api.anschluesse();
      if (mounted) setState(() => _anschluesse = a);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final anschluesse = _anschluesse;
    if (anschluesse == null) return const LadeAnzeige();
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (anschluesse.isEmpty) ...[
            const Abschnitt(
              titel: 'Anschluss',
              symbol: Icons.router_outlined,
              kind: Text('Für Sie ist kein Anschluss erfasst. Den gibt es für Bewohner ab dem Einzug. '
                  'Fehlt er trotzdem, melden Sie sich bitte bei der Technik.'),
            ),
            const SizedBox(height: 8),
          ],
          for (final a in anschluesse) ...[
            AnschlussKarte(anschluss: a, api: widget.api, geaendert: _laden),
            const SizedBox(height: 8),
          ],
          // Eigenes Geraet an einer Dose, die zu keiner Wohnung gehoert; ohne Anschluss oder ohne
          // Server-Funktion erscheint nichts.
          if (anschluesse.isNotEmpty) ...[
            AllgemeinTeil(api: widget.api, anschluesse: anschluesse, geaendert: _laden),
            const SizedBox(height: 8),
          ],
          // Objekt ohne Anschluss -> Antrag auf Erschliessung. Erscheint nur, wenn der Server ein solches
          // Objekt oder einen eigenen Antrag meldet.
          ErschliessungTeil(api: widget.api),
          const AnbieterKarte(),
        ],
      ),
    );
  }
}
