// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../attrappe.dart' show vorfuehrPerson;
import '../daten.dart';
import '../dienste.dart';
import 'mail.dart';
import 'netz.dart';
import 'technik.dart';
import 'uebersicht.dart';
import 'vorfuehr_person.dart';
import 'vpn.dart';
import 'wlan.dart';

/// Die App nach der Anmeldung. Das Geruest aus rosenweg_basis legt die Bereiche auf dem
/// Handy unten und am Desktop (ab 840 px, Stationen, Laptops) links ab.
///
/// Bewohner sehen nur Eigenes. Technik und Praesident (wie `ispIsAdmin` des Servers) bekommen
/// zusaetzlich den Bereich «Technik» – am eigenen Geraet und auf geteilten Telefonen gleich. Ob
/// jemand darf, entscheidet allein der Server; die App blendet den Bereich nur ein oder aus.
class Haupt extends StatefulWidget {
  const Haupt({super.key, required this.sitzung, this.dienste, this.hintergrund, this.textLaden, this.personenWahl = false, this.bisherigeAnsicht});
  final RosenwegSitzung sitzung;

  /// Vorfuehrung (Web-Version): Band ueber der Uebersicht, mit dem man die Person wechselt
  /// (Bewohnerin, Technik, Praesident, ohne Wohnung). Nur mit der Attrappe sinnvoll.
  final bool personenWahl;

  /// Web-Version im Parallelbetrieb: Verweis «Zur bisherigen Ansicht» unter der Uebersicht; null = keiner.
  final VoidCallback? bisherigeAnsicht;

  /// Fuer Tests: Antworten, die kein JSON sind (WireGuard-Konfiguration). Sonst der Datei-Abruf der Sitzung.
  final Future<String> Function(String pfad)? textLaden;
  final Dienste? dienste;

