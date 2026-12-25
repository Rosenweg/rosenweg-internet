// SPDX-License-Identifier: GPL-3.0-or-later
// Web-Version (Welle A): was im Browser anders ist – VPN-Schluessel ohne Speicher, Speedtest mit
// cors=true, Seite ohne Anmeldung, Vorfuehrung mit Wahl der Person. Die Weichen selbst haengen an
// kIsWeb; hier werden die Bausteine geprueft, die der Browser bekommt.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/qr_bild.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/oeffentlich.dart';
import 'package:rosenweg_internet/speedtest.dart';
import 'package:rosenweg_internet/wireguard.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);
  tearDown(() => vorfuehrPersonSetzen(VorfuehrPerson.bewohner));

  Future<Attrappe> zeigen(WidgetTester t, {VpnSpeicher? vpn, bool personenWahl = false, Attrappe? attrappe, VoidCallback? bisher}) async {
    t.view.physicalSize = const Size(412, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = attrappe ?? Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    final dienste = Dienste(
      vpn: vpn ?? EinmalVpnSpeicher(),
      speedtest: Speedtest(client: speedtestAttrappe(), dauer: const Duration(milliseconds: 300), verbindung: () async => 'Kabel'),
      oeffnen: (u) async => true,
    );
    await t.pumpWidget(RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(
              sitzung: s,
              dienste: dienste,
              personenWahl: personenWahl,
              bisherigeAnsicht: bisher,
              textLaden: (pfad) async => vpnKonfigAttrappe(int.parse(RegExp(r'/(\d+)/config$').firstMatch(pfad)!.group(1)!)),
            )));
    await t.pumpAndSettle();
    return a;
  }

  group('VPN im Browser', () {
    test('EinmalVpnSpeicher behaelt nichts', () async {
      final s = EinmalVpnSpeicher();
      await s.merken(3, '[Interface]\nPrivateKey = geheim=');
      expect(await s.konfiguration(3), isNull);
      expect(s.dauerhaft, isFalse);
      await s.vergessen(3); // wirft nicht
    });

    testWidgets('neues Konto: Schluessel entsteht hier, Konfiguration einmal gezeigt, nichts gespeichert, Nachfrage beim Verlassen', (t) async {
      final vpn = _ZaehlenderEinmalSpeicher();
      final a = await zeigen(t, vpn: vpn);
      await t.tap(find.text('VPN & Mail').last);
      await t.pumpAndSettle();
      // Bestehendes Konto mit Schluessel beim Geraet: im Browser nie «auf diesem Gerät»
      expect(find.textContaining('Schlüssel beim Gerät, nicht im Browser'), findsOneWidget);
      expect(find.textContaining('Schlüssel auf diesem Gerät'), findsNothing);
      await t.tap(find.text('Neues VPN-Konto'));
      await t.pumpAndSettle();
      expect(find.textContaining('wird nirgends gespeichert'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Tablet');
      await t.tap(find.text('VPN-Konto anlegen'));
      await t.pumpAndSettle();

      final body = a.anfragen.singleWhere((r) => r.methode == 'POST' && r.pfad == '/api/isp/vpn-accounts').koerper as Map;
      expect(wgOeffentlichGueltig('${body['public_key']}'), isTrue);
      expect(body.keys, isNot(contains('private_key')));
      // Gezeigt: Warnung und QR mit dem privaten Schluessel, der zum gemeldeten oeffentlichen passt
      expect(find.byKey(const Key('vpn-nur-jetzt')), findsOneWidget);
      final konfig = t.widget<QrBild>(find.byType(QrBild)).data;
      final privat = RegExp(r'PrivateKey = (\S+)').firstMatch(konfig)!.group(1)!;
      expect(base64.encode(wgOeffentlichAus(base64.decode(privat))), body['public_key']);
      expect(jsonEncode(a.anfragen.map((r) => r.koerper).toList()), isNot(contains(privat)));
      // Nichts gespeichert – der Speicher wurde gar nicht erst gefragt, etwas zu merken
      expect(vpn.gemerkt, 0);

      // Verlassen: erst nach Rueckfrage
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('Konfiguration übernommen?'), findsOneWidget);
      expect(find.byType(QrBild), findsOneWidget);
      await t.tap(find.text('Ja, schliessen'));
      await t.pumpAndSettle();
      expect(find.byType(QrBild), findsNothing);
      // Wieder geoeffnet: keine Konfiguration mehr, mit ehrlichem Hinweis
      await t.tap(find.text('Tablet'));
      await t.pumpAndSettle();
      expect(find.byType(QrBild), findsNothing);
      expect(find.textContaining('Im Browser wird kein Schlüssel gespeichert'), findsOneWidget);
    });
  });

  group('Speedtest im Browser', () {
    test('mit cors=true an jeder Anfrage, ohne nicht', () async {
      for (final cors in [true, false]) {
        final fragen = <Uri>[];
        final client = MockClient.streaming((r, body) async {
          fragen.add(r.url);
          await body.drain<void>();
          return http.StreamedResponse(r.url.path.endsWith('garbage.php') ? Stream.value(List.filled(256 * 1024, 7)) : const Stream.empty(), 200);
        });
        final st = Speedtest(adresse: 'https://speedtest.example.org/backend', client: client, dauer: const Duration(milliseconds: 200), parallel: 1, verbindung: () async => 'Kabel', cors: cors);
        await st.messen();
        expect(fragen, isNotEmpty);
        expect(fragen.every((u) => (u.queryParameters['cors'] == 'true') == cors), isTrue, reason: 'cors=$cors');
        expect(fragen.any((u) => u.path.endsWith('garbage.php') && u.queryParameters['ckSize'] == '50'), isTrue);
      }
    });
  });

  group('Vorfuehrung: Wahl der Person', () {
    test('Attrappe.vorfuehrung folgt der Wahl', () {
      vorfuehrPersonSetzen(VorfuehrPerson.praesident);
      final a = Attrappe.vorfuehrung();
      expect((a.technik, a.praesident, a.ohneWohnung), (false, true, false));
      vorfuehrPersonSetzen(VorfuehrPerson.ohneWohnung);
      expect((a.technik, a.praesident, a.ohneWohnung), (false, false, true));
      vorfuehrPersonSetzen(VorfuehrPerson.technik);
      expect((a.technik, a.praesident, a.ohneWohnung), (true, false, false));
      // Tests mit Attrappe() bleiben davon unberuehrt
      expect(Attrappe().technik, isFalse);
    });

    testWidgets('Band ueber der Uebersicht: Technik zeigt den Bereich, ohne Wohnung keinen Anschluss', (t) async {
      await zeigen(t, personenWahl: true, attrappe: Attrappe.vorfuehrung(), vpn: SpeicherVpnSpeicher());
      expect(find.textContaining('Vorführung mit erfundenen Daten'), findsOneWidget);
      expect(find.widgetWithText(NavigationDestination, 'Technik'), findsNothing);
      expect(find.text('Lage in Rosenweg 9'), findsOneWidget);
      Future<void> reiter(String name) async {
        await t.tap(find.widgetWithText(NavigationDestination, name));
        await t.pumpAndSettle();
      }

      await reiter('Anschluss');
      expect(find.text('Anschluss RW9-3.OG'), findsOneWidget); // Name der Erschliessung, nie «Mein Anschluss»
      expect(find.textContaining('Mein Anschluss'), findsNothing);
      await reiter('Start');

      await t.tap(find.byKey(const Key('vorfuehr-technik')));
      await t.pumpAndSettle();
      expect(find.widgetWithText(NavigationDestination, 'Technik'), findsOneWidget);

      await t.tap(find.byKey(const Key('vorfuehr-ohneWohnung')));
      await t.pumpAndSettle();
      expect(find.widgetWithText(NavigationDestination, 'Technik'), findsNothing);
      await reiter('Anschluss');
      expect(find.textContaining('Für dich ist kein Anschluss erfasst'), findsOneWidget);
    });

    testWidgets('ohne personenWahl kein Band (Geraete, Play)', (t) async {
      await zeigen(t, vpn: SpeicherVpnSpeicher());
      expect(find.textContaining('Vorführung mit erfundenen Daten'), findsNothing);
      expect(find.byKey(const Key('uebersicht-bisher')), findsNothing);
    });
  });

  group('Seite ohne Anmeldung', () {
    testWidgets('zeigt Lampen und Wartungen aus den oeffentlichen Routen, Anmelden, Vorfuehrung, Rueckweg', (t) async {
      t.view.physicalSize = const Size(412, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final offen = Attrappe();
      final s = RosenwegSitzung(appAngaben, transport: Attrappe());
      var bisher = 0;
      final v = RosenwegVorfuehrung(transport: Attrappe.vorfuehrung, text: 'Beispiel-Anschluss mit erfundenen Daten');
      await t.pumpWidget(MaterialApp(
          home: OeffentlichSeite(
        sitzung: s,
        api: RosenwegApi(offen),
        vorfuehrung: v,
        inhalt: (x) => Haupt(sitzung: x, dienste: attrappeDienste(), personenWahl: true),
        bisherigeAnsicht: () => bisher++,
      )));
      await t.pumpAndSettle();
      // nur die zwei oeffentlichen Routen, nichts Eigenes
      expect(offen.anfragen.map((r) => '${r.methode} ${r.pfad}').toSet(), {'GET /api/isp/status-summary', 'GET /api/isp/maintenance/public'});
      expect(find.text('Lage im Rosenweg'), findsOneWidget);
      expect(find.text('Alle Systeme laufen.'), findsOneWidget);
      expect(find.text('Switch-Tausch im Keller'), findsOneWidget);
      expect(find.text('Access Point Haus 13 wird aktualisiert'), findsOneWidget);
      expect(find.textContaining('betrifft dein Haus nicht'), findsNothing);
      expect(find.byKey(const Key('oeffentlich-anmelden')), findsOneWidget);
      expect(find.byKey(const Key('start-vorfuehrung')), findsOneWidget);
      for (final p in VorfuehrPerson.values) {
        expect(find.byKey(Key('vorfuehr-${p.name}')), findsOneWidget);
      }
      await t.tap(find.byKey(const Key('oeffentlich-bisher')));
      expect(bisher, 1);
      await t.pumpWidget(const SizedBox()); // Zeitgeber der Seite beenden
    });

    testWidgets('Lage nicht ladbar: Hinweis statt leerer Seite, Anmelden bleibt', (t) async {
      final offen = Attrappe()..erzwungen['GET /api/isp/maintenance/public'] = (status: 503, json: null);
      await t.pumpWidget(MaterialApp(home: OeffentlichSeite(sitzung: RosenwegSitzung(appAngaben, transport: Attrappe()), api: RosenwegApi(offen))));
      await t.pumpAndSettle();
      expect(find.textContaining('Die Lage liess sich nicht laden'), findsOneWidget);
      expect(find.byKey(const Key('oeffentlich-anmelden')), findsOneWidget);
      expect(find.byKey(const Key('start-vorfuehrung')), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    test('OffenerTransport liest nur', () {
      expect(() => OffenerTransport(basis: 'http://127.0.0.1:9').senden('POST', '/api/isp/x'), throwsStateError);
    });
  });
}

class _ZaehlenderEinmalSpeicher extends EinmalVpnSpeicher {
  var gemerkt = 0;

  @override
  Future<void> merken(int id, String konfiguration) async => gemerkt++;
}
