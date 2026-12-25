// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_noc.dart';
import '../daten_technik_noc_runner.dart';
import '../daten_technik_ports.dart' show tkFehlerText;
import '../dienste.dart';
import 'technik_noc.dart';
import 'technik_noc_geraete.dart';

const _grund = Color(0xFF0F172A);
const _kachelGrund = Color(0xFF162033);
const _rand = Color(0xFF334155);
const _leise = Color(0xFF94A3B8);
const _hell = Color(0xFFF1F5F9);
const _text = Color(0xFFCBD5E1);
const _cyan = Color(0xFF67E8F9);
const _fest = TextStyle(fontFamily: 'monospace');
const _klein = TextStyle(fontFamily: 'monospace', fontSize: 11, color: _leise, height: 1.4);
const _label = TextStyle(fontFamily: 'monospace', fontSize: 11, letterSpacing: 0.8, color: _leise);
const _gross = TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _hell, height: 1.1);
const _mittel = TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: _hell, height: 1.15);

Future<void> _oeffnen(BuildContext context, Dienste dienste, String? url) async {
  if (url == null) return;
  final ok = await dienste.oeffnen(Uri.parse(url));
  if (!ok && context.mounted) zeigeMeldung(context, 'Der Link liess sich nicht öffnen: $url');
}

/// Zeile eines Laufs: links Text und Ort, rechts Ergebnis und Zeit; mit Link öffnet ein Tipp den Lauf auf GitHub.
class NocLaufZeileAnzeige extends StatelessWidget {
  const NocLaufZeileAnzeige(this.zeile, {super.key, required this.dienste});
  final NocLaufZeile zeile;
  final Dienste dienste;

  @override
  Widget build(BuildContext context) {
    final z = zeile;
    final inhalt = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(
          child: Text.rich(
            TextSpan(style: _klein, children: [
              TextSpan(text: z.text, style: z.url == null ? null : const TextStyle(decoration: TextDecoration.underline)),
              if (z.wo.isNotEmpty) TextSpan(text: ' ${z.wo}', style: const TextStyle(color: Color(0xFF64748B))),
            ]),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        if (z.ergebnis.isNotEmpty) Text(z.ergebnis, style: _klein.copyWith(color: nocFarbe(z.ergebnisLampe ?? NocLampe.grau))),
        if (z.ergebnis.isNotEmpty && z.rechts.isNotEmpty) const Text(' · ', style: _klein),
        Text(z.rechts, style: _klein),
      ]),
    );
    return z.url == null ? inhalt : GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _oeffnen(context, dienste, z.url), child: inhalt);
  }
}

/// Block «Runner · GitHub Actions»: eigene Runner, GitHub-Runner, Wächter, Warteschlange, letzte Jobs
/// und die Kachel «Actions · offene Läufe» (führt zur Unterseite).
class NocRunnerBlock extends StatelessWidget {
  const NocRunnerBlock({super.key, required this.api, required this.dienste, required this.intervall, required this.jetzt, required this.alleLaeufe});
  final IspApi api;
  final Dienste dienste;
  final Duration intervall;
  final Listenable jetzt;

  /// Öffnet die Unterseite mit allen laufenden und wartenden Läufen.
  final VoidCallback alleLaeufe;

