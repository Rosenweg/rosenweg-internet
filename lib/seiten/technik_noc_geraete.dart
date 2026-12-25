// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../daten.dart';
import '../daten_technik_noc.dart';
import '../daten_technik_noc_geraete.dart';
import '../daten_technik_ports.dart' show tkFehlerText;
import '../dienste.dart';
import 'technik_noc.dart';

const _kachelGrund = Color(0xFF162033);
const _rand = Color(0xFF334155);
const _leise = Color(0xFF94A3B8);
const _hell = Color(0xFFF1F5F9);
const _text = Color(0xFFCBD5E1);
const _fest = TextStyle(fontFamily: 'monospace');
const _klein = TextStyle(fontFamily: 'monospace', fontSize: 11, color: _leise, height: 1.4);
const _gross = TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _hell, height: 1.1);

/// Lädt einen Block des Lagebilds für sich: beim Öffnen, im Takt und wenn [jetzt] sich meldet
/// (Knopf «NOW»). Bei einem Fehler bleibt das letzte Bild stehen, der Fehler steht daneben.
class NocLader<T> extends StatefulWidget {
  const NocLader({super.key, required this.laden, required this.intervall, required this.jetzt, required this.bau});
  final Future<T> Function() laden;
  final Duration intervall;
  final Listenable jetzt;
  final Widget Function(BuildContext context, T? daten, Object? fehler) bau;

  @override
  State<NocLader<T>> createState() => _NocLaderState<T>();
}

class _NocLaderState<T> extends State<NocLader<T>> {
  T? _daten;
  Object? _fehler;
  bool _laedt = false;
  late final Timer _takt;

  @override
  void initState() {
    super.initState();
    _laden();
    _takt = Timer.periodic(widget.intervall, (_) => _laden());
    widget.jetzt.addListener(_laden);
  }

  @override
  void dispose() {
    widget.jetzt.removeListener(_laden);
    _takt.cancel();
    super.dispose();
  }

  Future<void> _laden() async {
    if (_laedt) return;
    _laedt = true;
    try {
      final d = await widget.laden();
      if (mounted) {
        setState(() {
          _daten = d;
          _fehler = null;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _fehler = e);
    } finally {
      _laedt = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.bau(context, _daten, _fehler);
}

Color _stufenFarbe(String stufe) => switch (stufe) {
      'rot' => nocFarbe(NocLampe.rot),
      'gelb' => nocFarbe(NocLampe.gelb),
      'info' => nocFarbe(NocLampe.blau),
      _ => _rand,
    };

/// Eine Karte je Gerät: farbiger Rand links, Lampe, Name, rechts die Zeit, darunter Zeilen und Etiketten.
class NocKarte extends StatelessWidget {
  const NocKarte(this.daten, {super.key, this.unten});
  final NocKartenDaten daten;

  /// Zusatz unter den Zeilen (z. B. der Knopf «Schirmbild»).
  final Widget? unten;

  @override
  Widget build(BuildContext context) {
    final karte = Opacity(
      opacity: daten.lampe == NocLampe.grau ? 0.7 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: daten.lampe == NocLampe.rot ? const Color(0xFF3B1620) : _kachelGrund,
          border: Border(left: BorderSide(color: nocFarbe(daten.lampe), width: 4), top: const BorderSide(color: _rand), right: const BorderSide(color: _rand), bottom: const BorderSide(color: _rand)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            NocLed(daten.lampe),
            const SizedBox(width: 7),
            Expanded(child: Text(daten.name, style: _fest.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: _hell), overflow: TextOverflow.ellipsis)),
            Text(daten.zeit, style: _klein),
          ]),
          for (final z in daten.zeilen) Text(z, style: _klein, overflow: TextOverflow.ellipsis),
          if (daten.etiketten.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Wrap(spacing: 4, runSpacing: 4, children: [
                for (final e in daten.etiketten)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(border: Border.all(color: _stufenFarbe(e.stufe)), borderRadius: BorderRadius.circular(4)),
                    child: Text(e.text.toUpperCase(), style: _fest.copyWith(fontSize: 10, color: e.stufe.isEmpty ? _text : _stufenFarbe(e.stufe))),
                  ),
              ]),
            ),
          ?unten,
        ]),
      ),
    );
    return daten.titel.isEmpty ? karte : Tooltip(message: daten.titel, child: karte);
  }
}

