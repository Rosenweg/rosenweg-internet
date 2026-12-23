// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';

import '../daten.dart';
import '../daten_technik_noc.dart';
import '../daten_technik_noc_server.dart';
import '../daten_technik_ports.dart' show tkFehlerText;
import 'technik_noc.dart';
import 'technik_noc_geraete.dart';

const _rand = Color(0xFF334155);
const _leise = Color(0xFF94A3B8);
const _hell = Color(0xFFF1F5F9);
const _text = Color(0xFFCBD5E1);
const _fest = TextStyle(fontFamily: 'monospace');
const _klein = TextStyle(fontFamily: 'monospace', fontSize: 11, color: _leise, height: 1.4);
const _gross = TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _hell, height: 1.1);

/// Eine Kachel aus [NocKachelDaten]: Kopf mit Lampe, grosse Zahl, Balken, leise Zeilen, Etiketten, Punkte.
class NocDatenKachel extends StatelessWidget {
  const NocDatenKachel(this.daten, {super.key});
  final NocKachelDaten daten;

  Color _etikettFarbe(String stufe) => switch (stufe) {
        'rot' => nocFarbe(NocLampe.rot),
        'gelb' => nocFarbe(NocLampe.gelb),
        'info' => nocFarbe(NocLampe.blau),
        _ => _rand,
      };

  @override
  Widget build(BuildContext context) {
    final d = daten;
    final kachel = NocKachel(titel: d.titel, lampe: d.lampe, rechts: d.rechts.isEmpty ? null : d.rechts, kinder: [
      if (d.gross.isNotEmpty)
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(d.gross, style: d.grossLampe == null ? _gross : _gross.copyWith(color: nocFarbe(d.grossLampe!))),
          if (d.grossZusatz.isNotEmpty) ...[const SizedBox(width: 8), Flexible(child: Text(d.grossZusatz, style: _klein))],
        ]),
      for (final b in d.balken)
        b.prozent == null
            ? Text('${b.name} ${b.wert}', style: _klein)
            : NocBalken(name: b.name, zahl: b.wert, anteil: (b.prozent! / 100).toDouble(), titel: b.titel, farbe: nocFarbe(b.lampe)),
      for (final z in d.leise) Text(z, style: _klein),
      if (d.etiketten.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            for (final e in d.etiketten)
              Opacity(
                opacity: e.stufe == 'stumm' ? 0.55 : 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(border: Border.all(color: _etikettFarbe(e.stufe)), borderRadius: BorderRadius.circular(4)),
                  child: Text(e.text.toUpperCase(), style: _fest.copyWith(fontSize: 10, color: e.stufe == 'stumm' ? _text : _etikettFarbe(e.stufe))),
                ),
              ),
          ]),
        ),
      if (d.punkte.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final p in d.punkte) NocPille(p)])),
    ]);
    return d.hinweis.isEmpty ? kachel : Tooltip(message: d.hinweis, child: kachel);
  }
}

/// Blöcke «Server · Proxmox-Cluster» und «Backup-Server · PBS».
class NocServerBlock extends StatelessWidget {
  const NocServerBlock({super.key, required this.api, required this.intervall, required this.jetzt});
  final IspApi api;
  final Duration intervall;
  final Listenable jetzt;

  Widget _teil(String key, String titel, NocServerTeil? t, {NocLampe? lampe, String fehler = ''}) => Column(key: ValueKey(key), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        NocBlockKopf(lampe: lampe ?? t?.lampe ?? NocLampe.gelb, titel: titel, zusatz: t?.kopf ?? '', fehler: fehler),
        if (t == null && fehler.isEmpty) const Text('lade…', style: _klein),
        if (t != null) NocGitter(zellen: [for (final (i, k) in t.kacheln.indexed) (breit: k.breit, kind: NocDatenKachel(k, key: ValueKey('$key-$i')))]),
      ]);

  @override
  Widget build(BuildContext context) => NocLader<NocServer>(
        laden: api.tkNocServer,
        intervall: intervall,
        jetzt: jetzt,
        bau: (context, d, fehler) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Fällt der Abruf aus, wird wie im Web die Lampe des Clusters rot und der Fehler steht daneben
          _teil('noc-pve', 'Server · Proxmox-Cluster', d?.pve, lampe: fehler != null ? NocLampe.rot : null, fehler: fehler == null ? '' : 'Server: ${tkFehlerText(fehler)}'),
          _teil('noc-pbs', 'Backup-Server · PBS', d?.pbs),
        ]),
      );
}
