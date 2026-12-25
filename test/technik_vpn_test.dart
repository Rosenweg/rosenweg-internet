// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/attrappe_technik.dart';
import 'package:rosenweg_internet/daten_technik_ports.dart' show tkZeit;
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/qr_bild.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

/// Technik-Reiter «VPN-Konten»: Konten aller, Konfiguration nur auf Tipp, sperren, löschen,
/// Wohnsitz-Prüfung und ISP-Protokoll.
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  /// Abrufe der Konfiguration (laufen ueber den Text-Abruf, nicht ueber die JSON-API).
  final textAbrufe = <String>[];
  ApiFehler? textFehler;

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher, bool technik = true, bool oeffnen = true}) async {
    // schmaler als die Tabelle der Listen (tkTabelleAb): die Karten stehen untereinander
    t.view.physicalSize = const Size(690, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    textAbrufe.clear();
    textFehler = null;
    final a = Attrappe()..technik = technik;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(
              sitzung: s,
              dienste: Dienste(vpn: SpeicherVpnSpeicher()),
              textLaden: (pfad) async {
                textAbrufe.add(pfad);
                final f = textFehler;
                if (f != null) throw f;
                return TechnikAttrappe.vpnKonfig(int.parse(RegExp(r'/(\d+)/config$').firstMatch(pfad)!.group(1)!));
              },
            )));
    await t.pumpAndSettle();
    if (!oeffnen) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await tkOeffnen(t, 'VPN-Konten');
    return a;
  }

  Finder inKonto(int id, String text) => find.descendant(of: find.byKey(ValueKey('vpn-$id')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/vpn-accounts'));

  testWidgets('Liste: Person, Heim-VLAN, Zustand, Ort des Schluessels; Abruf nur wo der Server ihn erlaubt', (t) async {
    final a = await zeigen(t);
    expect(inKonto(21, 'anna@example.org'), findsOneWidget);
    expect(inKonto(21, 'Homeoffice'), findsOneWidget);
    expect(inKonto(21, 'Heim-VLAN 99 · IP 100.64.99.221'), findsOneWidget);
    expect(inKonto(21, 'aktiv'), findsOneWidget);
    expect(inKonto(21, 'Schlüssel: Rückfall – der private Schlüssel liegt auf dem Server'), findsOneWidget);
    expect(inKonto(21, 'Zuletzt verbunden (Handshake): ${tkZeit('2026-12-22T18:05:00Z')}'), findsOneWidget);
    expect(inKonto(21, 'Konfiguration / QR'), findsOneWidget);
    expect(inKonto(21, 'Sperren'), findsOneWidget);
    // Schluessel nur auf dem Geraet: der Server hat nichts herauszugeben
    expect(inKonto(22, 'bruno@example.org'), findsOneWidget);
    expect(inKonto(22, '—'), findsOneWidget);
    expect(inKonto(22, 'Heim-VLAN 139 · IP 100.64.139.222'), findsOneWidget);
    expect(inKonto(22, 'Schlüssel: nur auf dem Gerät'), findsOneWidget);
    expect(inKonto(22, 'Zuletzt verbunden (Handshake): —'), findsOneWidget);
    expect(inKonto(22, 'Konfiguration / QR'), findsNothing);
    expect(inKonto(22, 'Sperren'), findsOneWidget);
    // gesperrt: weder Abruf noch nochmals sperren, loeschen geht
    expect(inKonto(23, 'gesperrt'), findsOneWidget);
    expect(inKonto(23, 'Grund der Sperre: kein Wohnsitz mehr'), findsOneWidget);
    expect(inKonto(23, 'Konfiguration / QR'), findsNothing);
    expect(inKonto(23, 'Sperren'), findsNothing);
    expect(inKonto(23, 'Löschen'), findsOneWidget);
    // nichts Geheimes ohne Tipp
    expect(textAbrufe, isEmpty);
    expect(find.byType(QrBild), findsNothing);
    expect(schreibend(a), isEmpty);
  });

  testWidgets('Konfiguration: erst Rueckfrage (wird protokolliert), dann QR und Text nur im Dialog', (t) async {
    await zeigen(t);
    await tippen(t, inKonto(21, 'Konfiguration / QR'));
    expect(find.text('Konfiguration abrufen?'), findsOneWidget);
    expect(find.textContaining('Bei fremden Konten wird der Abruf protokolliert.'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(textAbrufe, isEmpty);

    await tippen(t, inKonto(21, 'Konfiguration / QR'));
    await t.tap(find.widgetWithText(FilledButton, 'Abrufen'));
    await t.pumpAndSettle();
    expect(textAbrufe, ['/api/isp/vpn-accounts/21/config']);
    expect(find.text('VPN-Konto – IP 100.64.99.221 (VLAN 99)'), findsOneWidget);
    expect(t.widget<QrBild>(find.byType(QrBild)).data, TechnikAttrappe.vpnKonfig(21));
    expect(find.textContaining('TECHNIK-PRIVAT-NUR-ATTRAPPE-21='), findsNothing);
    await tippen(t, find.text('Text zeigen'));
    expect(find.textContaining('TECHNIK-PRIVAT-NUR-ATTRAPPE-21='), findsOneWidget);
    expect(find.textContaining('nmcli connection import type wireguard file rosenweg-vpn-homeoffice.conf'), findsOneWidget);
    await tippen(t, find.widgetWithText(FilledButton, 'Schliessen'));
    // nach dem Schliessen steht nichts davon mehr da
    expect(find.byType(QrBild), findsNothing);
    expect(find.textContaining('TECHNIK-PRIVAT-NUR-ATTRAPPE-21='), findsNothing);

    // der Server lehnt ab: sein Satz, kein Dialog
    textFehler = ApiFehler(409, 'Dieses VPN-Konto ist gesperrt');
    await tippen(t, inKonto(21, 'Konfiguration / QR'));
    await t.tap(find.widgetWithText(FilledButton, 'Abrufen'));
    await t.pumpAndSettle();
    expect(find.text('Dieses VPN-Konto ist gesperrt'), findsOneWidget);
    expect(find.byType(QrBild), findsNothing);
  });

  testWidgets('Anlegen fuer eine andere Person: Vorpruefung, Satz des Servers, danach die Konfiguration', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('VPN-Konto anlegen'));
    expect(find.text('Neues VPN-Konto'), findsOneWidget);
    await tippen(t, find.text('Erzeugen'));
    expect(find.text('Geräte-Name fehlt'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('vpn-name')), 'Handy Müller');
    await tippen(t, find.text('Erzeugen'));
    expect(find.text('Name: nur Buchstaben, Ziffern, Leerzeichen und . _ @ - (max. 80)'), findsOneWidget);
    expect(schreibend(a), isEmpty);

    // wohnt nicht hier: der Server lehnt ab, das Formular bleibt offen
    await t.enterText(find.byKey(const ValueKey('vpn-name')), 'Handy Dora');
    await t.enterText(find.byKey(const ValueKey('vpn-email')), 'fremd@example.org');
    await tippen(t, find.text('Erzeugen'));
    expect(find.textContaining('VPN ins Hausnetz gibt es nur für Personen, die in einer Wohnung wohnen'), findsOneWidget);
    expect(find.byType(QrBild), findsNothing);

    await t.enterText(find.byKey(const ValueKey('vpn-email')), 'dora@example.org');
    await t.enterText(find.byKey(const ValueKey('vpn-bez')), 'Ferienhaus');
    await tippen(t, find.text('Erzeugen'));
    expect(schreibend(a).last.methode, 'POST');
    expect(schreibend(a).last.pfad, '/api/isp/vpn-accounts');
    expect(schreibend(a).last.koerper, {'name': 'Handy Dora', 'user_email': 'dora@example.org', 'bezeichnung': 'Ferienhaus'});
    expect(find.text('VPN-Konto erstellt – IP 100.64.20.30 (VLAN 20)'), findsOneWidget);
    expect(t.widget<QrBild>(find.byType(QrBild)).data, TechnikAttrappe.vpnKonfig(30));
    // die Konfiguration kam mit der Antwort: kein zweiter Abruf
    expect(textAbrufe, isEmpty);
    await tippen(t, find.widgetWithText(FilledButton, 'Schliessen'));
    expect(find.byType(QrBild), findsNothing);
    expect(inKonto(30, 'dora@example.org'), findsOneWidget);
    expect(inKonto(30, 'Ferienhaus'), findsOneWidget);
  });

  testWidgets('Sperren, umbenennen, loeschen: je mit Rueckfrage bzw. Dialog, Liste danach neu', (t) async {
    final a = await zeigen(t);
    await tippen(t, inKonto(21, 'Sperren'));
    expect(find.text('VPN-Zugang sperren?'), findsOneWidget);
    expect(find.textContaining('Der Zugang (Peer) wird auf dem VPN-Server gelöscht'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await tippen(t, inKonto(21, 'Sperren'));
    await t.enterText(find.widgetWithText(TextField, 'Grund (z. B. kein Wohnsitz mehr)'), 'ausgezogen');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Sperren'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.pfad, '/api/isp/vpn-accounts/21/sperren');
    expect(schreibend(a).single.koerper, {'grund': 'ausgezogen'});
    expect(inKonto(21, 'gesperrt'), findsOneWidget);
    expect(inKonto(21, 'Grund der Sperre: ausgezogen'), findsOneWidget);
    expect(inKonto(21, 'Konfiguration / QR'), findsNothing);

    await tippen(t, find.descendant(of: find.byKey(const ValueKey('vpn-22')), matching: find.byTooltip('Bezeichnung ändern')));
    expect(find.text('Bezeichnung ändern'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('vpn-neuer-name')), ' Tablet ');
    await tippen(t, find.text('Speichern'));
    expect(schreibend(a).last.methode, 'PUT');
    expect(schreibend(a).last.pfad, '/api/isp/vpn-accounts/22');
    expect(schreibend(a).last.koerper, {'bezeichnung': 'Tablet'});
    expect(inKonto(22, 'Tablet'), findsOneWidget);

    await tippen(t, inKonto(23, 'Löschen'));
    expect(find.text('VPN-Konto löschen?'), findsOneWidget);
    expect(find.text('Der Zugang (Peer) wird sofort auf dem VPN-Server gelöscht.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/vpn-accounts/23');
    expect(find.byKey(const ValueKey('vpn-23')), findsNothing);
  });

  testWidgets('Zugaenge ohne Wohnsitz und ISP-Protokoll: nur lesen', (t) async {
    final a = await zeigen(t);
    expect(find.byKey(const ValueKey('vpn-wohnsitz')), findsNothing);
    await tippen(t, find.text('Zugänge ohne Wohnsitz prüfen'));
    expect(find.text('1 Zugänge gehören Bewohnern. Beim Auszug sperrt der tägliche Abgleich selbst.'), findsOneWidget);
    expect(find.text('Ohne Wohnsitz, nur gemeldet (1):'), findsOneWidget);
    expect(find.text('• #22 bruno@example.org · wohnt nicht (mehr) hier · VLAN 139'), findsOneWidget);
    expect(find.text('Diese sperrt niemand von selbst. Sperren in der Liste oben.'), findsOneWidget);
    expect(find.textContaining('Wird beim nächsten Abgleich gesperrt'), findsNothing);

    a.tk.vpnWohnsitz = {
      'wohnen': 3,
      'automatisch_sperren': false,
      'sperren_faellig': [
        {'id': 21, 'user_email': 'anna@example.org', 'art_text': 'ausgezogen', 'vlan': 99, 'station': true, 'bezeichnung': 'Homeoffice'},
      ],
      'melden': <Object>[],
    };
    await tippen(t, find.text('Zugänge ohne Wohnsitz prüfen'));
    expect(find.text('3 Zugänge gehören Bewohnern. Beim Auszug sperrt der tägliche Abgleich nicht (VPN_AUSZUG_SPERREN=aus).'), findsOneWidget);
    expect(find.text('Wird beim nächsten Abgleich gesperrt (1):'), findsOneWidget);
    expect(find.text('• #21 anna@example.org · ausgezogen · VLAN 99 · Station · Homeoffice'), findsOneWidget);
    expect(find.text('Ohne Wohnsitz, nur gemeldet (0): keine'), findsOneWidget);

    await tippen(t, find.textContaining('Protokoll: Änderungen'));
    expect(find.text('ISP-Protokoll (letzte 100 Einträge)'), findsOneWidget);
    expect(find.text('${tkZeit('2026-12-21T09:30:00Z')} · Tina Technik (technik)'), findsOneWidget);
    expect(find.text('vpn-konfiguration-angesehen · VPN #21 · anna@example.org'), findsOneWidget);
    expect(find.text('${tkZeit('2026-12-20T16:00:00Z')} · technik@example.org (technik)'), findsOneWidget);
    expect(find.text('wlan-passwort-angesehen · Netz 12 · Werkstatt'), findsOneWidget);
    await tippen(t, find.descendant(of: find.byKey(const ValueKey('isp-protokoll')), matching: find.text('Schliessen')));
    expect(find.byKey(const ValueKey('isp-protokoll')), findsNothing);

    a.erzwungen['GET /api/isp/protokoll?limit=100'] = (status: 500, json: {'error': 'Protokoll nicht lesbar'});
    await tippen(t, find.textContaining('Protokoll: Änderungen'));
    expect(find.text('Protokoll nicht lesbar'), findsOneWidget);
    expect(schreibend(a), isEmpty);
  });

  testWidgets('403 vom Server oder nur die eigenen Konten: ruhiger Hinweis statt Liste', (t) async {
    final a = await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/vpn-accounts'] = (status: 403, json: {'error': 'Nur Technik/Präsident'}));
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-21')), findsNothing);
    expect(find.text('VPN-Konto anlegen'), findsNothing);
    // die Rolle wurde entzogen: der Server gibt dann nur noch die eigenen Konten (kein 403)
    a.erzwungen['GET /api/isp/vpn-accounts'] = (status: 200, json: {'vpn_accounts': <Object>[], 'is_admin': false, 'nur_meine': false});
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('vpn-21')), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, der Server lehnt die Technik-Abfragen ab', (t) async {
    final a = await zeigen(t, technik: false, oeffnen: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('VPN-Konten'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad == '/api/isp/vpn-accounts' || x.pfad.startsWith('/api/isp/protokoll') || x.pfad.endsWith('/wohnsitz')), isEmpty);
  });
}