  /// Abfrage im Hintergrund beim System anmelden (main.dart); null = nicht
  /// (Attrappe, Tests).
  final Future<void> Function()? hintergrund;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> with WidgetsBindingObserver {
  late final Dienste _dienste = widget.dienste ?? Dienste();
  late final IspApi _api = IspApi(
    widget.sitzung.api,
    textLaden: widget.textLaden ?? (pfad) async => utf8.decode((await widget.sitzung.dateien.herunterladen(pfad)).bytes),
    gruppen: () => widget.sitzung.rechte.stand?.gruppen ?? const [],
  );

  void Function()? _abmeldenAbmelden;

  /// Neuer Versuch, wenn die Rechte nicht geladen werden konnten.
  Timer? _rechteNochmals;
  int _rechteFehler = 0;

  /// Abstände der neuen Versuche; der letzte gilt für alle weiteren.
  static const _rechteAbstaende = [Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 60)];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Rechte der Person (Bereich «Technik», Auswahl «Gehört: der Gruppe …»); nach einem Personenwechsel
    // laedt die Basis selbst neu. Erst nach dem Aufbau: das Laden meldet sich sofort bei allen, die auf
    // die Rechte hoeren.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_rechteLaden());
    });
    if (widget.hintergrund == null) return;
    _abmeldenAbmelden = widget.sitzung.vorAbmelden(() => HintergrundAbfrage.abmelden(widget.sitzung.app));
    WidgetsBinding.instance.addPostFrameCallback((_) => _benachrichtigungen());
  }

  /// Benachrichtigungen einrichten ("Läuft jetzt: …", "Geplant: …"), Abfrage
  /// im Hintergrund anmelden, beim ersten Mal um Erlaubnis fragen.
  Future<void> _benachrichtigungen() async {
    try {
      await Benachrichtigung.einrichten(widget.sitzung.app);
      await widget.hintergrund?.call();
      final sp = await AppSpeicher.app();
      if (await sp.lesen('erlaubnis-gefragt') != true) {
        await sp.schreiben('erlaubnis-gefragt', true);
        await Benachrichtigung.erlaubnisFragen();
      }
    } catch (e) {
      Protokoll.schreiben('Benachrichtigungen', e);
    }
  }

  /// Laedt die Rechte. Geht es nicht, gibt es einen Hinweis (einmal je Störung) und die App versucht es
  /// von selbst wieder – sonst bliebe der Bereich «Technik» bis zum nächsten Start still verborgen.
  Future<void> _rechteLaden({bool neu = false}) async {
    _rechteNochmals?.cancel();
    final rechte = widget.sitzung.rechte;
    try {
      await rechte.laden(neu: neu);
      _rechteFehler = 0;
    } on Object catch (e) {
      if (!mounted) return;
      // Beim Auffrischen bleibt der letzte Stand gültig: kein Hinweis, nur ein neuer Versuch
      if (rechte.stand == null && _rechteFehler == 0) {
        zeigeMeldung(context, 'Deine Berechtigungen liessen sich nicht laden (${fehlerText(e)}). Die App versucht es weiter.', fehler: true);
      }
      final abstand = _rechteAbstaende[_rechteFehler < _rechteAbstaende.length ? _rechteFehler : _rechteAbstaende.length - 1];
      _rechteFehler++;
      _rechteNochmals = Timer(abstand, () {
        if (mounted) unawaited(_rechteLaden(neu: neu));
      });
    }
  }

  /// Zurück in der App: Rechte auffrischen – wer inzwischen in die Technik aufgenommen wurde (oder dessen
  /// Anmeldung jetzt mehr darf), sieht den Bereich ohne Neustart.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) unawaited(_rechteLaden(neu: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rechteNochmals?.cancel();
    _abmeldenAbmelden?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sitzung = widget.sitzung;
    // Die Rechte kommen nach dem Start und nach jedem Personenwechsel neu: der Bereich «Technik»
    // erscheint und verschwindet damit, samt seinem Inhalt.
    if (!widget.personenWahl) {
      return ListenableBuilder(listenable: sitzung.rechte, builder: (context, _) => _geruest(context, technik: sitzung.rechte.stand?.verwalter == true));
    }
    // Vorfuehrung: nach einem Wechsel der Person alle Seiten neu aufbauen (sie halten geladene Daten).
    return ListenableBuilder(
      listenable: Listenable.merge([sitzung.rechte, vorfuehrPerson]),
      builder: (context, _) => KeyedSubtree(key: ValueKey(vorfuehrPerson.value), child: _geruest(context, technik: sitzung.rechte.stand?.verwalter == true)),
    );
  }

  Widget _uebersicht() {
    final seite = UebersichtSeite(
      api: _api,
      dienste: _dienste,
      meldungen: widget.hintergrund != null && !widget.sitzung.geteiltesTelefon,
      name: _name,
      bisherigeAnsicht: widget.bisherigeAnsicht,
    );
    if (!widget.personenWahl) return seite;
    return Column(children: [
      VorfuehrPersonBand(gewechselt: (_) => unawaited(_rechteLaden(neu: true))),
      Expanded(child: seite),
    ]);
  }

  /// Name der Person für die Begrüssung. Auf dem geteilten Telefon kennt die Anmeldung keinen
  /// Namen – dann der Name, den der Server zur Person meldet (/api/auth/me).
  String? get _name {
    final n = widget.sitzung.name?.trim() ?? '';
    return n.isNotEmpty ? n : widget.sitzung.rechte.stand?.name;
  }

  Widget _geruest(BuildContext context, {required bool technik}) {
    final sitzung = widget.sitzung;
    return RosenwegGeruest(
      titel: Text(sitzung.app.name),
      logo: Padding(
        padding: const EdgeInsets.all(10),
        child: Image.asset('assets/logo/rosenweg-internet-klein.png', semanticLabel: 'Logo'),
      ),
      sitzung: sitzung,
      // Die Technik nutzt die ganze Breite (Seitenleiste + Listen, Welle D1); die Seiten der Bewohner
      // bleiben bei der lesbaren Breite – darum begrenzt hier jede Seite selbst.
      maxBreite: null,
      einstellungen: (_) => const [IspEinstellungen()],
      ziele: [
        GeruestZiel(
          titel: 'Übersicht',
          symbol: Icons.home_outlined,
          gewaehltSymbol: Icons.home,
          seite: (_) => RosenwegInhalt(child: _uebersicht()),
        ),
        GeruestZiel(
          titel: 'WLAN',
          symbol: Icons.wifi_outlined,
          gewaehltSymbol: Icons.wifi,
          seite: (_) => RosenwegInhalt(child: WlanSeite(api: _api, dienste: _dienste)),
        ),
        GeruestZiel(
          titel: 'Netz',
          symbol: Icons.lan_outlined,
          gewaehltSymbol: Icons.lan,
          seite: (_) => RosenwegInhalt(child: NetzSeite(api: _api, dienste: _dienste)),
        ),
        ...[
          GeruestZiel(
            titel: 'VPN',
            symbol: Icons.vpn_key_outlined,
            gewaehltSymbol: Icons.vpn_key,
            seite: (_) => RosenwegInhalt(child: VpnSeite(api: _api, dienste: _dienste)),
          ),
          GeruestZiel(
            titel: 'Mail',
            symbol: Icons.mail_outline,
            gewaehltSymbol: Icons.mail,
            seite: (_) => RosenwegInhalt(child: MailSeite(api: _api, dienste: _dienste, name: _name)),
          ),
        ],
        if (technik)
          GeruestZiel(
            titel: 'Technik',
            symbol: Icons.build_outlined,
            gewaehltSymbol: Icons.build,
            seite: (_) => TechnikSeite(api: _api, dienste: _dienste),
          ),
      ],
    );
  }
}

/// Eigene Einstellungen der App. Bisher nur in der Play-Fassung auf Android: ob die App eine
/// eigene Verbindung für Meldungen aufbauen darf, wenn Google ausfällt (Entscheid Stefan
/// 23.12.2026; einmal nach der Anmeldung gefragt, hier jederzeit änderbar). Überall sonst
/// (APK-Fassung, iOS, Desktop) gibt es nichts zu wählen und der Abschnitt bleibt weg.
class IspEinstellungen extends StatelessWidget {
  const IspEinstellungen({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<PushEinwilligung?>(
        valueListenable: RosenwegPush.einwilligung,
        builder: (context, e, _) => e == null
            ? const SizedBox.shrink()
            : const Abschnitt(titel: 'Meldungen', symbol: Icons.notifications_outlined, kind: PushEinwilligungSchalter()),
      );
}
