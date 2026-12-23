// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Technik-Reiter «Access Points» (nur Gruppe Technik) und «WLAN-Passwörter» (Technik und Präsident).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {String? reiter = 'Access Points', void Function(Attrappe a)? vorher, bool technik = true, bool praesident = false}) async {
    t.view.physicalSize = const Size(800, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()
      ..technik = technik
      ..praesident = praesident;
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

  Finder inAp(int id, String text) => find.descendant(of: find.byKey(ValueKey('ap-$id')), matching: find.text(text));
  Finder inPw(int i, String text) => find.descendant(of: find.byKey(ValueKey('wlanpw-$i')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/accesspoints'));
  Iterable<({String methode, String pfad, Object? koerper})> alleWlan(Attrappe a) => a.anfragen.where((x) => x.pfad.startsWith('/api/wifi?'));

  testWidgets('Access Points: Stand der Abbilder und die Liste mit Betriebsart, Stand, Netzen und Update', (t) async {
    final a = await zeigen(t);
    expect(schreibend(a), isEmpty);
    final abbild = find.byKey(const ValueKey('ap-abbilder'));
    expect(find.descendant(of: abbild, matching: find.text('Neuestes Abbild: 22.12.2026 · def5678')), findsOneWidget);
    expect(find.descendant(of: abbild, matching: find.textContaining('beim Vorkoster seit')), findsOneWidget);
    expect(find.descendant(of: abbild, matching: find.text('Zuletzt freigegeben: 20.12.2026 · abc1234')), findsOneWidget);

    expect(inAp(1, 'Keller Haus 9'), findsOneWidget);
    expect(inAp(1, 'angemeldet'), findsOneWidget);
    expect(inAp(1, 'ap-keller-haus-9.rosenweg.example'), findsOneWidget);
    expect(inAp(1, '10.9.0.41 (VLAN 9, reserviert)'), findsOneWidget);
    expect(inAp(1, 'Betriebsart: In der Siedlung · Anschluss eth0'), findsOneWidget);
    expect(inAp(1, 'Netze: alle mit Passwort'), findsOneWidget);
    expect(inAp(1, 'Abbild: 20.12.2026 · abc1234'), findsOneWidget);
    expect(t.widget<Checkbox>(find.byKey(const ValueKey('ap-vorkoster-1'))).value, isTrue);
    for (final knopf in ['Jetzt', 'Neuer Code', 'Sperren']) {
      expect(inAp(1, knopf), findsOneWidget);
    }
    expect(inAp(1, 'Entfernen'), findsNothing);

    expect(inAp(2, 'Betriebsart: Ausserhalb (Tunnel)'), findsOneWidget);
    expect(inAp(2, 'Netze: 3 VLANs'), findsOneWidget);
    expect(inAp(2, 'Abbild: nicht gemeldet'), findsOneWidget);
    expect(inAp(2, 'Update angefordert'), findsOneWidget);
    expect(inAp(2, 'Jetzt'), findsNothing);
    expect(t.widget<Checkbox>(find.byKey(const ValueKey('ap-vorkoster-2'))).value, isFalse);

    expect(inAp(3, 'wartet auf Anmeldung'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('ap-3')), matching: find.textContaining('Code offen bis')), findsOneWidget);
    expect(inAp(3, 'Netze: –'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-vorkoster-3')), findsNothing);

    expect(inAp(4, 'gesperrt'), findsOneWidget);
    expect(inAp(4, 'Entfernen'), findsOneWidget);
    expect(inAp(4, 'Sperren'), findsNothing);
    expect(inAp(4, 'Neuer Code'), findsNothing);
  });

  testWidgets('Anlegen: Pruefung von Name und Anschluss, danach der Einmal-Code – nur in diesem Dialog', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Anlegen und Code zeigen'));
    expect(find.text('Name: 3 bis 60 Zeichen'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-anschluss')), findsNothing);
    await t.enterText(find.byKey(const ValueKey('ap-name')), ' Estrich RW13 ');
    await tippen(t, find.byKey(const ValueKey('ap-modus')));
    await t.tap(find.text('In der Siedlung (VLANs am Anschluss)').last);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const ValueKey('ap-anschluss'))).controller!.text, 'eth0');
    await t.enterText(find.byKey(const ValueKey('ap-anschluss')), 'e!');
    await tippen(t, find.text('Anlegen und Code zeigen'));
    expect(find.text('Für die Siedlung braucht es den Anschluss, z. B. «eth0»'), findsOneWidget);
    expect(schreibend(a), isEmpty);

    await t.enterText(find.byKey(const ValueKey('ap-anschluss')), 'eth1');
    await tippen(t, find.text('Anlegen und Code zeigen'));
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.pfad, '/api/accesspoints/');
    expect(schreibend(a).single.koerper, {'name': 'Estrich RW13', 'modus': 'siedlung', 'anschluss': 'eth1'});
    expect(find.text('Einmal-Code für «Estrich RW13»'), findsOneWidget);
    expect(find.text('NEU1-CODE-2345'), findsOneWidget);
    expect(find.textContaining('nur einmal verwendbar'), findsOneWidget);
    expect(find.textContaining('Der Code wird hier nicht noch einmal angezeigt.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Schliessen'));
    await t.pumpAndSettle();
    expect(find.text('NEU1-CODE-2345'), findsNothing);
    expect(inAp(10, 'Estrich RW13'), findsOneWidget);
    expect(inAp(10, 'wartet auf Anmeldung'), findsOneWidget);
    expect(inAp(10, 'Betriebsart: In der Siedlung · Anschluss eth1'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('ap-name'))).controller!.text, isEmpty);
  });

  testWidgets('Der Server lehnt den Namen ab: der Satz steht beim Formular, kein Code', (t) async {
    final a = await zeigen(t);
    await t.enterText(find.byKey(const ValueKey('ap-name')), 'Keller <1>');
    await tippen(t, find.text('Anlegen und Code zeigen'));
    expect(schreibend(a).single.koerper, {'name': 'Keller <1>', 'modus': 'tunnel'});
    expect(find.textContaining('Name: 3 bis 60 Zeichen (Buchstaben, Ziffern, Leerzeichen'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-code')), findsNothing);
    expect(t.widget<TextField>(find.byKey(const ValueKey('ap-name'))).controller!.text, 'Keller <1>');
  });

  testWidgets('Neuer Code: Rueckfrage sagt, was mit Tunnel und Token passiert; der Code steht danach im Dialog', (t) async {
    final a = await zeigen(t);
    await tippen(t, inAp(3, 'Neuer Code'));
    expect(find.text('Neuen Einmal-Code für «Werkstatt» ausstellen?'), findsOneWidget);
    expect(find.text('Meldet sich das Gerät damit an, werden sein bisheriger Tunnel und sein bisheriges Token ungültig.'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await tippen(t, inAp(3, 'Neuer Code'));
    await t.tap(find.widgetWithText(FilledButton, 'Code ausstellen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'POST');
    expect(schreibend(a).single.pfad, '/api/accesspoints/3/code');
    expect(find.text('Einmal-Code für «Werkstatt»'), findsOneWidget);
    expect(find.text('WXYZ-CODE-6789'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Schliessen'));
    await t.pumpAndSettle();
    expect(find.text('WXYZ-CODE-6789'), findsNothing);
  });

  testWidgets('Updates: Vorkoster und Update-Art sofort, «Jetzt» mit Rueckfrage zum Neustart', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.byKey(const ValueKey('ap-vorkoster-2')));
    expect(schreibend(a).single.methode, 'PATCH');
    expect(schreibend(a).single.pfad, '/api/accesspoints/2');
    expect(schreibend(a).single.koerper, {'vorkoster': true});
    expect(t.widget<Checkbox>(find.byKey(const ValueKey('ap-vorkoster-2'))).value, isTrue);

    await tippen(t, find.byKey(const ValueKey('ap-update-1-auto')));
    await t.tap(find.text('Halten').last);
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'PATCH');
    expect(schreibend(a).last.pfad, '/api/accesspoints/1');
    expect(schreibend(a).last.koerper, {'update_modus': 'halten'});
    expect(find.byKey(const ValueKey('ap-update-1-halten')), findsOneWidget);

    await tippen(t, inAp(1, 'Jetzt'));
    expect(find.text('Abbild auf «Keller Haus 9» jetzt einspielen?'), findsOneWidget);
    expect(find.textContaining('Der Access Point startet dabei neu und ist ein paar Minuten weg'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Jetzt einspielen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'POST');
    expect(schreibend(a).last.pfad, '/api/accesspoints/1/aktualisieren');
    expect(find.text('«Keller Haus 9» holt das Abbild beim nächsten Abgleich.'), findsOneWidget);
    expect(inAp(1, 'Update angefordert'), findsOneWidget);
    expect(inAp(1, 'Jetzt'), findsNothing);
  });

  testWidgets('Sperren und Entfernen: je mit Rueckfrage; bleibt der Tunnel stehen, sagt die App es', (t) async {
    final a = await zeigen(t);
    await tippen(t, inAp(2, 'Sperren'));
    expect(find.text('«Ferienhaus» sperren?'), findsOneWidget);
    expect(find.text('Das Gerät bekommt keine Passwörter mehr, sein Tunnel wird entfernt.'), findsOneWidget);
    expect(find.text('Die Passwörter, die es schon kennt, bleiben gültig, bis sie in UniFi geändert werden.'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    await tippen(t, inAp(2, 'Sperren'));
    await t.tap(find.widgetWithText(FilledButton, 'Sperren'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/accesspoints/2/sperren');
    expect(find.textContaining('«Ferienhaus» ist gesperrt. Die WLAN-Passwörter, die das Gerät kannte, bleiben gültig'), findsOneWidget);
    expect(inAp(2, 'gesperrt'), findsOneWidget);
    expect(inAp(2, 'Entfernen'), findsOneWidget);
    expect(inAp(2, 'Sperren'), findsNothing);

    a.tk.apTunnelBleibt = true;
    await tippen(t, inAp(3, 'Sperren'));
    await t.tap(find.widgetWithText(FilledButton, 'Sperren'));
    await t.pumpAndSettle();
    expect(find.textContaining('«Werkstatt» ist gesperrt, aber der Tunnel konnte nicht entfernt werden'), findsOneWidget);
    await tippen(t, inAp(3, 'Entfernen'));
    expect(find.text('«Werkstatt» endgültig aus der Liste entfernen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Entfernen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/accesspoints/3');
    expect(find.textContaining('Gesperrt, aber der Tunnel konnte nicht entfernt werden. Bitte später erneut löschen.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-3')), findsOneWidget);

    a.tk.apTunnelBleibt = false;
    await tippen(t, inAp(4, 'Entfernen'));
    await t.tap(find.widgetWithText(FilledButton, 'Entfernen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/accesspoints/4');
    expect(find.text('«Alt» ist entfernt.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-4')), findsNothing);
  });

  testWidgets('Rolle entzogen: 403 «Nur für die Technik» als ruhiger Hinweis', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.apVerboten = true);
    expect(find.text('Keine Berechtigung: Dieser Bereich ist nur für die Technik.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-1')), findsNothing);
    expect(find.text('Anlegen und Code zeigen'), findsNothing);
    a.tk.apVerboten = false;
    await tippen(t, find.text('Nochmals versuchen'));
    expect(find.byKey(const ValueKey('ap-1')), findsOneWidget);
  });

  testWidgets('WLAN-Passwoerter: erst auf Tipp geholt, kopieren, verbergen; nach dem Wechsel des Reiters weg', (t) async {
    final a = await zeigen(t, reiter: 'WLAN-Passwörter');
    String? kopiert;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') kopiert = (c.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    expect(find.textContaining('Das Ansehen steht im Protokoll (auch mit der Karte).'), findsOneWidget);
    expect(alleWlan(a), isEmpty);
    expect(a.tk.wlanAlleAbrufe, 0);
    expect(find.text('Beispiel-Haus13-Passwort'), findsNothing);

    await tippen(t, find.text('Alle Passwörter anzeigen'));
    expect(alleWlan(a).single.pfad, '/api/wifi?alle=1');
    expect(a.tk.wlanAlleAbrufe, 1);
    // nach Netzname geordnet; ohne Netz steht «?» und «—»
    expect(inPw(0, '?'), findsOneWidget);
    expect(inPw(0, 'VLAN —'), findsOneWidget);
    expect(inPw(0, 'Beispiel-Ohne-Netz'), findsOneWidget);
    expect(inPw(1, 'muster-privat'), findsOneWidget);
    expect(inPw(2, 'RW13-Clients'), findsOneWidget);
    expect(inPw(2, 'VLAN 139'), findsOneWidget);
    expect(inPw(2, 'Beispiel-Haus13-Passwort'), findsOneWidget);
    expect(inPw(3, 'RW9-Clients'), findsOneWidget);
    expect(find.text('Alle Passwörter anzeigen'), findsNothing);

    await tippen(t, find.descendant(of: find.byKey(const ValueKey('wlanpw-2')), matching: find.byTooltip('Passwort kopieren')));
    expect(kopiert, 'Beispiel-Haus13-Passwort');
    expect(find.text('Passwort kopiert.'), findsOneWidget);

    await tippen(t, find.text('Verbergen'));
    expect(find.text('Beispiel-Haus13-Passwort'), findsNothing);
    expect(find.text('Alle Passwörter anzeigen'), findsOneWidget);

    await tippen(t, find.text('Alle Passwörter anzeigen'));
    expect(a.tk.wlanAlleAbrufe, 2);
    expect(find.text('Beispiel-Haus13-Passwort'), findsOneWidget);
    await tippen(t, find.text('Access Points'));
    await tippen(t, find.text('WLAN-Passwörter'));
    expect(find.text('Beispiel-Haus13-Passwort'), findsNothing);
    expect(find.text('Alle Passwörter anzeigen'), findsOneWidget);
    expect(a.tk.wlanAlleAbrufe, 2);
  });

  testWidgets('WLAN-Passwoerter: der Server gibt sie nicht heraus – Hinweis, der Knopf bleibt', (t) async {
    final a = await zeigen(t, reiter: 'WLAN-Passwörter');
    a.erzwungen['GET /api/wifi?alle=1'] = (status: 200, json: {'ssid': 'Rosenweg', 'wlans': <Object>[], 'allPpsks': null, 'kann_alle_sehen': false});
    await tippen(t, find.text('Alle Passwörter anzeigen'));
    expect(find.text('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.text('Alle Passwörter anzeigen'), findsOneWidget);
    a.erzwungen['GET /api/wifi?alle=1'] = (status: 500, json: {'error': 'WiFi-Daten konnten nicht geladen werden'});
    await tippen(t, find.text('Alle Passwörter anzeigen'));
    expect(find.textContaining('WiFi-Daten konnten nicht geladen werden'), findsOneWidget);
    expect(find.byKey(const ValueKey('wlanpw-0')), findsNothing);
  });

  testWidgets('Praesident: keine Access Points, aber die WLAN-Passwoerter (wie im Web)', (t) async {
    final a = await zeigen(t, reiter: null, technik: false, praesident: true);
    expect(find.text('Access Points'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad.startsWith('/api/accesspoints')), isEmpty);
    await tippen(t, find.text('WLAN-Passwörter'));
    expect(a.tk.wlanAlleAbrufe, 0);
    await tippen(t, find.text('Alle Passwörter anzeigen'));
    expect(a.tk.wlanAlleAbrufe, 1);
    expect(inPw(3, 'Beispiel-Haus9-Passwort'), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage der Access Points oder aller Passwoerter', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Access Points'), findsNothing);
    expect(find.text('WLAN-Passwörter'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad.startsWith('/api/accesspoints')), isEmpty);
    expect(alleWlan(a), isEmpty);
    expect(a.tk.wlanAlleAbrufe, 0);
  });
}
