// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Technik-Reiter «Wartungen» und «Host-Meldungen».
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {String reiter = 'Wartungen', void Function(Attrappe a)? vorher, bool technik = true}) async {
    t.view.physicalSize = const Size(800, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = technik;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(
            sitzung: s,
            dienste: Dienste(
                vpn: SpeicherVpnSpeicher(),
                oeffnen: (u) async => true))));
    await t.pumpAndSettle();
    if (!technik) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text(reiter));
    await t.pumpAndSettle();
    await t.tap(find.text(reiter));
    await t.pumpAndSettle();
    return a;
  }

  Finder inWartung(int id, String text) => find.descendant(of: find.byKey(ValueKey('wartung-$id')), matching: find.text(text));
  Finder inMeldung(int id, String text) => find.descendant(of: find.byKey(ValueKey('hostmeldung-$id')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  /// Wie [tippen], aber ohne auf Stillstand zu warten: hinter der Rueckfrage laeuft die Anzeige «speichert» des Formulars weiter.
  Future<void> tippenBisRueckfrage(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) =>
      a.anfragen.where((x) => x.methode != 'GET' && (x.pfad.startsWith('/api/isp/maintenance') || x.pfad.startsWith('/api/pve-messages')));

  testWidgets('Wartungen: Liste mit Status, Bereich, Kanaelen und dem Vermerk, was schon gesendet ist', (t) async {
    final a = await zeigen(t);
    expect(schreibend(a), isEmpty);
    expect(inWartung(11, 'Glasfaser-Störung Haus 9'), findsOneWidget);
    expect(inWartung(11, 'active'), findsOneWidget);
    expect(inWartung(11, 'critical'), findsOneWidget);
    expect(inWartung(11, 'Der Anbieter sucht den Fehler.'), findsOneWidget);
    expect(inWartung(11, 'Kanäle: E-Mail + WhatsApp · gesendet: Start ✓'), findsOneWidget);
    expect(inWartung(12, 'planned'), findsOneWidget);
    expect(inWartung(12, 'Kanäle: E-Mail · gesendet: noch nichts'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('wartung-12')), matching: find.textContaining('Häuser: RW13 · VLANs: 139')), findsOneWidget);
    expect(inWartung(13, 'UniFi-Auto'), findsOneWidget);
    expect(inWartung(13, 'Kanäle: — · gesendet: vorab ✓, Start ✓, Ende ✓'), findsOneWidget);
    expect(inWartung(12, 'UniFi-Auto'), findsNothing);
    for (final knopf in ['Bearbeiten', 'Vorab senden', 'Start senden', 'Ende senden', 'Löschen']) {
      expect(inWartung(12, knopf), findsOneWidget);
    }
  });

  testWidgets('Wartung anlegen: Pruefung, Rueckfrage mit Bereich und Kanaelen, gesendete Felder wie im Web', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Wartung anlegen'));
    await tippen(t, find.text('Speichern'));
    expect(find.text('Titel ist Pflicht'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('mt-title')), ' Router-Neustart ');
    await t.enterText(find.byKey(const ValueKey('mt-start')), 'morgen früh');
    await tippen(t, find.text('Speichern'));
    expect(find.text('Start und Ende als TT.MM.JJJJ HH:MM angeben (oder leer lassen).'), findsOneWidget);
    expect(schreibend(a), isEmpty);

    await t.enterText(find.byKey(const ValueKey('mt-start')), '28.12.2026 06:00');
    await t.enterText(find.byKey(const ValueKey('mt-end')), '28.12.2026 06:30');
    await t.enterText(find.byKey(const ValueKey('mt-lead')), '30');
    await tippen(t, find.byKey(const ValueKey('mt-haus-9')));
    await tippen(t, find.byKey(const ValueKey('mt-haus-4')));
    await tippen(t, find.byKey(const ValueKey('mt-wa')));
    await tippenBisRueckfrage(t, find.text('Speichern'));
    // vor dem Speichern steht da, wer was bekommt
    expect(find.text('Wartung speichern?'), findsOneWidget);
    expect(find.textContaining('Bereich: Häuser: RW4, RW9'), findsOneWidget);
    expect(find.textContaining('Kanäle: E-Mail an alle Bewohner und WhatsApp an Personen mit aktivem Anschluss'), findsOneWidget);
    expect(find.textContaining('Vorab 30 Minuten vor dem Start'), findsOneWidget);
    await t.tap(find.text('Abbrechen').last);
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    expect(find.text('Nicht gespeichert.'), findsOneWidget);

    await tippenBisRueckfrage(t, find.text('Speichern'));
    await t.tap(find.text('Speichern').last);
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.pfad, '/api/isp/maintenance');
    expect(schreibend(a).single.koerper, {
      'title': 'Router-Neustart',
      'description': null,
      'severity': 'info',
      'status': 'planned',
      'start_at': DateTime(2026, 12, 28, 6).toUtc().toIso8601String(),
      'end_at': DateTime(2026, 12, 28, 6, 30).toUtc().toIso8601String(),
      'notify_lead_time_minutes': 30,
      'notify_email': true,
      'notify_whatsapp': true,
      'scope': {
        'houses': [4, 9]
      },
    });
    expect(find.text('Wartung anlegen'), findsOneWidget);
    expect(inWartung(20, 'Router-Neustart'), findsOneWidget);
    expect(inWartung(20, 'Kanäle: E-Mail + WhatsApp · gesendet: noch nichts'), findsOneWidget);
  });

  testWidgets('Spontan-Stoerung ist vorbelegt; ohne Kanal gibt es keine Rueckfrage', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Spontan-Störung'));
    expect(find.text('Wartung anlegen'), findsNWidgets(2));
    expect(t.widget<TextField>(find.byKey(const ValueKey('mt-title'))).controller!.text, 'Spontan-Störung');
    expect(t.widget<TextField>(find.byKey(const ValueKey('mt-lead'))).controller!.text, '0');
    expect(t.widget<TextField>(find.byKey(const ValueKey('mt-start'))).controller!.text, isNotEmpty);
    await tippen(t, find.byKey(const ValueKey('mt-em')));
    await tippen(t, find.byKey(const ValueKey('mt-all')));
    await tippen(t, find.text('Speichern'));
    expect(find.text('Wartung speichern?'), findsNothing);
    final k = schreibend(a).single.koerper as Map;
    expect(k['title'], 'Spontan-Störung');
    expect(k['severity'], 'critical');
    expect(k['notify_lead_time_minutes'], 0);
    expect(k['notify_email'], false);
    expect(k['notify_whatsapp'], false);
    expect(k['scope'], {'all': true});
    expect(k['start_at'], isNotNull);
    expect(k['end_at'], isNull);
    expect(inWartung(20, 'critical'), findsOneWidget);
  });

  testWidgets('Bearbeiten: Wechsel auf «active» sagt vorher, dass die Start-Meldung sofort hinausgeht', (t) async {
    final a = await zeigen(t);
    await tippen(t, inWartung(12, 'Bearbeiten'));
    expect(find.text('Wartung bearbeiten'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('mt-title'))).controller!.text, 'Switch-Tausch RW13');
    expect(t.widget<TextField>(find.byKey(const ValueKey('mt-lead'))).controller!.text, '60');
    await tippen(t, find.byKey(const ValueKey('mt-status')));
    await t.tap(find.text('läuft (active)').last);
    await t.pumpAndSettle();
    await tippenBisRueckfrage(t, find.text('Speichern'));
    expect(find.text('Wartung speichern?'), findsOneWidget);
    expect(find.textContaining('Bereich: Häuser: RW13'), findsOneWidget);
    expect(find.textContaining('Mit dem Status «active» geht die Start-Meldung sofort hinaus.'), findsOneWidget);
    await t.tap(find.text('Speichern').last);
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'PUT');
    expect(schreibend(a).single.pfad, '/api/isp/maintenance/12');
    final k = schreibend(a).single.koerper as Map;
    expect(k['status'], 'active');
    expect(k['title'], 'Switch-Tausch RW13');
    expect(k['scope'], {
      'houses': [13]
    });
    expect(inWartung(12, 'active'), findsOneWidget);
    expect(inWartung(12, 'Kanäle: E-Mail · gesendet: Start ✓'), findsOneWidget);
  });

  testWidgets('Meldung von Hand senden und Wartung loeschen: je mit Rueckfrage, die sagt, was passiert', (t) async {
    final a = await zeigen(t);
    await tippen(t, inWartung(12, 'Vorab senden'));
    expect(find.text('Meldung «Vorab» jetzt senden?'), findsOneWidget);
    expect(find.text('Geht sofort hinaus über: E-Mail.'), findsOneWidget);
    expect(find.text('Zurückholen lässt sich eine verschickte Meldung nicht.'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await tippen(t, inWartung(12, 'Vorab senden'));
    await t.tap(find.widgetWithText(FilledButton, 'Senden'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.pfad, '/api/isp/maintenance/12/notify?kind=pre');
    expect(find.text('Gesendet – E-Mail: 12, WhatsApp: 0'), findsOneWidget);
    expect(inWartung(12, 'Kanäle: E-Mail · gesendet: vorab ✓'), findsOneWidget);

    await tippen(t, inWartung(13, 'Ende senden'));
    expect(find.textContaining('Für diese Wartung ist kein Kanal gewählt'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Senden'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/maintenance/13/notify?kind=end');

    await tippen(t, inWartung(11, 'Löschen'));
    expect(find.text('Wartung löschen?'), findsOneWidget);
    expect(find.textContaining('eine Absage wird nicht gesendet'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/maintenance/11');
    expect(find.byKey(const ValueKey('wartung-11')), findsNothing);
    expect(find.byKey(const ValueKey('wartung-12')), findsOneWidget);
  });

  testWidgets('Host-Meldungen: Liste, Details aufklappen, einzeln und alle gelesen, loeschen mit Rueckfrage', (t) async {
    final a = await zeigen(t, reiter: 'Host-Meldungen');
    expect(schreibend(a), isEmpty);
    expect(find.textContaining('3 gesamt, 2 ungelesen'), findsOneWidget);
    expect(inMeldung(31, 'ZFS pool degraded'), findsOneWidget);
    expect(inMeldung(31, 'error'), findsOneWidget);
    expect(inMeldung(31, 'neu'), findsOneWidget);
    expect(inMeldung(32, 'neu'), findsNothing);
    expect(inMeldung(32, 'Gelesen'), findsNothing);
    // ohne Text gibt es nichts aufzuklappen
    expect(inMeldung(33, 'Details'), findsNothing);
    expect(find.textContaining('state: DEGRADED'), findsNothing);
    await tippen(t, inMeldung(31, 'Details'));
    expect(find.textContaining('state: DEGRADED'), findsOneWidget);
    await tippen(t, inMeldung(31, 'Details zu'));
    expect(find.textContaining('state: DEGRADED'), findsNothing);

    await tippen(t, inMeldung(31, 'Gelesen'));
    expect(schreibend(a).single.pfad, '/api/pve-messages/read');
    expect(schreibend(a).single.koerper, {
      'ids': [31]
    });
    expect(inMeldung(31, 'neu'), findsNothing);
    expect(find.textContaining('3 gesamt, 1 ungelesen'), findsOneWidget);

    await tippen(t, find.text('Alle gelesen'));
    expect(schreibend(a).last.pfad, '/api/pve-messages/read');
    expect(schreibend(a).last.koerper, anyOf(isNull, isEmpty));
    expect(find.textContaining('3 gesamt, 0 ungelesen'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Alle gelesen')).onPressed, isNull);

    await tippen(t, inMeldung(32, 'Löschen'));
    expect(find.text('Meldung löschen?'), findsOneWidget);
    expect(find.textContaining('pve1 · cron: apt-daily'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a).length, 2);
    await tippen(t, inMeldung(32, 'Löschen'));
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/pve-messages/32');
    expect(find.byKey(const ValueKey('hostmeldung-32')), findsNothing);
    expect(find.textContaining('2 gesamt, 0 ungelesen'), findsOneWidget);
  });

  testWidgets('Rolle entzogen: Wartungen ohne Schreibrecht und 403 der Host-Meldungen als ruhiger Hinweis', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.meldungenVerboten = true);
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('wartung-11')), findsNothing);
    expect(find.text('Wartung anlegen'), findsNothing);
    a.tk.meldungenVerboten = false;
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('wartung-11')), findsOneWidget);

    a.tk.meldungenVerboten = true;
    await t.ensureVisible(find.text('Host-Meldungen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Host-Meldungen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('hostmeldung-31')), findsNothing);
    expect(find.text('Alle gelesen'), findsNothing);
    a.tk.meldungenVerboten = false;
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('hostmeldung-31')), findsOneWidget);
  });

  testWidgets('Der Server lehnt das Speichern ab: der Dialog bleibt offen und zeigt den Grund', (t) async {
    final a = await zeigen(t);
    await tippen(t, inWartung(13, 'Bearbeiten'));
    a.erzwungen['PUT /api/isp/maintenance/13'] = (status: 400, json: {'error': 'Ende liegt vor dem Start'});
    await tippen(t, find.text('Speichern'));
    expect(find.text('Wartung bearbeiten'), findsOneWidget);
    expect(find.textContaining('Ende liegt vor dem Start'), findsOneWidget);
    expect(inWartung(13, 'completed'), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage der Host-Meldungen', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Wartungen'), findsNothing);
    expect(find.text('Host-Meldungen'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad.startsWith('/api/pve-messages') || x.pfad == '/api/isp/maintenance'), isEmpty);
  });
}
