// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten_technik_noc.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/technik_noc.dart';

/// Technik-Reiter «NOC»: das Lagebild aus isp-admin.html (Kopf, Dienst-Lampen, Dienstwacht, Mail, UniFi).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {String? reiter = 'Lagebild (NOC)', void Function(Attrappe a)? vorher, bool technik = true, bool praesident = false}) async {
    t.view.physicalSize = const Size(800, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()
      ..technik = technik
      ..praesident = praesident;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher(), oeffnen: (u) async => true))));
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

  Finder inKachel(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
  NocLampe lampe(WidgetTester t, String key) => t.widget<NocLed>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(NocLed)).first).lampe;
  int abrufe(Attrappe a, String pfad) => a.anfragen.where((x) => x.pfad == pfad).length;

  test('Zahlen, Durchsatz, Laufzeit und Alter wie im Web', () {
    expect(nocZahl(999), '999');
    expect(nocZahl(1234), '1’234');
    expect(nocZahl(1234567), '1’234’567');
    expect(nocRate(null), '0 bps');
    expect(nocRate(0.5), '0 bps');
    expect(nocRate(100), '800 bps');
    expect(nocRate(1537500), '12.3 Mbps');
    expect(nocRate(250000), '2.00 Mbps');
    expect(nocRate(117500000), '940 Mbps');
    expect(nocLaufzeit(null), '—');
    expect(nocLaufzeit(0), '—');
    expect(nocLaufzeit(420), '00:07');
    expect(nocLaufzeit(277920), '3d 05:12');
    final jetzt = DateTime.utc(2026, 12, 23, 12);
    expect(nocSeit(jetzt.subtract(const Duration(seconds: 10)), jetzt), '1 min');
    expect(nocSeit(jetzt.subtract(const Duration(minutes: 30)), jetzt), '30 min');
    expect(nocSeit(jetzt.subtract(const Duration(hours: 5)), jetzt), '5 h');
    expect(nocSeit(jetzt.subtract(const Duration(days: 3)), jetzt), '3 T');
  });

  test('Dienstwacht: je Host eine Gruppe, der juengste Befund zuerst', () {
    final t = DateTime.utc(2026, 12, 23, 12);
    final g = nocWachtGruppen([
      (host: 'pbx', knoten: 'pve1', unit: 'asterisk.service', zustand: 'failed', seit: t.subtract(const Duration(days: 3))),
      (host: 'fe-www', knoten: 'pve2', unit: 'nginx.service', zustand: 'failed', seit: t.subtract(const Duration(hours: 2))),
      (host: 'fe-www', knoten: 'pve2', unit: 'certbot.timer', zustand: 'inactive', seit: t.subtract(const Duration(minutes: 30))),
    ]);
    expect(g.map((x) => x.host), ['fe-www', 'pbx']);
    expect(g.first.dienste, hasLength(2));
    expect(g.first.seit, t.subtract(const Duration(minutes: 30)));
  });

  test('Mail-Warteschlangen: stumm nach 15 Minuten, gelb mit Mails, rot ohne Meldung', () {
    final d = NocDashboard({
      'relay_status': [
        {'host': 'smtp-relay', 'alter_s': 1200, 'queue_total': 0},
        {'host': 'pmg', 'alter_s': 120, 'queue_total': 5, 'deferred': 2, 'oldest_s': 7200},
      ],
    });
    expect(d.warteschlange('smtp-relay'), (lampe: NocLampe.rot, wert: 'stumm', titel: 'Meldung vor 20 min'));
    expect(d.warteschlange('pmg'), (lampe: NocLampe.gelb, wert: '5', titel: '2 aufgeschoben · Meldung vor 2 min · ältester 2 h'));
    expect(d.warteschlange('fehlt'), (lampe: NocLampe.rot, wert: '—', titel: 'keine Meldung'));
    expect(d.outLimit, 1000);
    expect(d.outZustand, 'OK');
    expect(d.outQuelle, 'SMTP2GO nicht erreichbar — eigene Zählung');
    expect(NocDashboard({'outbound': {'quota_pct': 100}}).outZustand, 'ÜBER LIMIT');
  });

  testWidgets('NOC: Kopf, Dienst-Lampen und die geschuetzten Endpunkte (nie die oeffentlichen)', (t) async {
    final a = await zeigen(t);
    expect(abrufe(a, '/api/isp/noc/dashboard'), 1);
    expect(abrufe(a, '/api/isp/noc/unifi'), 1);
    expect(abrufe(a, '/api/isp/noc/wetter'), 1);
    expect(a.anfragen.where((x) => x.pfad.contains('/noc/public/')), isEmpty);
    expect(a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/noc/')), isEmpty);
    expect(find.text('NETZ · BETRIEB · LAGEBILD'), findsOneWidget);
    expect(find.text('lädt alle 30 s neu'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-fehler')), findsNothing);
    expect(lampe(t, 'noc-gesamt'), NocLampe.gruen);
    for (final k in ['pmg', 'mailcow', 'smtp2go', 'quarantine', 'webmail']) {
      expect(lampe(t, 'noc-svc-$k'), NocLampe.gruen, reason: k);
    }
    expect(lampe(t, 'noc-svc-wacht'), NocLampe.gelb);
    expect(inKachel('noc-svc-wacht', '3'), findsOneWidget);
    expect(lampe(t, 'noc-svc-nextcloud'), NocLampe.gruen);
    expect(inKachel('noc-svc-nextcloud', '31.0.2'), findsOneWidget);
    expect(lampe(t, 'noc-svc-q-relay'), NocLampe.gruen);
    expect(inKachel('noc-svc-q-relay', '0'), findsOneWidget);
    expect(lampe(t, 'noc-svc-q-pmg'), NocLampe.gelb);
    expect(inKachel('noc-svc-q-pmg', '5'), findsOneWidget);
    expect(lampe(t, 'noc-svc-wetter'), NocLampe.gelb);
    expect(inKachel('noc-svc-wetter', 'Windmesser seit 40 min still'), findsOneWidget);
  });

  testWidgets('NOC: Dienstwacht zeigt die offenen Befunde je Host; ohne Befunde fehlt der Block', (t) async {
    final a = await zeigen(t);
    final wacht = find.byKey(const ValueKey('noc-wacht'));
    expect(find.descendant(of: wacht, matching: find.text('3 in 2 · 2 seit 24 h')), findsOneWidget);
    expect(find.descendant(of: wacht, matching: find.text('fe-www')), findsOneWidget);
    expect(find.descendant(of: wacht, matching: find.text('pbx')), findsOneWidget);
    expect(find.textContaining('nginx.service ausgefallen 2 h', findRichText: true), findsOneWidget);
    expect(find.textContaining('certbot.timer steht 30 min', findRichText: true), findsOneWidget);
    expect(find.textContaining('asterisk.service ausgefallen 3 T', findRichText: true), findsOneWidget);

    a.tk.nocDashboard['dienst_wacht'] = <Map<String, dynamic>>[];
    (a.tk.nocDashboard['counts'] as Map)['dienst_befunde'] = 0;
    await t.tap(find.text('↻ JETZT'));
    await t.pumpAndSettle();
    expect(wacht, findsNothing);
    expect(lampe(t, 'noc-svc-wacht'), NocLampe.gruen);
    expect(inKachel('noc-svc-wacht', '0'), findsOneWidget);
  });

  testWidgets('NOC: Mail-Kacheln – Kontingent, Relays, Anschluesse, Top-Sender, Pending, Subsysteme', (t) async {
    await zeigen(t);
    expect(inKachel('noc-outbound', 'VERSAND · 2026-12'), findsOneWidget);
    expect(inKachel('noc-outbound', '812'), findsOneWidget);
    expect(inKachel('noc-outbound', '/ 1000 frei'), findsOneWidget);
    expect(inKachel('noc-outbound', '81.2%'), findsOneWidget);
    expect(inKachel('noc-outbound', 'KNAPP'), findsOneWidget);
    expect(inKachel('noc-outbound', 'laut SMTP2GO · Zyklus 2026-12-01 bis 2026-12-31'), findsOneWidget);
    expect(inKachel('noc-relays', '3'), findsOneWidget);
    expect(inKachel('noc-relays', '2 vom Rosenweg verwaltet · 1 über Smarthost'), findsOneWidget);
    // die Liste aus UniFi zählt, nicht die Zahl aus dem Dashboard (14)
    expect(inKachel('noc-anschluesse', '3'), findsOneWidget);
    expect(inKachel('noc-anschluesse', '9'), findsOneWidget);
    expect(inKachel('noc-anschluesse', 'RW9-1.OG LINKS'), findsOneWidget);
    expect(inKachel('noc-anschluesse', 'RW13-HOBBYRAUM'), findsOneWidget);
    expect(inKachel('noc-anschluesse', '4 VPN verbunden · 1 warten · 1 von 3 aktiv · 1 fehlerhaft · 1 ohne MAC-Bindung'), findsOneWidget);
    expect(inKachel('noc-top', '2 Domains'), findsOneWidget);
    expect(inKachel('noc-top', 'rosenweg9.ch'), findsOneWidget);
    expect(inKachel('noc-top', '600'), findsOneWidget);
    expect(inKachel('noc-top', 'beispiel.example'), findsOneWidget);
    expect(inKachel('noc-pending', '3'), findsOneWidget);
    expect(inKachel('noc-pending', '2 Mailbox-Anträge'), findsOneWidget);
    expect(inKachel('noc-pending', '1 Anträge für eigene Netze'), findsOneWidget);
    expect(find.text(':25 → PMG (Eingang)'), findsOneWidget);
    for (final s in ['WAN', 'WLAN', 'LAN', 'RTR-MUSTER', 'FE-ISP', 'MAILCOW']) {
      expect(inKachel('noc-subsysteme', s), findsOneWidget, reason: s);
    }
    final pillen = t.widgetList<NocPille>(find.descendant(of: find.byKey(const ValueKey('noc-subsysteme')), matching: find.byType(NocPille))).toList();
    expect(pillen.map((p) => p.punkt.lampe), [NocLampe.gruen, NocLampe.gelb, NocLampe.gruen, NocLampe.gruen, NocLampe.rot, NocLampe.gruen]);
    expect(pillen[3].punkt.titel, 'CT 301 · VLAN 1203');
  });

  testWidgets('NOC: UniFi – Geraete, Clients, WAN mit Durchsatz, WLANs, Top-APs', (t) async {
    await zeigen(t);
    expect(find.text('UNIFI · STANDORT «DEFAULT»'), findsOneWidget);
    expect(find.text('· 203.0.113.5'), findsOneWidget);
    expect(inKachel('noc-geraete', '13'), findsOneWidget);
    expect(inKachel('noc-geraete', '/ 14'), findsOneWidget);
    expect(inKachel('noc-geraete', '6/6 APs · 6/7 Switches · 1/1 GW'), findsOneWidget);
    expect(inKachel('noc-clients', '87'), findsOneWidget);
    expect(inKachel('noc-clients', '61 WLAN · 26 Kabel · 4 Gast'), findsOneWidget);
    expect(inKachel('noc-wan', 'LÄUFT'), findsOneWidget);
    expect(inKachel('noc-wan', 'UDM Pro'), findsOneWidget);
    expect(inKachel('noc-wan', '12.3 Mbps'), findsOneWidget);
    expect(inKachel('noc-wan', '2.00 Mbps'), findsOneWidget);
    expect(inKachel('noc-wan', 'läuft seit 3d 05:12'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-wan-verlauf')), findsOneWidget);
    expect(inKachel('noc-wlans', '5'), findsOneWidget);
    expect(inKachel('noc-wlans', '/ 7 insgesamt'), findsOneWidget);
    expect(inKachel('noc-aps', '2 Access Points'), findsOneWidget);
    expect(inKachel('noc-aps', 'AP-RW9-EG'), findsOneWidget);
    expect(inKachel('noc-aps', '21 Geräte'), findsOneWidget);
  });

  testWidgets('NOC: UniFi nicht erreichbar und WAN unten werden gezeigt', (t) async {
    await zeigen(t, vorher: (a) {
      a.tk.nocUnifi['reachable'] = false;
      a.tk.nocUnifi['error'] = 'timeout';
      (a.tk.nocUnifi['wan'] as Map)['up'] = false;
    });
    expect(find.text('UDM nicht erreichbar · timeout'), findsOneWidget);
    expect(inKachel('noc-wan', 'AUSFALL'), findsOneWidget);
  });

  testWidgets('NOC: laedt von selbst alle 30 Sekunden neu', (t) async {
    final a = await zeigen(t);
    expect(abrufe(a, '/api/isp/noc/dashboard'), 1);
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(abrufe(a, '/api/isp/noc/dashboard'), 2);
    expect(abrufe(a, '/api/isp/noc/unifi'), 2);
    // nach dem Wechsel des Reiters laufen keine Abrufe mehr
    await t.ensureVisible(find.text('Erschliessung'));
    await t.pumpAndSettle();
    await t.tap(find.text('Erschliessung'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 65));
    await t.pumpAndSettle();
    expect(abrufe(a, '/api/isp/noc/dashboard'), 2);
    expect(find.text('NETZ · BETRIEB · LAGEBILD'), findsNothing);
  });

  testWidgets('NOC: Rolle entzogen – 403 als Hinweis im Lagebild, «NOW» laedt wieder', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.nocVerboten = true);
    expect(find.textContaining('Keine Berechtigung: Das Lagebild ist nur für Technik und Präsident.'), findsOneWidget);
    expect(inKachel('noc-outbound', '812'), findsNothing);
    expect(lampe(t, 'noc-svc-wetter'), NocLampe.rot);
    a.tk.nocVerboten = false;
    await t.tap(find.text('↻ JETZT'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('noc-fehler')), findsNothing);
    expect(inKachel('noc-outbound', '812'), findsOneWidget);
  });

  testWidgets('Praesident: sieht das Lagebild wie die Technik', (t) async {
    await zeigen(t, technik: false, praesident: true);
    expect(inKachel('noc-outbound', '812'), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage des Lagebilds', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Lagebild (NOC)'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad.startsWith('/api/isp/noc/')), isEmpty);
  });
}