/// Karten nebeneinander, so viele wie Platz haben (mindestens 200 px je Karte).
class NocKartenRaster extends StatelessWidget {
  const NocKartenRaster({super.key, required this.karten});
  final List<Widget> karten;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const luecke = 8.0;
        final spalten = (c.maxWidth / 208).floor().clamp(1, 12);
        final b = (c.maxWidth - luecke * (spalten - 1)) / spalten;
        return Wrap(spacing: luecke, runSpacing: luecke, children: [for (final k in karten) SizedBox(width: b, child: k)]);
      });
}

String _blockFehler(String name, Object? fehler) => fehler == null ? '' : '$name: ${tkFehlerText(fehler)}';

/// Block «Stationen»: Zähler und eine Karte je Gerät, rot und gelb zuerst (Reihenfolge vom Server).
class NocStationenBlock extends StatelessWidget {
  const NocStationenBlock({super.key, required this.api, required this.intervall, required this.jetzt});
  final IspApi api;
  final Duration intervall;
  final Listenable jetzt;

  @override
  Widget build(BuildContext context) => NocLader<NocStationen>(
        laden: api.tkNocStationen,
        intervall: intervall,
        jetzt: jetzt,
        bau: (context, d, fehler) {
          final warn = d == null ? 0 : d.warnungen + d.stoerungen;
          return Column(key: const ValueKey('noc-stationen'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NocBlockKopf(lampe: fehler != null ? NocLampe.rot : (d?.lampe ?? NocLampe.gelb), titel: 'Stationen', fehler: _blockFehler('Stationen', fehler)),
            NocGitter(zellen: [
              (
                breit: false,
                kind: NocKachel(key: const ValueKey('noc-st-online'), titel: 'Erreichbar', kinder: [
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text(d == null ? '—' : '${d.online}', style: _gross.copyWith(color: nocFarbe(NocLampe.gruen))),
                    const SizedBox(width: 8),
                    Text('/ ${d?.gesamt ?? '?'}', style: _klein),
                  ]),
                  Text(d?.onlineLeise ?? '', style: _klein),
                ]),
              ),
              (
                breit: false,
                kind: NocKachel(key: const ValueKey('noc-st-offline'), titel: 'Nicht erreichbar', kinder: [
                  Text(d == null ? '—' : '${d.offline}', style: d != null && d.offlineRot ? _gross.copyWith(color: nocFarbe(NocLampe.rot)) : _gross),
                  Text(d?.offlineLeise ?? '', style: _klein),
                ]),
              ),
              (
                breit: false,
                kind: NocKachel(key: const ValueKey('noc-st-warn'), titel: 'Warnungen', kinder: [
                  Text(d == null ? '—' : '$warn',
                      style: _gross.copyWith(color: d == null ? _hell : nocFarbe(d.stoerungen > 0 ? NocLampe.rot : (d.warnungen > 0 ? NocLampe.gelb : NocLampe.gruen)))),
                  Text(d?.warnLeise ?? '', style: _klein),
                ]),
              ),
              (
                breit: false,
                kind: NocKachel(key: const ValueKey('noc-st-arbeit'), titel: 'Update · Wartung', kinder: [
                  Text(d == null ? '—' : '${d.arbeiten}', style: d != null && d.arbeiten > 0 ? _gross.copyWith(color: nocFarbe(NocLampe.blau)) : _gross),
                  const Text('laufend oder angefordert', style: _klein),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            if (d == null && fehler == null) const Text('lade…', style: _klein),
            if (d != null && d.karten.isEmpty) const Text('keine Stationen eingetragen', style: _klein),
            if (d != null && d.karten.isNotEmpty) NocKartenRaster(karten: [for (final (i, k) in d.karten.indexed) NocKarte(k, key: ValueKey('noc-st-$i'))]),
          ]);
        },
      );
}

/// Block «Telefone · Fernwartung»: eine Karte je geteiltem Telefon; blau = eine Sitzung läuft.
class NocFernwartungBlock extends StatelessWidget {
  const NocFernwartungBlock({super.key, required this.api, required this.intervall, required this.jetzt});
  final IspApi api;
  final Duration intervall;
  final Listenable jetzt;

  @override
  Widget build(BuildContext context) => NocLader<NocFernwartung>(
        laden: api.tkNocFernwartung,
        intervall: intervall,
        jetzt: jetzt,
        bau: (context, d, fehler) => Column(key: const ValueKey('noc-fernwartung'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NocBlockKopf(lampe: fehler != null ? NocLampe.rot : (d?.lampe ?? NocLampe.grau), titel: 'Telefone · Fernwartung', zusatz: d?.kopf ?? '', fehler: _blockFehler('Fernwartung', fehler)),
          if (d == null && fehler == null) const Text('lade…', style: _klein),
          if (d != null && !d.eingerichtet) const Text('adb-zentrale noch nicht eingerichtet', style: _klein),
          if (d != null && d.eingerichtet && d.karten.isEmpty) const Text('keine geteilten Telefone', style: _klein),
          if (d != null && d.eingerichtet && d.karten.isNotEmpty) NocKartenRaster(karten: [for (final (i, k) in d.karten.indexed) NocKarte(k, key: ValueKey('noc-fw-$i'))]),
        ]),
      );
}

/// Block «Apps · Android-Dauertest»: eine Karte je App, rot zuerst; das Schirmbild kommt erst auf Tipp.
class NocAppsBlock extends StatefulWidget {
  const NocAppsBlock({super.key, required this.api, required this.dienste, required this.intervall, required this.jetzt});
  final IspApi api;
  final Dienste dienste;
  final Duration intervall;
  final Listenable jetzt;

  @override
  State<NocAppsBlock> createState() => _NocAppsBlockState();
}

class _NocAppsBlockState extends State<NocAppsBlock> {
  String? _kennung;
  Uint8List? _bild;
  Object? _bildFehler;

  /// Wie im Web: ein Tipp zeigt das Schirmbild, ein zweiter auf dieselbe App nimmt es wieder weg.
  Future<void> _schirmbild(String kennung) async {
    if (_kennung == kennung && _bild != null) {
      setState(() {
        _kennung = null;
        _bild = null;
      });
      return;
    }
    setState(() => _bildFehler = null);
    try {
      final b = await widget.api.tkNocSchirmbild(kennung);
      if (!mounted) return;
      setState(() {
        _kennung = kennung;
        _bild = b;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _bildFehler = e);
    }
  }

  @override
  Widget build(BuildContext context) => NocLader<NocApps>(
        laden: widget.api.tkNocApps,
        intervall: widget.intervall,
        jetzt: widget.jetzt,
        bau: (context, d, fehler) {
          final bild = _bild;
          return Column(key: const ValueKey('noc-apps'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NocBlockKopf(
              lampe: fehler != null ? NocLampe.rot : (d?.lampe ?? NocLampe.grau),
              titel: 'Apps · Android-Dauertest',
              zusatz: d?.kopf ?? '',
              fehler: fehler != null ? _blockFehler('Apps', fehler) : _blockFehler('Schirmbild', _bildFehler),
            ),
            if (d == null && fehler == null) const Text('lade…', style: _klein),
            if (d != null && d.apps.isEmpty) const Text('noch kein Lauf', style: _klein),
            if (d != null && d.apps.isNotEmpty)
              NocKartenRaster(karten: [
                for (final a in d.apps)
                  NocKarte(
                    a.karte,
                    key: ValueKey('noc-app-${a.kennung}'),
                    unten: a.schirmbild
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => _schirmbild(a.kennung),
                              style: TextButton.styleFrom(foregroundColor: _text, padding: EdgeInsets.zero, minimumSize: const Size(48, 32), visualDensity: VisualDensity.compact),
                              child: Text(_kennung == a.kennung && bild != null ? 'Schirmbild verbergen' : 'Schirmbild', style: _klein.copyWith(decoration: TextDecoration.underline)),
                            ),
                          )
                        : null,
                  ),
              ]),
            if (bild != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                // Das Bild zeigt den Bildschirm des Test-Telefons: geschützt, solange es offen ist, nirgends aufbewahrt
                child: Geheim(
                  schutz: widget.dienste.schutz,
                  kind: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 448),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(bild, key: const ValueKey('noc-schirmbild'), semanticLabel: 'Schirmbild $_kennung', gaplessPlayback: true, errorBuilder: (_, _, _) => const Text('Das Schirmbild lässt sich nicht anzeigen.', style: _klein)),
                      ),
                    ),
                  ),
                ),
              ),
          ]);
        },
      );
}