  Widget _karte(BuildContext context, NocRunnerKarte k, Key key) {
    final karte = NocKarte(
      k.karte,
      key: key,
      unten: k.prozent == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: (k.prozent! / 100).clamp(0, 1).toDouble(), minHeight: 5, backgroundColor: _rand, color: const Color(0xFF22D3EE)),
              ),
            ),
    );
    return k.url == null ? karte : GestureDetector(onTap: () => _oeffnen(context, dienste, k.url), child: karte);
  }

  Widget _liste(String titel, List<NocLaufZeile> zeilen, String leer) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titel.toUpperCase(), style: _label),
        if (zeilen.isEmpty) Text(leer, style: _klein),
        for (final z in zeilen) NocLaufZeileAnzeige(z, dienste: dienste),
      ]);

  @override
  Widget build(BuildContext context) => NocLader<NocRunner>(
        laden: api.tkNocRunner,
        intervall: intervall,
        jetzt: jetzt,
        bau: (context, d, fehler) {
          final runner = d?.runner ?? const [];
          final github = d?.github ?? const [];
          return Column(key: const ValueKey('noc-runner'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            NocBlockKopf(
              lampe: fehler != null ? NocLampe.rot : (d?.lampe ?? NocLampe.grau),
              titel: 'Runner · GitHub Actions',
              zusatz: d?.kopf ?? '',
              fehler: fehler != null ? 'Runner: ${tkFehlerText(fehler)}' : (d?.warnungen ?? ''),
            ),
            if (d == null && fehler == null) const Text('lade…', style: _klein),
            if (d != null && runner.isEmpty) const Text('noch kein Bericht', style: _klein),
            if (runner.isNotEmpty) NocKartenRaster(karten: [for (final (i, k) in runner.indexed) _karte(context, k, ValueKey('noc-runner-$i'))]),
            if (d != null) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(d.githubKopf.toUpperCase(), style: _label)),
                Text(d.githubStand, style: _klein),
              ]),
              const SizedBox(height: 4),
              NocKartenRaster(karten: [for (final (i, k) in github.indexed) _karte(context, k, ValueKey('noc-github-$i'))]),
              const SizedBox(height: 6),
              for (final z in d.fuss) Text(z, style: _klein),
              const SizedBox(height: 6),
              LayoutBuilder(builder: (context, c) {
                final b = c.maxWidth >= 768 ? (c.maxWidth - 12) / 2 : c.maxWidth;
                return Wrap(spacing: 12, runSpacing: 8, children: [
                  SizedBox(key: const ValueKey('noc-runner-warten'), width: b, child: _liste(d.warteschlangeKopf, d.warteschlange, 'nichts wartet')),
                  SizedBox(key: const ValueKey('noc-runner-letzte'), width: b, child: _liste('Letzte Jobs', d.letzteJobs, 'noch keine')),
                ]);
              }),
              const SizedBox(height: 8),
              // Kachel «Actions»: ein Tipp öffnet die Unterseite mit allen Läufen
              GestureDetector(
                key: const ValueKey('noc-runner-offen'),
                behavior: HitTestBehavior.opaque,
                onTap: alleLaeufe,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: _kachelGrund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(10)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Expanded(child: Text('ACTIONS · OFFENE LÄUFE', style: _label)),
                      Text('alle Läufe →', style: _klein.copyWith(color: _cyan)),
                    ]),
                    Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('${d.offenAnzahl}', style: _mittel),
                      Text(d.offenText, style: _klein.copyWith(color: _text)),
                    ]),
                    for (final z in d.offen) NocLaufZeileAnzeige(z, dienste: dienste),
                    if (d.offenWeitere > 0) Text('… und ${d.offenWeitere} weitere', style: _klein),
                  ]),
                ),
              ),
            ],
          ]);
        },
      );
}

/// Unterseite «Actions-Läufe» (noc-actions.html): alle laufenden und wartenden GitHub-Actions-Läufe
/// der Organisation und die Release-Warteschlange des Runner-Wächters. Lädt alle 30 Sekunden neu.
class TkNocActionsAnsicht extends StatefulWidget {
  const TkNocActionsAnsicht({super.key, required this.api, required this.dienste, required this.zurueck});
  final IspApi api;
  final Dienste dienste;
  final VoidCallback zurueck;

  @override
  State<TkNocActionsAnsicht> createState() => _TkNocActionsAnsichtState();
}

class _TkNocActionsAnsichtState extends State<TkNocActionsAnsicht> {
  NocActions? _d;
  Object? _fehler;
  bool _laedt = false;
  final _filter = TextEditingController();
  late final List<Timer> _takte;

  @override
  void initState() {
    super.initState();
    _laden();
    _takte = [
      Timer.periodic(const Duration(seconds: 30), (_) => _laden()),
      // die Laufzeiten zählen zwischen den Abrufen weiter
      Timer.periodic(const Duration(seconds: 10), (_) => setState(() {})),
    ];
  }

