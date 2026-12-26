// SPDX-License-Identifier: GPL-3.0-or-later
//
// Welle C1: fünf Reiter, Start mit «Was möchten Sie tun?», Reiter «Mehr», «VPN & Mail» und der
// Schalter Einfach/Experte (Vorgabe «Einfach»).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/modus.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/vpn_mail.dart';

void main() {
  tearDown(() => experte.value = false);

  Future<(Attrappe, RosenwegSitzung)> zeigen(WidgetTester t, Size groesse, {bool geteilt = false}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    s.geteiltesTelefon = geteilt;
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher(), oeffnen: (_) async => true))));
    await t.pumpAndSettle();
    return (a, s);
  }

  Future<void> reiter(WidgetTester t, String name) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
    await t.pumpAndSettle();
  }

  int gewaehlt(WidgetTester t) => t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('Start: sechs Knöpfe führen in den passenden Reiter oder auf die Seite', (t) async {
    await zeigen(t, const Size(412, 2400));
    expect(find.text('Was möchten Sie tun?'), findsOneWidget);
    for (final z in ['geraet', 'wlan', 'vpn', 'mail', 'vonAussen', 'netz']) {
      expect(find.byKey(ValueKey('start-$z')), findsOneWidget, reason: z);
    }
    // Der Anschluss steht nicht mehr auf Start
    expect(find.text('Anschluss RW9-3.OG'), findsNothing);

    // Welle C2: der Knopf öffnet den geführten Weg; zurück steht man im Reiter «Anschluss»
    await t.tap(find.byKey(const ValueKey('start-geraet')));
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Gerät anschliessen'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(gewaehlt(t), Reiter.anschluss);
    expect(find.text('Anschluss RW9-3.OG'), findsOneWidget); // Name der Erschliessung
    expect(find.textContaining('Mein Anschluss'), findsNothing);

    await reiter(t, 'Start');
    await t.tap(find.byKey(const ValueKey('start-wlan')));
    await t.pumpAndSettle();
    expect(gewaehlt(t), Reiter.wlan);

    await reiter(t, 'Start');
    await t.tap(find.byKey(const ValueKey('start-mail')));
    await t.pumpAndSettle();
    expect(gewaehlt(t), Reiter.vpnMail);
    expect(find.text('Meine Mailboxen'), findsOneWidget);
    expect(find.text('Meine VPN-Konten'), findsOneWidget);

    await reiter(t, 'Start');
    // Welle C2: gleich der Antrag; dahinter die Liste mit dem Stand
    await t.tap(find.byKey(const ValueKey('start-vonAussen')));
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Gerät von aussen erreichbar machen'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Von aussen erreichbar'), findsOneWidget);
    expect(find.text('Drucker für Haus 13'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('start-netz')));
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Eigenes Netz beantragen'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Eigenes Netz'), findsOneWidget);
    expect(find.text('Werkstatt'), findsOneWidget);
  });

  testWidgets('Mehr: sechs Einträge mit Stand; Einfach ohne Fachwort, Experte mit; nichts fehlt', (t) async {
    await zeigen(t, const Size(412, 2400));
    await reiter(t, 'Mehr');
    for (final id in ['netz', 'ports', 'v6', 'web', 'maildomain', 'vxlan']) {
      expect(find.byKey(ValueKey('mehr-$id')), findsOneWidget, reason: id);
      expect(find.byKey(ValueKey('mehr-$id-stand')), findsOneWidget, reason: 'Stand $id');
    }
    expect(t.widget<Text>(find.byKey(const ValueKey('mehr-netz-stand'))).data, contains('auf die Technik'));
    // Einfach (Vorgabe): Alltagswörter
    expect(find.text('Netze verbinden'), findsOneWidget);
    expect(find.text('Von aussen erreichbar'), findsOneWidget);
    expect(find.textContaining('VXLAN'), findsNothing);
    expect(find.textContaining('Portweiterleitung'), findsNothing);
    // Experte: Fachwort dahinter, dieselben sechs Einträge
    await t.tap(find.byKey(const ValueKey('modus-schalter')));
    await t.pumpAndSettle();
    expect(experte.value, isTrue);
    expect(find.text('Netze verbinden (VXLAN)'), findsOneWidget);
    expect(find.text('Von aussen erreichbar (Portweiterleitung)'), findsOneWidget);
    for (final id in ['netz', 'ports', 'v6', 'web', 'maildomain', 'vxlan']) {
      expect(find.byKey(ValueKey('mehr-$id')), findsOneWidget, reason: id);
    }
    // der Reiter bleibt beim Umschalten stehen
    expect(gewaehlt(t), Reiter.mehr);
  });

  testWidgets('Mehr: scheitert eine Abfrage, fehlt nur dort der Stand', (t) async {
    final (a, _) = await zeigen(t, const Size(412, 2400));
    a.erzwungenImmer['GET /api/isp/portfreigaben/me'] = (status: 503, json: null);
    await reiter(t, 'Mehr');
    expect(find.byKey(const ValueKey('mehr-ports')), findsOneWidget);
    expect(find.byKey(const ValueKey('mehr-ports-stand')), findsNothing);
    expect(find.byKey(const ValueKey('mehr-netz-stand')), findsOneWidget);
  });

  testWidgets('VPN & Mail: am Handy untereinander, am Desktop nebeneinander', (t) async {
    await zeigen(t, const Size(412, 3600));
    await reiter(t, 'VPN & Mail');
    var vpn = t.getTopLeft(find.byKey(const ValueKey('vm-vpn'))), mail = t.getTopLeft(find.byKey(const ValueKey('vm-mail')));
    expect(mail.dy, greaterThan(vpn.dy));
    expect(mail.dx, vpn.dx);

    await zeigen(t, const Size(1600, 1200));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    vpn = t.getTopLeft(find.byKey(const ValueKey('vm-vpn')));
    mail = t.getTopLeft(find.byKey(const ValueKey('vm-mail')));
    expect(mail.dy, vpn.dy);
    expect(mail.dx, greaterThan(vpn.dx + vpnMailNebeneinanderAb / 2 - 100));
  });

  testWidgets('Technik-Person: Technik ist der sechste Reiter', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    final ziele = t.widgetList<NavigationDestination>(find.byType(NavigationDestination)).map((d) => d.label).toList();
    expect(ziele, ['Start', 'Anschluss', 'WLAN', 'VPN & Mail', 'Mehr', 'Technik']);
  });

  testWidgets('Technik-Person: «Mehr» zeigt bei Webadresse und Mail-Domain keine Zahl (der Server liefert ihr alle)', (t) async {
    t.view.physicalSize = const Size(412, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    await reiter(t, 'Mehr');
    for (final id in ['web', 'maildomain']) {
      expect(find.byKey(ValueKey('mehr-$id')), findsOneWidget, reason: id); // der Eintrag bleibt
      expect(find.byKey(ValueKey('mehr-$id-stand')), findsNothing, reason: id);
    }
    expect(find.byKey(const ValueKey('mehr-netz-stand')), findsOneWidget); // eigene Netze: nur die eigenen
  });

  testWidgets('Geteiltes Telefon: nach dem Personenwechsel gilt wieder «Einfach»', (t) async {
    final (_, s) = await zeigen(t, const Size(412, 2400), geteilt: true);
    experte.value = true;
    s.personStand.value++; // so meldet die Basis den Wechsel (RosenwegSitzung.personGewechselt)
    await t.pumpAndSettle();
    expect(experte.value, isFalse);
  });

  testWidgets('Eigenes Gerät: ein Zähler-Wechsel ändert die Wahl nicht', (t) async {
    final (_, s) = await zeigen(t, const Size(412, 2400));
    experte.value = true;
    s.personStand.value++;
    await t.pumpAndSettle();
    expect(experte.value, isTrue);
  });
}
