// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import 'uebersicht.dart';
import 'vorfuehr_person.dart';

/// Liest die oeffentlichen Routen der Haupt-API ohne Anmeldung (nur GET, kein Token, kein Cookie
/// noetig). Die API der Sitzung taugt dafuer nicht: ohne Token fragt sie gar nicht erst.
class OffenerTransport implements Transport {
  OffenerTransport({required this.basis, http.Client? client}) : _client = client ?? http.Client();
  final String basis;
  final http.Client _client;

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    if (methode != 'GET') throw StateError('Ohne Anmeldung wird nur gelesen.');
    final a = await _client.get(Uri.parse('$basis$pfad'), headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 20));
    Object? json;
    try {
      json = a.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(a.bodyBytes, allowMalformed: true));
    } on FormatException {
      json = null;
    }
    return (status: a.statusCode, json: json);
  }
}

/// Web-Version ohne Anmeldung (wie die alte Startseite isp.html): Lage der Dienste und bekannte
/// Wartungen, «Anmelden» (Anmeldung der Website) und die Vorfuehrung mit erfundenen Daten.
/// Alles Eigene (Anschluss, WLAN, VPN, Mail) kommt erst nach der Anmeldung.
class OeffentlichSeite extends StatefulWidget {
  const OeffentlichSeite({super.key, required this.sitzung, required this.api, this.vorfuehrung, this.inhalt, this.bisherigeAnsicht});
  final RosenwegSitzung sitzung;

  /// API ohne Anmeldung ([OffenerTransport]); in Tests eine Attrappe.
  final RosenwegApi api;

  /// «Vorführung ansehen» samt Wahl der Person; null = kein Knopf.
  final RosenwegVorfuehrung? vorfuehrung;
  final Widget Function(RosenwegSitzung sitzung)? inhalt;

  /// Parallelbetrieb: zurueck zu den bisherigen Seiten; null = kein Verweis.
  final VoidCallback? bisherigeAnsicht;

  @override
  State<OeffentlichSeite> createState() => _OeffentlichSeiteState();
}

class _OeffentlichSeiteState extends State<OeffentlichSeite> {
  late final IspApi _api = IspApi(widget.api);
  Lage? _lage;
  Object? _fehler;
  Timer? _takt;

  @override
  void initState() {
    super.initState();
    unawaited(_laden());
    // wie das Banner der alten Seite: jede Minute neu, solange die Seite offen ist
    _takt = Timer.periodic(const Duration(seconds: 60), (_) => unawaited(_laden(still: true)));
  }

  @override
  void dispose() {
    _takt?.cancel();
    super.dispose();
  }

  Future<void> _laden({bool still = false}) async {
    if (!still) setState(() => _fehler = null);
    try {
      final l = await _api.lageOeffentlich();
      if (mounted) {
        setState(() {
          _lage = l;
          _fehler = null;
        });
      }
    } on Object catch (e) {
      // still: die gezeigte Lage bleibt stehen, naechste Minute wieder
      if (mounted && !(still && _lage != null)) setState(() => _fehler = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lage = _lage;
    final v = widget.vorfuehrung, inhalt = widget.inhalt;
    return Scaffold(
      body: SafeArea(
        child: RosenwegInhalt(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const SizedBox(height: 8),
            Row(children: [
              FarbLogo(sitzung: widget.sitzung, groesse: 56),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.sitzung.app.name, style: t.headlineSmall),
                  Text(widget.sitzung.app.beschreibung, style: t.bodyMedium),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            if (_fehler != null && lage == null)
              Abschnitt(
                titel: 'Lage im Rosenweg',
                symbol: Icons.cloud_off_outlined,
                kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Die Lage liess sich nicht laden (${fehlerText(_fehler!)}).'),
                  TextButton.icon(onPressed: _laden, icon: const Icon(Icons.refresh), label: const Text('Nochmals')),
                ]),
              )
            else if (lage == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else ...[
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: DiensteLampen(lage: lage)),
              const SizedBox(height: 8),
              LageKarte(lage: lage, oeffentlich: true),
            ],
            const SizedBox(height: 8),
            Abschnitt(
              titel: 'Mein Anschluss, WLAN, VPN und Mail',
              symbol: Icons.login,
              erklaerung: 'Mit deinem Rosenweg-Konto. Wer auf der Rosenweg-Website angemeldet ist, ist es auch hier.',
              kind: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const Key('oeffentlich-anmelden'),
                  onPressed: () => unawaited(widget.sitzung.anmeldungZeigen()),
                  icon: const Icon(Icons.login),
                  label: const Text('Anmelden'),
                ),
              ),
            ),
            if (v != null && inhalt != null) ...[
              const SizedBox(height: 8),
              Abschnitt(
                titel: 'Vorführung',
                symbol: Icons.play_circle_outline,
                erklaerung: v.hinweis,
                kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Ansehen als:', style: t.labelLarge),
                  const SizedBox(height: 4),
                  const VorfuehrPersonWahl(),
                  const SizedBox(height: 8),
                  VorfuehrungKnopf(app: widget.sitzung.app, vorfuehrung: v, inhalt: inhalt),
                ]),
              ),
            ],
            if (widget.bisherigeAnsicht != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('oeffentlich-bisher'),
                  onPressed: widget.bisherigeAnsicht,
                  icon: const Icon(Icons.undo),
                  label: const Text('Zur bisherigen Ansicht'),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