  @override
  void dispose() {
    for (final t in _takte) {
      t.cancel();
    }
    _filter.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    if (_laedt) return;
    _laedt = true;
    try {
      final d = await widget.api.tkNocActions();
      if (mounted) {
        setState(() {
          _d = d;
          _fehler = null;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _fehler = e);
    } finally {
      _laedt = false;
    }
  }

  Widget _kachel(String key, String titel, String zahl, String leise, {Color? farbe}) => NocKachel(key: ValueKey(key), titel: titel, kinder: [
        Text(zahl, style: farbe == null ? _gross : _gross.copyWith(color: farbe)),
        Text(leise, style: _klein),
      ]);

  Widget _lauf(NocLauf l, Key key) {
    final farbe = nocFarbe(l.statusLampe);
    final karte = Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: _kachelGrund, border: Border(left: BorderSide(color: farbe, width: 4), top: const BorderSide(color: _rand), right: const BorderSide(color: _rand), bottom: const BorderSide(color: _rand))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${l.kopf}${l.url == null ? '' : ' ↗'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _hell), overflow: TextOverflow.ellipsis)),
          Text(l.dauer, style: _fest.copyWith(fontSize: 12, color: _text)),
        ]),
        Row(children: [
          Expanded(child: Text(l.ref, style: _klein, overflow: TextOverflow.ellipsis)),
          Text(l.status, style: _klein.copyWith(color: farbe)),
        ]),
        Row(children: [
          Expanded(child: Text(l.jobs, style: _klein, overflow: TextOverflow.ellipsis)),
          if (l.arten.isEmpty) const Text('—', style: _klein),
          for (final a in l.arten)
            Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(border: Border.all(color: _rand), borderRadius: BorderRadius.circular(4)),
              child: Text(a.toUpperCase(), style: _fest.copyWith(fontSize: 10, color: _text)),
            ),
        ]),
      ]),
    );
    final mitTitel = Tooltip(message: l.titel, child: karte);
    return l.url == null ? mitTitel : GestureDetector(onTap: () => _oeffnen(context, widget.dienste, l.url), child: mitTitel);
  }

  Widget _releaseListe(String titel, List<NocRelease> eintraege, {Color? farbe}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titel.toUpperCase(), style: _label),
        if (eintraege.isEmpty) const Text('—', style: _klein),
        for (final e in eintraege)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: e.url == null ? null : () => _oeffnen(context, widget.dienste, e.url),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text('${e.text}${e.url == null ? '' : ' ↗'}', style: _klein.copyWith(color: farbe ?? _text), overflow: TextOverflow.ellipsis)),
                Text(e.rechts, style: _klein),
              ]),
            ),
          ),
        const SizedBox(height: 8),
      ]);

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final fehler = _fehler;
    final jetzt = DateTime.now();
    final f = _filter.text.trim().toLowerCase();
    final alleLaufend = d?.laeuft(jetzt) ?? const <NocLauf>[];
    final alleWartend = d?.wartet(jetzt) ?? const <NocLauf>[];
    final laufend = [for (final l in alleLaufend) if (f.isEmpty || l.suche.contains(f)) l];
    final wartend = [for (final l in alleWartend) if (f.isEmpty || l.suche.contains(f)) l];
    final letzte = d?.releaseLetzte;
    return ListView(key: const ValueKey('noc-actions'), padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          TextButton(onPressed: widget.zurueck, style: TextButton.styleFrom(foregroundColor: _cyan), child: const Text('← Lagebild')),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('ROSENWEG LAGEBILD — GITHUB ACTIONS', style: TextStyle(fontSize: 11, letterSpacing: 1.2, color: _cyan)),
            Text('Laufende und wartende Läufe', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: _hell)),
          ]),
        ]),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          KeyedSubtree(key: const ValueKey('noc-actions-led'), child: NocLed(fehler != null ? NocLampe.rot : (d?.lampe ?? NocLampe.grau))),
          KeyedSubtree(key: const ValueKey('noc-actions-stand'), child: Text(d?.stand ?? 'lade…', style: _klein)),
          OutlinedButton(
            onPressed: _laden,
            style: OutlinedButton.styleFrom(foregroundColor: _hell, side: const BorderSide(color: Color(0xFF475569)), visualDensity: VisualDensity.compact),
            child: const Text('Aktualisieren'),
          ),
        ]),
      ]),
      if (fehler != null)
        Container(
          key: const ValueKey('noc-actions-fehler'),
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: const Color(0x66881337), border: Border.all(color: const Color(0xFF9F1239)), borderRadius: BorderRadius.circular(8)),
          child: Text(fehler is KeineBerechtigung ? 'Kein Zugang: nur für Technik und Präsident.' : 'Die Actions-Läufe liessen sich nicht lesen (${tkFehlerText(fehler)}).', style: const TextStyle(color: Color(0xFFFECDD3), fontSize: 13)),
        ),
      const SizedBox(height: 14),
      NocGitter(zellen: [
        (breit: false, kind: _kachel('noc-actions-laufend', 'Laufend', d?.laufend ?? '—', d?.laufendLeise ?? '', farbe: nocFarbe(NocLampe.gruen))),
        (breit: false, kind: _kachel('noc-actions-wartend', 'Wartend', d?.wartend ?? '—', d?.wartendLeise ?? '', farbe: nocFarbe(NocLampe.gelb))),
        (breit: false, kind: _kachel('noc-actions-jobs', 'Jobs laufend', d?.jobs ?? '—', d?.jobsLeise ?? '')),
        (breit: false, kind: _kachel('noc-actions-release', 'Release-Warteschlange', d?.releaseZahl ?? '—', d?.releaseLeise ?? '')),
      ]),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('noc-actions-filter'),
        controller: _filter,
        autocorrect: false,
        style: const TextStyle(color: _hell, fontSize: 14),
        decoration: const InputDecoration(hintText: 'Filter: Repo, Workflow, Branch …', isDense: true, border: OutlineInputBorder(), filled: true, fillColor: _grund),
        onChanged: (_) => setState(() {}),
      ),
      if (d != null && d.warnungen.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(d.warnungen, style: _klein)),
      NocBlockKopf(lampe: NocLampe.gruen, titel: 'Läuft', zusatz: d == null ? '' : '${laufend.length}${f.isEmpty ? '' : ' von ${alleLaufend.length}'}'),
      if (d == null && fehler == null) const Text('lade…', style: _klein),
      if (d != null && laufend.isEmpty) const Text('nichts läuft', style: _klein),
      for (final (i, l) in laufend.indexed) _lauf(l, ValueKey('noc-lauf-$i')),
      NocBlockKopf(lampe: NocLampe.gelb, titel: 'Wartet', zusatz: d == null ? '' : '${wartend.length}${f.isEmpty ? '' : ' von ${alleWartend.length}'}'),
      if (d != null && wartend.isEmpty) const Text('nichts wartet', style: _klein),
      for (final (i, l) in wartend.indexed) _lauf(l, ValueKey('noc-wartet-$i')),
      NocBlockKopf(lampe: d?.releaseLampe ?? NocLampe.grau, titel: 'Release-Warteschlange', zusatz: d?.releaseKopf ?? ''),
      if (d != null && !d.hatRelease) const Text('Der Wächter meldet keine Release-Warteschlange.', style: _klein),
      if (d != null && d.hatRelease)
        NocGitter(zellen: [
          (
            breit: true,
            kind: Container(
              key: const ValueKey('noc-release-laeuft'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _kachelGrund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(10)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _releaseListe('Läuft', d.releaseLaeuft(jetzt), farbe: nocFarbe(NocLampe.gruen)),
                _releaseListe('Wartend (Reihenfolge nach Merge-Zeit)', d.releaseWartend(jetzt)),
              ]),
            ),
          ),
          (
            breit: true,
            kind: Container(
              key: const ValueKey('noc-release-zuletzt'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _kachelGrund, border: Border.all(color: _rand), borderRadius: BorderRadius.circular(10)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _releaseListe('Zuletzt', [?letzte]),
                _releaseListe('Übersprungen', d.releaseUebersprungen, farbe: nocFarbe(NocLampe.rot)),
                if (d.releaseHinweis.isNotEmpty) Text(d.releaseHinweis, style: _klein.copyWith(color: nocFarbe(NocLampe.gelb))),
              ]),
            ),
          ),
        ]),
      const SizedBox(height: 16),
      Text(
        'Quelle: Runner-Wächter auf pve2 (GitHub-App, jede Minute, Folgemessungen alle ~20 s) · Seite aktualisiert alle 30 s${d == null || d.fuss.isEmpty ? '' : ' · ${d.fuss}'}',
        style: _klein,
        textAlign: TextAlign.center,
      ),
    ]);
  }
}
