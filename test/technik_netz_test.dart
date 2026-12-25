// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten_technik_netz.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Technik-Reiter «Verbindungsnachweis», «DMARC» und «Netzwerk» (der Server verlangt Admin-Rechte).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  final geoeffnet = <Uri>[];
  late Dienste dienste;

  Future<Attrappe> zeigen(WidgetTester t, {String? reiter = 'Verbindungsnachweis', void Function(Attrappe a)? vorher, bool technik = true, bool praesident = false}) async {
    t.view.physicalSize = const Size(800, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    geoeffnet.clear();
    final a = Attrappe()
      ..technik = technik
      ..praesident = praesident;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    dienste = Dienste(
        vpn: SpeicherVpnSpeicher(),
        oeffnen: (u) async {
          geoeffnet.add(u);
          return true;
        });
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: dienste)));
    await t.pumpAndSettle();
    if (!technik && !praesident) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    if (reiter == null) return a;
    await t.ensureVisible(find.text(reiter));
    await t.pumpAndSettle();
    await t.tap(find.text(reiter));
    await t.pumpAndSettle();
    return a;
  }

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> zeitraum(WidgetTester t, String von, String bis) async {
    await t.enterText(find.byKey(const ValueKey('vb-von')), von);
    await t.enterText(find.byKey(const ValueKey('vb-bis')), bis);
    await tippen(t, find.text('Suchen'));
  }

  Finder inZeile(int i, String text) => find.descendant(of: find.byKey(ValueKey('vb-$i')), matching: find.text(text));
  Finder inKachel(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
  List<Map<String, String>> suchen(Attrappe a) => [
        for (final x in a.anfragen)
          if (x.pfad.startsWith('/api/connections?')) Uri.parse(x.pfad).queryParameters
      ];
  Iterable<Object> netzAnfragen(Attrappe a) => a.anfragen.where((x) => x.pfad.startsWith('/api/connections') || x.pfad.startsWith('/api/dmarc'));

  test('Filter des Verbindungsnachweises: ganze Tage, hoechstens 5000 Zeilen, Dateiname wie im Web', () {
    final f = TkVerbindungFilter(von: DateTime(2026, 12, 1), bis: DateTime(2026, 12, 7), mac: ' aa:bb ', netz: 'RW9-Clients');
    expect(Uri(query: f.abfrage).queryParameters, {'from': '2026-12-01T00:00:00', 'to': '2026-12-07T23:59:59', 'mac': 'aa:bb', 'network': 'RW9-Clients', 'limit': '5000'});
    expect(f.dateiname, 'verbindungen_2026-12-01_2026-12-07');
    expect(Uri(query: const TkVerbindungFilter().abfrage).queryParameters, {'limit': '5000'});
  });

  testWidgets('Verbindungsnachweis: sucht beim Oeffnen die letzten sieben Tage, der Bildschirm ist geschuetzt', (t) async {
    final a = await zeigen(t);
    final s = suchen(a);
    expect(s, hasLength(1));
    expect(s.single['from'], matches(RegExp(r'^\d{4}-\d\d-\d\dT00:00:00$')));
    expect(s.single['to'], matches(RegExp(r'^\d{4}-\d\d-\d\dT23:59:59$')));
    expect(s.single['limit'], '5000');
    final von = DateTime.parse(s.single['from']!), bis = DateTime.parse(s.single['to']!);
    expect(bis.difference(von).inDays, 7);
    expect(a.anfragen.where((x) => x.pfad == '/api/connections/stats'), hasLength(1));
    expect(find.byKey(const ValueKey('vb-anzahl')), findsOneWidget);
    expect(dienste.schutz.offen, 1);
    expect(a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/connections')), isEmpty);
  });

  testWidgets('Verbindungsnachweis: Zeilen mit Event, Netz, Access Point oder Kabel; Export nur mit Treffern', (t) async {
    await zeigen(t);
    await zeitraum(t, '01.12.2026', '31.12.2026');
    expect(find.text('4 Einträge'), findsOneWidget);
    expect(inZeile(0, 'connect'), findsOneWidget);
    expect(inZeile(0, 'RW9-Clients'), findsOneWidget);
    expect(inZeile(0, 'AP-RW9-EG'), findsOneWidget);
    expect(inZeile(0, 'aa:bb:cc:00:00:01'), findsOneWidget);
    expect(inZeile(0, '10.9.1.23'), findsOneWidget);
    expect(inZeile(0, 'laptop-muster'), findsOneWidget);
    expect(inZeile(1, 'disconnect'), findsOneWidget);
    expect(inZeile(2, 'dhcp'), findsOneWidget);
    expect(inZeile(2, 'Kabel'), findsOneWidget);
    expect(inZeile(3, 'snapshot'), findsOneWidget);
    expect(inZeile(3, 'Kabel'), findsNothing);
    expect(find.byTooltip('Exportieren'), findsOneWidget);

    await zeitraum(t, '01.01.2026', '02.01.2026');
    expect(find.text('0 Einträge'), findsOneWidget);
    expect(find.text('Keine Einträge gefunden.'), findsOneWidget);
    expect(find.byTooltip('Exportieren'), findsNothing);
  });

  testWidgets('Verbindungsnachweis: Filter nach MAC und Netz gehen an den Server', (t) async {
    final a = await zeigen(t);
    await t.enterText(find.byKey(const ValueKey('vb-mac')), '00:00:02');
    await zeitraum(t, '01.12.2026', '31.12.2026');
    expect(suchen(a).last, {'from': '2026-12-01T00:00:00', 'to': '2026-12-31T23:59:59', 'mac': '00:00:02', 'limit': '5000'});
    expect(find.text('1 Einträge'), findsOneWidget);
    expect(inZeile(0, 'aa:bb:cc:00:00:02'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('vb-mac')), '');
    await tippen(t, find.byType(DropdownButtonFormField<String>));
    await t.tap(find.text('RW9-Clients (1)').last);
    await t.pumpAndSettle();
    await tippen(t, find.text('Suchen'));
    expect(suchen(a).last['network'], 'RW9-Clients');
    expect(suchen(a).last.containsKey('mac'), isFalse);
    expect(find.text('2 Einträge'), findsOneWidget);
  });

  testWidgets('Verbindungsnachweis: unlesbares Datum wird gemeldet und nicht gesucht', (t) async {
    final a = await zeigen(t);
    final vorher = suchen(a).length;
    await zeitraum(t, 'gestern', '31.12.2026');
    expect(find.text('Von und Bis als TT.MM.JJJJ angeben (oder leer lassen).'), findsOneWidget);
    expect(suchen(a), hasLength(vorher));
  });

  testWidgets('Verbindungsnachweis: nach dem Wechsel des Reiters steht nichts mehr da, der Schutz ist aus', (t) async {
    await zeigen(t);
    await zeitraum(t, '01.12.2026', '31.12.2026');
    expect(find.text('aa:bb:cc:00:00:02'), findsOneWidget);
    await tippen(t, find.text('Mail-Berichte (DMARC)'));
    expect(find.text('aa:bb:cc:00:00:02'), findsNothing);
    expect(find.byKey(const ValueKey('vb-0')), findsNothing);
    expect(dienste.schutz.offen, 0);
  });

  testWidgets('Verbindungsnachweis ohne Admin-Rechte: 403 als ruhiger Hinweis, «Nochmals versuchen» laedt', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.netzOhneAdmin = true);
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich braucht Admin-Rechte.'), findsOneWidget);
    expect(find.byKey(const ValueKey('vb-anzahl')), findsNothing);
    expect(find.byTooltip('Exportieren'), findsNothing);
    a.tk.netzOhneAdmin = false;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(find.textContaining('Dieser Bereich braucht Admin-Rechte'), findsNothing);
    expect(find.byKey(const ValueKey('vb-anzahl')), findsOneWidget);
  });

  testWidgets('DMARC: Kacheln, DNS-Konfiguration und die Berichte mit Ergebnis und Details', (t) async {
    final a = await zeigen(t, reiter: 'Mail-Berichte (DMARC)');
    expect(a.anfragen.where((x) => x.pfad == '/api/dmarc/reports'), hasLength(1));
    expect(inKachel('dmarc-geprueft', '15'), findsOneWidget);
    expect(inKachel('dmarc-bestanden', '12'), findsOneWidget);
    expect(inKachel('dmarc-fehl', '3'), findsOneWidget);
    expect(inKachel('dmarc-berichte', '2'), findsOneWidget);
    expect(find.text('DNS-Einstellungen'), findsOneWidget);
    expect(find.text('v=spf1 include:_spf.mx.cloudflare.net include:spf.smtp2go.com ~all'), findsOneWidget);
    expect(find.text('p=quarantine; adkim=s; aspf=s'), findsOneWidget);
    expect(find.text('Cloudflare + SMTP2GO'), findsOneWidget);

    Finder inBericht(int i, String text) => find.descendant(of: find.byKey(ValueKey('dmarc-$i')), matching: find.text(text));
    expect(inBericht(0, 'google.com'), findsOneWidget);
    expect(inBericht(0, 'Alles OK'), findsOneWidget);
    expect(inBericht(0, 'Policy: p=quarantine · DKIM=s · SPF=s'), findsOneWidget);
    expect(inBericht(0, '203.0.113.10'), findsOneWidget);
    expect(inBericht(0, 'Anzahl 12'), findsOneWidget);
    expect(inBericht(0, 'DKIM pass'), findsOneWidget);
    expect(inBericht(0, 'SPF pass'), findsOneWidget);
    expect(inBericht(0, 'Behandlung (Disposition): none'), findsOneWidget);
    expect(inBericht(0, 'DKIM: rosenweg4303.ch (s1) → pass'), findsOneWidget);
    expect(inBericht(0, 'SPF: rosenweg4303.ch → pass'), findsOneWidget);
    expect(inBericht(1, 'Beispiel Mail AG'), findsOneWidget);
    expect(inBericht(1, 'Probleme'), findsOneWidget);
    expect(inBericht(1, 'DKIM fail'), findsOneWidget);
    expect(inBericht(1, 'Behandlung (Disposition): quarantine'), findsOneWidget);
    expect(inBericht(1, 'SPF: fremd.example → fail'), findsOneWidget);
    expect(find.textContaining('Domain: rosenweg4303.ch'), findsNWidgets(2));
  });

  testWidgets('DMARC: keine Berichte; ohne Admin-Rechte 403 als ruhiger Hinweis', (t) async {
    final a = await zeigen(t, reiter: 'Mail-Berichte (DMARC)', vorher: (a) {
      a.tk.dmarc.clear();
      a.tk.netzOhneAdmin = true;
    });
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich braucht Admin-Rechte.'), findsOneWidget);
    expect(find.text('DNS-Einstellungen'), findsNothing);
    a.tk.netzOhneAdmin = false;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(find.text('Keine DMARC-Berichte gefunden'), findsOneWidget);
    expect(inKachel('dmarc-berichte', '0'), findsOneWidget);
  });

  testWidgets('Netzwerk: Kacheln, Geraete je Netz und die Links zu den Admin-Diensten', (t) async {
    final a = await zeigen(t, reiter: 'Netzwerk');
    expect(a.anfragen.where((x) => x.pfad == '/api/connections/stats'), hasLength(1));
    expect(inKachel('netz-geraete', '14'), findsOneWidget);
    expect(inKachel('netz-clients', '3'), findsOneWidget);
    expect(inKachel('netz-aps', '6'), findsOneWidget);
    expect(inKachel('netz-switches', '6'), findsOneWidget);
    expect(inKachel('netz-0', 'RW9-Clients'), findsOneWidget);
    expect(inKachel('netz-0', '1 Geräte · 2 Ereignisse'), findsOneWidget);
    expect(inKachel('netz-1', 'RW13-Clients'), findsOneWidget);
    expect(inKachel('netz-2', 'muster-privat'), findsOneWidget);

    await tippen(t, find.byKey(const ValueKey('netz-authentik')));
    await tippen(t, find.byKey(const ValueKey('netz-proxmox')));
    await tippen(t, find.byKey(const ValueKey('netz-unifi')));
    await tippen(t, find.text('Technische Dokumentation (docs/unifi.md)'));
    expect(geoeffnet.map((u) => '$u'), ['https://authentik.rosenweg4303.ch', 'https://100.64.2.20:8006', 'https://100.64.9.1', 'https://github.com/Rosenweg/Website/blob/main/docs/unifi.md']);
  });

  testWidgets('Netzwerk ohne Admin-Rechte: 403 als ruhiger Hinweis, keine Kacheln', (t) async {
    final a = await zeigen(t, reiter: 'Netzwerk', vorher: (a) => a.tk.netzOhneAdmin = true);
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich braucht Admin-Rechte.'), findsOneWidget);
    expect(find.byKey(const ValueKey('netz-clients')), findsNothing);
    expect(find.text('Admin-Dienste'), findsNothing);
    a.tk.netzOhneAdmin = false;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(inKachel('netz-clients', '3'), findsOneWidget);
  });

  testWidgets('Praesident: sieht die drei Reiter wie die Technik', (t) async {
    await zeigen(t, reiter: 'Mail-Berichte (DMARC)', technik: false, praesident: true);
    expect(find.text('Verbindungsnachweis'), findsOneWidget);
    expect(find.text('Netzwerk'), findsOneWidget);
    expect(inKachel('dmarc-berichte', '2'), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage von Verbindungen oder DMARC', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Verbindungsnachweis'), findsNothing);
    expect(find.text('Mail-Berichte (DMARC)'), findsNothing);
    expect(netzAnfragen(a), isEmpty);
  });
}
