// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

/// Die Rechte der Person (`/api/auth/me`) entscheiden, ob der Bereich «Technik» erscheint. Sie laden
/// nach dem Start, nach einem Fehler von selbst wieder und beim Zurückkehren in die App neu.
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> starten(WidgetTester t, {required bool technik, void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = technik;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    vorher?.call(a);
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher(), oeffnen: (u) async => true))));
    await t.pumpAndSettle();
    return a;
  }

  /// App in den Hintergrund und zurück – in der Reihenfolge, die Flutter zulässt
  /// (resumed › inactive › hidden › paused und denselben Weg zurück).
  Future<void> wegUndZurueck(WidgetTester t) async {
    for (final z in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(z);
      await t.pump();
    }
  }

  final reiter = find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik'));
  int abrufe(Attrappe a) => a.anfragen.where((x) => x.pfad == '/api/auth/me').length;

  testWidgets('Rechte nicht ladbar: Hinweis statt Schweigen, neuer Versuch von selbst – dann erscheint «Technik»', (t) async {
    final a = await starten(t, technik: true, vorher: (a) => a.erzwungen['GET /api/auth/me'] = (status: 503, json: null));
    expect(reiter, findsNothing);
    expect(find.textContaining('Deine Berechtigungen liessen sich nicht laden'), findsOneWidget);
    final vorher = abrufe(a);

    // nach 5 Sekunden der nächste Versuch – ohne Zutun
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(abrufe(a), greaterThan(vorher));
    expect(reiter, findsOneWidget);
  });

  testWidgets('Rechte mehrmals nicht ladbar: der Hinweis kommt nur einmal, die Versuche gehen weiter', (t) async {
    final a = await starten(t, technik: true, vorher: (a) => a.erzwungen['GET /api/auth/me'] = (status: 503, json: null));
    expect(find.textContaining('Deine Berechtigungen liessen sich nicht laden'), findsOneWidget);
    // auch der zweite Versuch scheitert
    a.erzwungen['GET /api/auth/me'] = (status: 503, json: null);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(reiter, findsNothing);
    // die erste Meldung ist inzwischen weg, eine zweite gab es nicht
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
    expect(find.textContaining('Deine Berechtigungen liessen sich nicht laden'), findsNothing);
    // dritter Versuch nach weiteren 15 Sekunden gelingt
    await t.pump(const Duration(seconds: 15));
    await t.pumpAndSettle();
    expect(reiter, findsOneWidget);
  });

  testWidgets('Zurück in der App: Rechte werden aufgefrischt – «Technik» erscheint ohne Neustart', (t) async {
    final a = await starten(t, technik: false);
    expect(reiter, findsNothing);
    final vorher = abrufe(a);

    // inzwischen darf die Anmeldung mehr (z. B. der Server gibt die Gruppe Technik jetzt mit)
    a.technik = true;
    await wegUndZurueck(t);
    await t.pumpAndSettle();
    expect(abrufe(a), greaterThan(vorher));
    expect(reiter, findsOneWidget);
  });

  testWidgets('Auffrischen scheitert: der bisherige Stand bleibt, kein Hinweis – «Technik» bleibt stehen', (t) async {
    final a = await starten(t, technik: true);
    expect(reiter, findsOneWidget);
    a.erzwungen['GET /api/auth/me'] = (status: 503, json: null);
    await wegUndZurueck(t);
    await t.pumpAndSettle();
    expect(reiter, findsOneWidget);
    expect(find.textContaining('Deine Berechtigungen liessen sich nicht laden'), findsNothing);
    // auch nach dem nächsten Versuch steht der Bereich
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(reiter, findsOneWidget);
  });
}
