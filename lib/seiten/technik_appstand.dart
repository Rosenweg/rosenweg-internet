// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_appstand.dart';
import '../daten_technik_ports.dart' show tkZeit;

const _fest = TextStyle(fontFamily: 'monospace');

/// Reiter «App-Versionen» der Technik: welche Fassung der Rosenweg-Apps auf den Geräten läuft. Nur lesen.
class TkAppStandSeite extends StatefulWidget {
  const TkAppStandSeite({super.key, required this.api, required this.fehlerAnzeige, this.veraltet});
  final IspApi api;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  /// Zahl der veralteten Installationen über alle Apps (Zähler am Reiter).
  final ValueChanged<int>? veraltet;

  @override
  State<TkAppStandSeite> createState() => _TkAppStandSeiteState();
}

class _TkAppStandSeiteState extends State<TkAppStandSeite> {
  List<TkAppStand>? _apps;
  int _geraete = 0;
  int _tage = 0;
  final _offen = <String>{};
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await widget.api.tkAppsStand();
      if (!mounted) return;
      setState(() {
        _apps = r.apps;
        _geraete = r.geraete;
        _tage = r.alterTage;
      });
      widget.veraltet?.call(r.veraltet);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final apps = _apps;
    if (apps == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
            'Welche Fassung der Rosenweg-Apps auf den Geräten läuft. Eigene Geräte melden sich beim Updater-Lauf (Gerät nur gehasht), '
            'geteilte Telefone über den adb-Updater (Nebenstelle). · $_geraete Geräte, letzte $_tage Tage',
            style: t.bodySmall),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: _laden, icon: const Icon(Icons.refresh), label: const Text('Aktualisieren'))),
        const SizedBox(height: 12),
        if (apps.isEmpty) Text('Noch keine Meldungen.', style: TextStyle(color: f.onSurfaceVariant, fontStyle: FontStyle.italic)),
        for (final a in apps)
          Card(
            key: ValueKey('appstand-${a.paket}-${a.plattform}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(a.name, style: t.titleSmall),
                  Text(a.plattformTitel, style: _fest.merge(t.bodySmall)),
                  Text(a.aktuellText, style: grau),
                  StatusSchild(a.standText, art: a.veraltet == 0 ? StatusArt.gut : (a.prozent >= 50 ? StatusArt.schlecht : StatusArt.warn)),
                ]),
                if (_offen.contains('${a.paket}/${a.plattform}'))
                  for (final (i, x) in a.liste.indexed)
                    Padding(
                      key: ValueKey('appstand-${a.paket}-${a.plattform}-$i'),
                      padding: const EdgeInsets.only(top: 6),
                      child: DefaultTextStyle.merge(
                        style: (t.bodySmall ?? const TextStyle()).copyWith(color: x.veraltet == true ? f.error : null),
                        child: Wrap(spacing: 12, runSpacing: 2, children: [
                          Text(x.geraet, style: _fest),
                          Text(x.artTitel),
                          Text(x.fassung),
                          if (x.system.isNotEmpty) Text(x.system),
                          Text(x.zuletztIso == null ? '—' : tkZeit(x.zuletztIso)),
                        ]),
                      ),
                    ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(() => _offen.contains('${a.paket}/${a.plattform}') ? _offen.remove('${a.paket}/${a.plattform}') : _offen.add('${a.paket}/${a.plattform}')),
                    child: Text(_offen.contains('${a.paket}/${a.plattform}') ? 'Geräte schliessen' : 'Geräte zeigen (${a.liste.length})'),
                  ),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
