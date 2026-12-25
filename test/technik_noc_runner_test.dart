// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten_technik_noc.dart';
import 'package:rosenweg_internet/daten_technik_noc_runner.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/technik_noc.dart';

/// NOC-Lagebild, Teil 3b: Runner (GitHub Actions) und die Unterseite «Actions-Läufe».
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  final geoeffnet = <Uri>[];
  setUp(geoeffnet.clear);

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = const Size(800, 14000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    final dienste = Dienste(
      vpn: SpeicherVpnSpeicher(),
      oeffnen: (u) async {
        geoeffnet.add(u);
        return true;
      },
    );
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: dienste)));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Lagebild (NOC)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lagebild (NOC)'));
    await t.pumpAndSettle();
    return a;
  }

  Future<void> alleLaeufe(WidgetTester t) async {
    await t.tap(find.text('alle Läufe →'));
    await t.pumpAndSettle();
  }

  Finder inKey(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
  Finder inKeyMit(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining(text));
  NocLampe lampe(WidgetTester t, String key) => t.widget<NocLed>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(NocLed)).first).lampe;

  test('Dauer, Speicher und Uhrzeit wie im Web', () {
    expect(nocDauer(null), '—');
    expect(nocDauer(89), '89 s');
    expect(nocDauer(90), '2 min');
    expect(nocDauerLang(null), '—');
    expect(nocDauerLang(-5), '0 s');
    expect(nocDauerLang(600), '10 min');
    expect(nocDauerLang(7500), '2 h 05');
    expect(nocDauerLang(4 * 86400), '4 T');
    expect(nocMb(null), '—');
    expect(nocMb(536870912), '512 MB');
    expect(nocMb(3758096384), '3.5 GB');
    expect(nocUhr(null), '');
    expect(nocUhr('kein Datum'), '');
  });

  test('ohne Live-Stand zählen die offenen Läufe als GitHub-Jobs ohne Angaben', () {
    final r = NocRunner({
      'ampel': 'gruen',
      'offen': [
        {'status': 'in_progress', 'github': 2, 'mac': 1},
      ],
    });
    expect(r.githubStand, 'ohne Live-Stand');
    expect(r.github.length, 20);
    expect(r.github.where((k) => k.karte.zeit == 'Job').length, 3);
    expect(r.githubKopf, 'GitHub-Runner · 3/20 belegt');
    expect(r.kopf, '');
    expect(r.warteschlangeKopf, 'Warteschlange eigene Runner');
    expect(r.offen.single.text, 'in_progress');
    expect(r.fuss.single, 'Wächter: —');
  });

  test('Actions ohne Bericht: Striche statt Zahlen', () {
    final a = NocActions(const {});
    expect(a.stand, 'kein Bericht');
    expect(a.lampe, NocLampe.grau);
    expect(a.laufend, '—');
    expect(a.wartend, '—');
    expect(a.wartendLeise, 'nichts wartet');
    expect(a.releaseZahl, '—');
    expect(a.releaseLeise, 'kein Stand vom Wächter');
    expect(a.hatRelease, isFalse);
    expect(a.laeuft(DateTime.now()), isEmpty);
    expect(a.fuss, '');
  });

  testWidgets('Runner-Block: eigene Runner, GitHub-Runner, Wächter, Warteschlange und offene Läufe', (t) async {
    await zeigen(t);
    expect(lampe(t, 'noc-runner'), NocLampe.gelb);
    expect(inKey('noc-runner', 'RUNNER · GITHUB ACTIONS'), findsOneWidget);
    expect(inKey('noc-runner', '· 2 Job(s) warten'), findsOneWidget);
    expect(inKey('noc-runner', 'win-runner offline'), findsOneWidget);

    expect(inKey('noc-runner-0', 'linux-1'), findsOneWidget);
    expect(inKey('noc-runner-0', 'Job'), findsOneWidget);
    expect(inKey('noc-runner-0', 'linux · pve2 · 140 · erreichbar'), findsOneWidget);
    expect(inKey('noc-runner-0', 'rosenweg-isp · app · linux'), findsOneWidget);
    expect(inKey('noc-runner-0', 'main · PR #45'), findsOneWidget);
    expect(inKey('noc-runner-0', '40 % · noch ~6 min · 4 min'), findsOneWidget);
    expect(inKey('noc-runner-0', 'Schritt 4/9: Tests'), findsOneWidget);
    expect(inKey('noc-runner-0', 'Runner: CPU 35 % · RAM 512 MB'), findsOneWidget);
    expect(t.widget<LinearProgressIndicator>(find.descendant(of: find.byKey(const ValueKey('noc-runner-0')), matching: find.byType(LinearProgressIndicator))).value, 0.4);
    expect(inKey('noc-runner-1', 'win-1'), findsOneWidget);
    expect(inKey('noc-runner-1', 'aus'), findsOneWidget);
    expect(inKey('noc-runner-1', 'windows · pve3 · 142 · nicht erreichbar'), findsOneWidget);
    expect(inKey('noc-runner-1', 'CPU 50 % · RAM 4.0 GB/8.0 GB'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('noc-runner-1')), matching: find.byType(LinearProgressIndicator)), findsNothing);

    expect(find.text('GITHUB-RUNNER · 1/20 BELEGT · 1 WARTEND (ÄLTESTER 4 MIN)'), findsOneWidget);
    expect(inKey('noc-runner', 'live'), findsOneWidget);
    expect(inKey('noc-github-0', 'macOS'), findsOneWidget);
    expect(inKey('noc-github-0', '10 min'), findsOneWidget);
    expect(inKey('noc-github-0', 'phone · app'), findsOneWidget);
    expect(inKey('noc-github-0', 'ios'), findsOneWidget);
    expect(inKey('noc-github-19', 'frei'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-github-20')), findsNothing);

    expect(inKeyMit('noc-runner', 'Wächter: läuft ('), findsOneWidget);
    expect(inKeyMit('noc-runner', ' · zuletzt: win-runner gestartet'), findsOneWidget);
    expect(inKey('noc-runner', 'STAU: 2 Jobs warten länger als 15 Min (insgesamt 3, ältester 20 Min)'), findsOneWidget);
    expect(inKey('noc-runner', 'Release-Warteschlange: läuft: isp v0.20.0 · wartend: — · letzte: phone v1.2.0 ok'), findsOneWidget);
    expect(inKey('noc-runner', 'CT 140 (pve2): Last 1.5/8, RAM 4.0 GB/8.0 GB'), findsOneWidget);

    expect(inKey('noc-runner-warten', 'WARTESCHLANGE EIGENE RUNNER · 2'), findsOneWidget);
    expect(inKey('noc-runner-warten', 'basis · paket · test PR #12'), findsOneWidget);
    expect(inKey('noc-runner-warten', '2 min'), findsOneWidget);
    expect(inKey('noc-runner-letzte', 'LETZTE JOBS'), findsOneWidget);
    expect(inKey('noc-runner-letzte', 'linux-1 · isp · app · linux main'), findsOneWidget);
    expect(inKey('noc-runner-letzte', 'ok'), findsOneWidget);
    expect(inKey('noc-runner-letzte', '8 min'), findsOneWidget);

    expect(inKey('noc-runner-offen', 'ACTIONS · OFFENE LÄUFE'), findsOneWidget);
    expect(inKey('noc-runner-offen', '9'), findsOneWidget);
    expect(inKey('noc-runner-offen', '1 laufend · 8 wartend · Jobs 1 eigen, 0 GitHub, 0 macOS · 9 wartend'), findsOneWidget);
    expect(inKey('noc-runner-offen', 'isp · app #45'), findsOneWidget);
    expect(inKey('noc-runner-offen', '1 eigen · 1/4 · 5 min'), findsOneWidget);
    expect(inKey('noc-runner-offen', 'basis · paket (zweig-7)'), findsOneWidget);
    expect(inKey('noc-runner-offen', 'basis · paket (zweig-8)'), findsNothing);
    expect(inKey('noc-runner-offen', '… und 1 weitere'), findsOneWidget);
  });

  testWidgets('Runner-Block: ein Tipp auf einen laufenden Job öffnet den Lauf auf GitHub', (t) async {
    await zeigen(t);
    await t.tap(find.byKey(const ValueKey('noc-runner-0')));
    await t.pumpAndSettle();
    expect(geoeffnet, [Uri.parse('https://github.com/Rosenweg/rosenweg-isp/actions/runs/101')]);
    await t.tap(find.byKey(const ValueKey('noc-runner-1')));
    await t.pumpAndSettle();
    expect(geoeffnet.length, 1);
  });

  testWidgets('Runner-Block: Ausfall und 403 stehen im Kopf, die Lampe wird rot', (t) async {
    await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/noc/runner'] = (status: 500, json: {'error': 'Runner-Bericht nicht lesbar'}));
    expect(lampe(t, 'noc-runner'), NocLampe.rot);
    expect(inKeyMit('noc-runner', 'Runner: '), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-runner-0')), findsNothing);
    expect(find.text('alle Läufe →'), findsNothing);
  });

  testWidgets('Runner-Block: der Server lehnt ab (403) – nichts wird gezeigt', (t) async {
    await zeigen(t, vorher: (a) => a.tk.nocVerboten = true);
    expect(lampe(t, 'noc-runner'), NocLampe.rot);
    expect(inKeyMit('noc-runner', 'Runner: '), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-runner-0')), findsNothing);
  });

  testWidgets('Runner-Block: noch kein Bericht', (t) async {
    await zeigen(t, vorher: (a) {
      a.tk.nocRunner
        ..['runner'] = <Object>[]
        ..['warteschlange'] = <Object>[]
        ..['letzte_jobs'] = <Object>[]
        ..['offen'] = <Object>[]
        ..remove('github');
    });
    expect(inKey('noc-runner', 'noch kein Bericht'), findsOneWidget);
    expect(inKey('noc-runner-warten', 'nichts wartet'), findsOneWidget);
    expect(inKey('noc-runner-letzte', 'noch keine'), findsOneWidget);
    expect(inKey('noc-runner', 'ohne Live-Stand'), findsOneWidget);
    expect(inKey('noc-runner-offen', '0'), findsOneWidget);
  });

  testWidgets('Actions-Läufe: Kacheln, Listen, Release-Warteschlange und zurück', (t) async {
    await zeigen(t);
    await alleLaeufe(t);
    expect(find.byKey(const ValueKey('noc-runner')), findsNothing);
    expect(find.text('Laufende und wartende Läufe'), findsOneWidget);
    expect(lampe(t, 'noc-actions-led'), NocLampe.gruen);
    expect(inKeyMit('noc-actions-stand', 'Stand '), findsOneWidget);
    expect(inKeyMit('noc-actions-stand', ' · Wächter läuft'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-actions-fehler')), findsNothing);

    expect(inKey('noc-actions-laufend', '1'), findsOneWidget);
    expect(inKey('noc-actions-laufend', '3 offene Läufe'), findsOneWidget);
    expect(inKey('noc-actions-wartend', '2'), findsOneWidget);
    expect(inKey('noc-actions-wartend', '1 in Warteschlange · 1 wartet auf Freigabe'), findsOneWidget);
    expect(inKey('noc-actions-jobs', '2'), findsOneWidget);
    expect(inKey('noc-actions-jobs', '1 eigen · 1 GitHub · 0 macOS · 2 Jobs wartend'), findsOneWidget);
    expect(inKey('noc-actions-release', '1 / 1'), findsOneWidget);
    expect(inKey('noc-actions-release', 'läuft / wartend · 1 übersprungen'), findsOneWidget);
    expect(find.text('2 Repos nicht lesbar'), findsOneWidget);

    expect(inKey('noc-lauf-0', 'isp · app ↗'), findsOneWidget);
    expect(inKey('noc-lauf-0', '5 min'), findsOneWidget);
    expect(inKey('noc-lauf-0', 'PR #45 · claude/isp-welle8d-mail · PR · Versuch 2'), findsOneWidget);
    expect(inKey('noc-lauf-0', 'läuft'), findsOneWidget);
    expect(inKey('noc-lauf-0', '1/4 fertig · 1 eigen, 1 GitHub'), findsOneWidget);
    expect(inKey('noc-lauf-0', 'EIGEN'), findsOneWidget);
    expect(inKey('noc-lauf-0', 'GITHUB'), findsOneWidget);
    expect(inKey('noc-wartet-0', 'phone · release'), findsOneWidget);
    // die Wartezeit zählt mit der Uhr weiter: 60 s plus die Zeit seit dem Bericht
    expect(find.descendant(of: find.byKey(const ValueKey('noc-wartet-0')), matching: find.textContaining(RegExp(r'^[67]\d s$'))), findsOneWidget);
    expect(inKey('noc-wartet-0', 'main · Push'), findsOneWidget);
    expect(inKey('noc-wartet-0', 'in Warteschlange'), findsOneWidget);
    expect(inKey('noc-wartet-0', 'keine Jobs'), findsOneWidget);
    expect(inKey('noc-wartet-1', 'basis · paket'), findsOneWidget);
    expect(inKey('noc-wartet-1', '2 h 00'), findsOneWidget);
    expect(inKey('noc-wartet-1', 'main · von Hand / Wächter'), findsOneWidget);
    expect(inKey('noc-wartet-1', 'wartet auf Freigabe'), findsOneWidget);
    expect(inKey('noc-wartet-1', '0/2 fertig · 1 wartend'), findsOneWidget);
    expect(inKey('noc-wartet-1', 'MACOS'), findsOneWidget);

    expect(find.text('aktiv · höchstens 1 gleichzeitig'), findsOneWidget);
    expect(inKey('noc-release-laeuft', 'isp v0.20.0 (2. Versuch) ↗'), findsOneWidget);
    expect(inKey('noc-release-laeuft', 'seit —'), findsOneWidget);
    expect(inKey('noc-release-laeuft', '1. phone v1.2.0'), findsOneWidget);
    expect(inKey('noc-release-laeuft', 'fällig seit —'), findsOneWidget);
    expect(inKey('noc-release-zuletzt', 'basis v0.21.0'), findsOneWidget);
    expect(inKey('noc-release-zuletzt', 'ok'), findsOneWidget);
    expect(inKey('noc-release-zuletzt', 'tv v0.3.0'), findsOneWidget);
    expect(inKey('noc-release-zuletzt', 'zweimal fehlgeschlagen'), findsOneWidget);
    expect(inKey('noc-release-zuletzt', 'tv v0.3.0 von Hand neu starten'), findsOneWidget);
    expect(find.textContaining(' · Seite aktualisiert alle 30 s · STAU: 2 Jobs warten länger als 15 Min'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('noc-lauf-0')));
    await t.pumpAndSettle();
    expect(geoeffnet, [Uri.parse('https://github.com/Rosenweg/rosenweg-isp/actions/runs/101')]);

    await t.tap(find.text('← Lagebild'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('noc-actions')), findsNothing);
    expect(find.byKey(const ValueKey('noc-runner')), findsOneWidget);
  });

  testWidgets('Actions-Läufe: der Filter sucht in Repo, Workflow, Branch und Status', (t) async {
    await zeigen(t);
    await alleLaeufe(t);
    await t.enterText(find.byKey(const ValueKey('noc-actions-filter')), 'Phone');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('noc-lauf-0')), findsNothing);
    expect(find.text('nichts läuft'), findsOneWidget);
    expect(find.text('0 von 1'), findsOneWidget);
    expect(inKey('noc-wartet-0', 'phone · release'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-wartet-1')), findsNothing);
    expect(find.text('1 von 2'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('noc-actions-filter')), '#45');
    await t.pumpAndSettle();
    expect(inKey('noc-lauf-0', 'isp · app ↗'), findsOneWidget);
    expect(find.text('nichts wartet'), findsOneWidget);
  });

  testWidgets('Actions-Läufe: ohne Release-Stand und ohne Läufe', (t) async {
    final a = await zeigen(t);
    a.tk.nocActions
      ..remove('release')
      ..['laufend'] = <Object>[]
      ..['wartend'] = <Object>[];
    await alleLaeufe(t);
    expect(find.text('nichts läuft'), findsOneWidget);
    expect(find.text('nichts wartet'), findsOneWidget);
    expect(find.text('Der Wächter meldet keine Release-Warteschlange.'), findsOneWidget);
    expect(inKey('noc-actions-release', '—'), findsOneWidget);
    expect(inKey('noc-actions-release', 'kein Stand vom Wächter'), findsOneWidget);
    expect(find.byKey(const ValueKey('noc-release-laeuft')), findsNothing);
  });

  testWidgets('Wandbild: 5-Sekunden-Takt, grössere Schrift und Weltzeit; zurück zum Lagebild', (t) async {
    final a = await zeigen(t);
    double schrift() => MediaQuery.of(t.element(find.byKey(const ValueKey('noc-gesamt')))).textScaler.scale(100);
    expect(find.text('lädt alle 30 s neu'), findsOneWidget);
    expect(find.textContaining('UTC '), findsNothing);
    expect(schrift(), 100);
    final vorher = a.anfragen.where((x) => x.pfad == '/api/isp/noc/dashboard').length;

    await t.tap(find.text('Wandbild'));
    await t.pumpAndSettle();
    expect(find.text('lädt alle 5 s neu'), findsOneWidget);
    expect(find.textContaining('  ·  UTC '), findsOneWidget);
    expect(schrift(), 125);
    expect(find.byKey(const ValueKey('noc-runner-0')), findsOneWidget);
    // alle 5 Sekunden neu
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(a.anfragen.where((x) => x.pfad == '/api/isp/noc/dashboard').length, vorher + 2);

    await t.tap(find.text('Wandbild aus'));
    await t.pumpAndSettle();
    expect(find.text('lädt alle 30 s neu'), findsOneWidget);
    expect(find.textContaining('UTC '), findsNothing);
    expect(schrift(), 100);
  });

  testWidgets('Actions-Läufe: 403 wird als «Kein Zugang» gezeigt', (t) async {
    final a = await zeigen(t);
    a.erzwungen['GET /api/isp/noc/actions'] = (status: 403, json: {'error': 'Nur für Technik oder Präsident'});
    await alleLaeufe(t);
    expect(inKey('noc-actions-fehler', 'Kein Zugang: nur für Technik und Präsident.'), findsOneWidget);
    expect(lampe(t, 'noc-actions-led'), NocLampe.rot);
    expect(find.byKey(const ValueKey('noc-lauf-0')), findsNothing);
    expect(inKey('noc-actions-stand', 'lade…'), findsOneWidget);
  });

  testWidgets('Actions-Läufe: ein Ausfall steht in der Fehlerbox, «Aktualisieren» lädt neu', (t) async {
    final a = await zeigen(t);
    a.erzwungen['GET /api/isp/noc/actions'] = (status: 500, json: {'error': 'Bericht nicht lesbar'});
    await alleLaeufe(t);
    expect(inKeyMit('noc-actions-fehler', 'Die Actions-Läufe liessen sich nicht lesen ('), findsOneWidget);
    await t.tap(find.text('Aktualisieren'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('noc-actions-fehler')), findsNothing);
    expect(inKey('noc-lauf-0', 'isp · app ↗'), findsOneWidget);
  });
}
