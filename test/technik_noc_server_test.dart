// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten_technik_noc.dart';
import 'package:rosenweg_internet/daten_technik_noc_server.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/technik_noc.dart';

/// NOC-Lagebild, Teil 3a: Server – Proxmox-Cluster und Backup-Server (PBS).
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = const Size(800, 14000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher(), oeffnen: (u) async => true))));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Lagebild (NOC)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lagebild (NOC)'));
    await t.pumpAndSettle();
    return a;
  }

  Finder inKey(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
  NocLampe lampe(WidgetTester t, String key) => t.widget<NocLed>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(NocLed)).first).lampe;
  Map<String, dynamic> teil(String name) => (Attrappe().tk.nocServer[name] as Map).cast<String, dynamic>();

  test('Groessen und Stunden wie im Web', () {
    expect(nocBytes(null), '—');
    expect(nocBytes(512), '512 B');
    expect(nocBytes(1500000000), '1.5 GB');
    expect(nocBytes(128000000000), '128 GB');
    expect(nocBytes(10000000000000), '10.0 TB');
    expect(nocStunden(null), '—');
    expect(nocStunden(36), '36 h');
    expect(nocStunden(72), '3 T');
  });

  test('Proxmox: Kopf mit Quorum, je Knoten eine Kachel, dann Ceph, SSD, HA, Gaeste', () {
    final p = nocPve(teil('pve'));
    expect(p.lampe, NocLampe.gelb);
    expect(p.kopf, '· Quorum OK · 2/3 Knoten · HA-Master pve1');
    expect(p.kacheln.map((k) => k.titel), ['pve1', 'pve2', 'pve3', 'Ceph', 'SSD-Abnutzung (SMART „Percentage Used“)', 'HA', 'Gäste']);

    final pve1 = p.kacheln[0];
    expect(pve1.rechts, 'in Betrieb');
    expect(pve1.balken.map((b) => '${b.name} ${b.wert} ${b.lampe.name}'), ['CPU 12 % gruen', 'RAM 64 % von 128 GB gruen']);
    expect(pve1.leise, ['Last 1.4 / 16 · läuft seit 3d 05:12', 'HA active · 21/24 Gäste']);
    final pve2 = p.kacheln[1];
    expect(pve2.rechts, 'RAM 93 %');
    expect(pve2.balken[1].lampe, NocLampe.gelb);
    expect(pve2.leise.first, 'Last 6.2 / 8 · läuft seit 00:07');
    final pve3 = p.kacheln[2];
    expect(pve3.rechts, 'NICHT ERREICHBAR');
    expect(pve3.gross, 'AUSFALL');
    expect(pve3.balken, isEmpty);

    final ceph = p.kacheln[3];
    expect(ceph.gross, 'WARN');
    expect(ceph.leise, ['OSD 5/6 in Betrieb · 41 % belegt (4.1 TB / 10.0 TB)']);
    expect(ceph.etiketten, [(text: '1 osds down', stufe: 'gelb'), (text: 'POOL_NO_REDUNDANCY · stumm', stufe: 'stumm')]);

    final ssd = p.kacheln[4];
    expect(ssd.breit, isTrue);
    expect(ssd.balken.map((b) => '${b.name} | ${b.wert} | ${b.lampe.name}'), ['pve1 · nvme0n1 · osd.0 | 12 % | gruen', 'pve2 · sda | 83 % | gelb', 'pve2 · sdb | SMART! | rot']);
    expect(ssd.balken[1].titel, 'Beispiel SSD 500GB · über 80 % verbraucht');

    final ha = p.kacheln[5];
    expect('${ha.gross} ${ha.grossZusatz}', '11 / 12 started');
    expect(ha.leise, ['Master pve1 · 1 wandern']);
    expect(ha.etiketten, [(text: 'ct:128 error', stufe: 'rot')]);
    expect(ha.hinweis, '1 Dienst im Fehler');

    final gaeste = p.kacheln[6];
    expect('${gaeste.gross} ${gaeste.grossZusatz}', '30 / 33 laufen');
    expect(gaeste.leise, ['Autostart, aber aus:']);
    expect(gaeste.etiketten, [(text: '142 win-runner', stufe: 'gelb')]);
  });

  test('PBS: Datastore, Sicherungen je Gast mit der Schwelle des Servers, Jobs, Fehlschlaege', () {
    final b = nocPbs(teil('pbs'), sicherungStunden: 30);
    expect(b.kacheln.map((k) => k.titel), ['Datenspeicher haupt', 'Sicherungen je Gast', 'Jobs · GC · Prüfung · Aufräumen', 'Fehlgeschlagen · 24 h']);
    final ds = b.kacheln[0];
    expect(ds.gross, '82%');
    expect(ds.balken.single.name, '3.3 TB von 4.0 TB');
    expect(ds.leise, ['voll in ~120 Tagen']);
    final si = b.kacheln[1];
    expect('${si.gross} ${si.grossZusatz}', '31 Gäste · jüngste 3 h');
    expect(si.leise, ['1 älter als 30 h · 1 ohne Sicherung', 'ohne: win-runner']);
    expect(si.etiketten, [(text: 'ct/140 runner · 52 h', stufe: 'gelb')]);
    final jobs = b.kacheln[2];
    expect(jobs.lampe, NocLampe.gelb);
    expect(jobs.punkte.map((p) => p.text), ['GC', 'Prüfung archiv']);
    expect(jobs.punkte[0].titel, startsWith('ok · zuletzt '));
    expect(jobs.punkte[1].titel, 'überfällig');
    final f = b.kacheln[3];
    expect(f.gross, '1');
    expect(f.lampe, NocLampe.gelb);
    expect(f.leise.single, startsWith('backup ct/140 · '));
    expect(f.leise.single, endsWith(' · connection timed out while reading the c'));
    // ohne Angabe gilt 36 h
    expect(nocPbs(teil('pbs')).kacheln[1].leise.first, startsWith('1 älter als 36 h'));
  });

  test('Nicht eingerichtet und nicht lesbar werden gesagt', () {
    final b = nocPbs(const {'eingerichtet': false, 'fehlt': ['PBS_HOST', 'PBS_TOKEN']});
    expect(b.lampe, NocLampe.grau);
    expect(b.kacheln.single.titel, 'nicht eingerichtet');
    expect(b.kacheln.single.leise, ['In /opt/rosenweg-core/.env fehlt: PBS_HOST, PBS_TOKEN']);
    final p = nocPve(const {'ampel': 'rot', 'fehler': '401 vom Cluster'});
    expect(p.lampe, NocLampe.rot);
    expect(p.kacheln.single.titel, 'Proxmox nicht lesbar');
    expect(p.kacheln.single.leise, ['401 vom Cluster']);
  });

  testWidgets('Server im Lagebild: Proxmox und PBS mit Lampen, Kopf und Kacheln', (t) async {
    final a = await zeigen(t);
    expect(a.anfragen.where((x) => x.pfad == '/api/isp/noc/server'), hasLength(1));
    expect(lampe(t, 'noc-pve'), NocLampe.gelb);
    expect(inKey('noc-pve', 'SERVER · PROXMOX-CLUSTER'), findsOneWidget);
    expect(inKey('noc-pve', '· Quorum OK · 2/3 Knoten · HA-Master pve1'), findsOneWidget);
    expect(inKey('noc-pve-0', 'PVE1'), findsOneWidget);
    expect(inKey('noc-pve-0', '64 % von 128 GB'), findsOneWidget);
    expect(inKey('noc-pve-2', 'NICHT ERREICHBAR'), findsOneWidget);
    expect(inKey('noc-pve-2', 'AUSFALL'), findsOneWidget);
    expect(inKey('noc-pve-3', 'WARN'), findsOneWidget);
    expect(inKey('noc-pve-3', 'POOL_NO_REDUNDANCY · STUMM'), findsOneWidget);
    expect(inKey('noc-pve-4', 'SMART!'), findsOneWidget);
    expect(inKey('noc-pve-5', 'CT:128 ERROR'), findsOneWidget);
    expect(inKey('noc-pve-6', '142 WIN-RUNNER'), findsOneWidget);
    expect(lampe(t, 'noc-pbs'), NocLampe.gelb);
    expect(inKey('noc-pbs', 'BACKUP-SERVER · PBS'), findsOneWidget);
    expect(inKey('noc-pbs-0', '82%'), findsOneWidget);
    expect(inKey('noc-pbs-1', '1 älter als 30 h · 1 ohne Sicherung'), findsOneWidget);
    expect(inKey('noc-pbs-2', 'PRÜFUNG ARCHIV'), findsOneWidget);
    expect(inKey('noc-pbs-3', '1'), findsOneWidget);
  });

  testWidgets('Server nicht lesbar: rote Lampe und Fehler am Block; «NOW» laedt wieder', (t) async {
    await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/noc/server'] = (status: 500, json: {'error': 'Server nicht lesbar'}));
    expect(lampe(t, 'noc-pve'), NocLampe.rot);
    expect(find.descendant(of: find.byKey(const ValueKey('noc-pve')), matching: find.textContaining('Server: ')), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-pve-0')), findsNothing);
    await t.ensureVisible(find.text('↻ JETZT'));
    await t.pumpAndSettle();
    await t.tap(find.text('↻ JETZT'));
    await t.pumpAndSettle();
    expect(inKey('noc-pve-0', 'PVE1'), findsOneWidget);
  });
}
